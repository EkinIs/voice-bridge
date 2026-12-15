package relay

import (
	"bufio"
	"bytes"
	"context"
	"fmt"
	"github.com/miekg/dns"
	"net"
	"net/http"
	"sync"
	"sync/atomic"
	"time"
)

type Counters struct{ DNS, Redirected, TCP, Rejected, Errors atomic.Uint64 }
type Service struct {
	LocalIP, ClientIP net.IP
	Policy            Policy
	Dial              func(context.Context, string, uint16) (net.Conn, error)
	Counters          Counters
	consoleMu         sync.Mutex
	console           ConsoleActivity
	slots             chan struct{}
	once              sync.Once
}

func (s *Service) Authorized(a net.Addr) bool {
	h, _, e := net.SplitHostPort(a.String())
	if e != nil {
		return false
	}
	ip := net.ParseIP(h)
	return ip != nil && (ip.Equal(s.ClientIP) || ip.Equal(s.LocalIP))
}
func (s *Service) acquire() bool {
	s.once.Do(func() { s.slots = make(chan struct{}, 128) })
	select {
	case s.slots <- struct{}{}:
		return true
	default:
		return false
	}
}
func (s *Service) DNSAnswer(ctx context.Context, a net.Addr, q *dns.Msg) *dns.Msg {
	r := new(dns.Msg)
	r.SetRcode(q, dns.RcodeRefused)
	if !s.Authorized(a) || !s.acquire() {
		s.Counters.Rejected.Add(1)
		return r
	}
	defer func() { <-s.slots }()
	s.Counters.DNS.Add(1)
	s.observeConsole(a, true, time.Now().Unix())
	ctx, cancel := context.WithTimeout(ctx, 9*time.Second)
	defer cancel()
	answer, e := s.Policy.Answer(ctx, q)
	if e != nil {
		s.Counters.Errors.Add(1)
		r.SetRcode(q, dns.RcodeServerFailure)
		return r
	}
	if len(q.Question) == 1 && Allowed(q.Question[0].Name) && q.Question[0].Qtype == dns.TypeA && len(answer.Answer) > 0 {
		s.Counters.Redirected.Add(1)
	}
	return answer
}
func (s *Service) ServeDNS(ctx context.Context, pc net.PacketConn, ln net.Listener) error {
	handler := dns.HandlerFunc(func(w dns.ResponseWriter, q *dns.Msg) {
		r := s.DNSAnswer(ctx, w.RemoteAddr(), q)
		if w.RemoteAddr().Network() == "udp" {
			size := uint16(512)
			if opt := q.IsEdns0(); opt != nil {
				size = opt.UDPSize()
				if size < 512 {
					size = 512
				}
				if size > 1232 {
					size = 1232
				}
			}
			r.Truncate(int(size))
		}
		w.WriteMsg(r)
	})
	udp := &dns.Server{PacketConn: s.RestrictDNSPacket(pc), Handler: handler, UDPSize: 1232, ReadTimeout: 5 * time.Second, WriteTimeout: 5 * time.Second}
	tcp := &dns.Server{Listener: s.RestrictDNSListener(ln), Handler: handler, ReadTimeout: 5 * time.Second, WriteTimeout: 5 * time.Second, IdleTimeout: func() time.Duration { return 5 * time.Second }}
	done := make(chan error, 2)
	go func() { done <- udp.ActivateAndServe() }()
	go func() { done <- tcp.ActivateAndServe() }()
	var first error
	select {
	case <-ctx.Done():
	case first = <-done:
	}
	shutdown, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	udp.ShutdownContext(shutdown)
	tcp.ShutdownContext(shutdown)
	if ctx.Err() == nil {
		if first == nil {
			return fmt.Errorf("DNS listener unexpectedly stopped")
		}
		return first
	}
	return nil
}
func (s *Service) ServeTCP(ctx context.Context, ln net.Listener, port uint16) error {
	done := make(chan struct{})
	defer close(done)
	go func() {
		select {
		case <-ctx.Done():
			ln.Close()
		case <-done:
		}
	}()
	var wg sync.WaitGroup
	defer wg.Wait()
	for {
		c, e := ln.Accept()
		if e != nil {
			return e
		}
		if !s.Authorized(c.RemoteAddr()) || !s.acquire() {
			s.Counters.Rejected.Add(1)
			c.Close()
			continue
		}
		wg.Add(1)
		go func() {
			defer wg.Done()
			defer func() { <-s.slots }()
			defer c.Close()
			stop := context.AfterFunc(ctx, func() { c.Close() })
			defer stop()
			c.SetReadDeadline(time.Now().Add(3 * time.Second))
			var host string
			var prefix []byte
			var err error
			if port == 443 {
				host, prefix, err = ReadTLSHello(c)
			} else {
				host, prefix, err = ReadHTTPHost(c)
			}
			if err != nil {
				s.Counters.Rejected.Add(1)
				return
			}
			if port == 80 {
				req, e := http.ReadRequest(bufio.NewReader(bytes.NewReader(prefix)))
				if e != nil {
					return
				}
				s.observeConsole(c.RemoteAddr(), false, time.Now().Unix())
				fmt.Fprintf(c, "HTTP/1.1 308 Permanent Redirect\r\nLocation: https://%s%s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", host, req.RequestURI)
				return
			}
			c.SetReadDeadline(time.Time{})
			dialCtx, cancel := context.WithTimeout(ctx, 12*time.Second)
			backend, err := s.Dial(dialCtx, host, port)
			cancel()
			if err != nil {
				s.Counters.Errors.Add(1)
				return
			}
			stopBackend := context.AfterFunc(ctx, func() { backend.Close() })
			defer stopBackend()
			// Bound abandoned connections; voice WebSocket reconnects after this upper limit.
			c.SetDeadline(time.Now().Add(6 * time.Hour))
			backend.SetDeadline(time.Now().Add(6 * time.Hour))
			s.Counters.TCP.Add(1)
			s.observeConsole(c.RemoteAddr(), false, time.Now().Unix())
			if Pipe(s.monitorConsole(c, c.RemoteAddr()), backend, prefix) != nil {
				s.Counters.Errors.Add(1)
			}
		}()
	}
}
func ValidateClient(raw string, local, gateway net.IP, subnet *net.IPNet) error {
	ip := net.ParseIP(raw)
	if ip == nil || ip.To4() == nil || ip.String() != raw || subnet == nil || !subnet.Contains(ip) || ip.Equal(local) || ip.Equal(gateway) || !ip.IsPrivate() {
		return fmt.Errorf("PS5 IPv4 must be a different private address on this LAN")
	}
	ip = ip.To4()
	network := subnet.IP.To4().Mask(subnet.Mask)
	broadcast := make(net.IP, 4)
	for i := range broadcast {
		broadcast[i] = network[i] | ^subnet.Mask[i]
	}
	if ip.Equal(network) || ip.Equal(broadcast) {
		return fmt.Errorf("network/broadcast address forbidden")
	}
	return nil
}
