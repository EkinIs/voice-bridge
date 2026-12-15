package relay

import (
	"net"
	"sync"
)

// Reject before dns.Server allocates per-client goroutines; include idle connections in the cap.
type dnsListener struct {
	net.Listener
	s     *Service
	slots chan struct{}
}
type countedConn struct {
	net.Conn
	once    sync.Once
	release func()
}

func (c *countedConn) Close() error { e := c.Conn.Close(); c.once.Do(c.release); return e }
func (s *Service) RestrictDNSListener(ln net.Listener) net.Listener {
	return &dnsListener{ln, s, make(chan struct{}, 64)}
}
func (l *dnsListener) Accept() (net.Conn, error) {
	for {
		c, e := l.Listener.Accept()
		if e != nil {
			return nil, e
		}
		if !l.s.Authorized(c.RemoteAddr()) {
			l.s.Counters.Rejected.Add(1)
			c.Close()
			continue
		}
		select {
		case l.slots <- struct{}{}:
			return &countedConn{Conn: c, release: func() { <-l.slots }}, nil
		default:
			l.s.Counters.Rejected.Add(1)
			c.Close()
		}
	}
}

type dnsPacket struct {
	net.PacketConn
	s *Service
}

func (s *Service) RestrictDNSPacket(pc net.PacketConn) net.PacketConn { return &dnsPacket{pc, s} }
func (p *dnsPacket) ReadFrom(b []byte) (int, net.Addr, error) {
	for {
		n, a, e := p.PacketConn.ReadFrom(b)
		if e != nil {
			return n, a, e
		}
		if p.s.Authorized(a) {
			return n, a, nil
		}
		p.s.Counters.Rejected.Add(1)
	}
}
