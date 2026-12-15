package relay

import (
	"context"
	"github.com/miekg/dns"
	"io"
	"net"
	"strings"
	"testing"
	"time"
)

// Mac self-probes and other LAN clients must never turn on the PS5 indicator.
func TestConsoleDNSActivitySource(t *testing.T) {
	upstream := ExchangeFunc(func(_ context.Context, q *dns.Msg) (*dns.Msg, error) { r := new(dns.Msg); r.SetReply(q); return r, nil })
	s := &Service{LocalIP: net.ParseIP("192.168.50.8"), ClientIP: net.ParseIP("192.168.50.21"), Policy: Policy{Normal: upstream}}
	q := new(dns.Msg)
	q.SetQuestion("example.com.", dns.TypeA)
	for _, ip := range []string{"192.168.50.8", "192.168.50.22"} {
		s.DNSAnswer(context.Background(), &net.UDPAddr{IP: net.ParseIP(ip), Port: 40000}, q)
	}
	if a := s.ConsoleActivity(); a.DNS != 0 || a.TCP != 0 || a.LastSeen != 0 {
		t.Fatalf("self probe counted: %+v", a)
	}
	start := time.Now().Unix()
	r := s.DNSAnswer(context.Background(), &net.UDPAddr{IP: net.ParseIP("192.168.50.21"), Port: 40000}, q)
	a := s.ConsoleActivity()
	if r.Rcode != dns.RcodeSuccess || a.DNS != 1 || a.TCP != 0 || a.LastSeen < start || a.LastSeen > time.Now().Unix() {
		t.Fatalf("PS5 not recorded: %+v, %v", a, r)
	}
}

// An idle TCP session must not look like continuing PS5 traffic; actual reads refresh last-seen.
func TestConsoleTCPActivityOnRead(t *testing.T) {
	s := &Service{LocalIP: net.ParseIP("192.168.50.8"), ClientIP: net.ParseIP("192.168.50.21")}
	console := &net.TCPAddr{IP: net.ParseIP("192.168.50.21"), Port: 40000}
	s.observeConsole(console, false, 100)
	if a := s.ConsoleActivity(); a.TCP != 1 || a.LastSeen != 100 {
		t.Fatal(a)
	}
	left, right := net.Pipe()
	defer left.Close()
	defer right.Close()
	monitored := s.monitorConsole(left, console)
	go func() { right.Write([]byte("ping")) }()
	buf := make([]byte, 4)
	if _, e := io.ReadFull(monitored, buf); e != nil {
		t.Fatal(e)
	}
	a := s.ConsoleActivity()
	if string(buf) != "ping" || a.LastSeen < time.Now().Unix()-1 || a.TCP != 1 {
		t.Fatal(a)
	}
	// Older concurrent observations cannot move time backwards.
	s.observeConsole(console, true, 90)
	if b := s.ConsoleActivity(); b.LastSeen < a.LastSeen || b.DNS != 1 {
		t.Fatal(b)
	}
}

// Exercise the production accept/Host/redirect path from a distinct console source.
func TestConsoleActivityFromRealHTTPConnection(t *testing.T) {
	ln, e := net.Listen("tcp4", "127.0.0.1:0")
	if e != nil {
		t.Fatal(e)
	}
	defer ln.Close()
	s := &Service{LocalIP: net.ParseIP("192.0.2.1"), ClientIP: net.ParseIP("127.0.0.1")}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go s.ServeTCP(ctx, ln, 80)
	d := &net.Dialer{Timeout: time.Second}
	c, e := d.DialContext(ctx, "tcp4", ln.Addr().String())
	if e != nil {
		t.Fatal(e)
	}
	defer c.Close()
	c.SetDeadline(time.Now().Add(time.Second))
	io.WriteString(c, "GET / HTTP/1.1\r\nHost: discord.com\r\n\r\n")
	response, e := io.ReadAll(c)
	if e != nil {
		t.Fatal(e)
	}
	a := s.ConsoleActivity()
	if !strings.Contains(string(response), "308 Permanent Redirect") || a.TCP != 1 || a.LastSeen == 0 {
		t.Fatalf("response=%s activity=%+v", response, a)
	}
}
