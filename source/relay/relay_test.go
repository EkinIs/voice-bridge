package relay

import (
	"context"
	"crypto/tls"
	"errors"
	"github.com/miekg/dns"
	"io"
	"net"
	"testing"
	"time"
)

// Catches suffix confusion, media being redirected, and DNSSEC flags on modified data.
func TestDNSPolicy(t *testing.T) {
	for _, tc := range []struct {
		name string
		typ  uint16
		want string
		n    int
	}{
		{"discord.com.", dns.TypeA, "192.168.50.6", 1},
		{"cdn.discordapp.com.", dns.TypeA, "192.168.50.6", 1},
		{"gateway.discord.gg.", dns.TypeA, "192.168.50.6", 1},
		{"discord.com.evil.test.", dns.TypeA, "162.159.128.233", 1},
		{"voice.discord.media.", dns.TypeA, "162.159.128.233", 1},
		{"discord.com.", dns.TypeAAAA, "", 0},
		{"discord.com.", dns.TypeHTTPS, "", 0},
	} {
		t.Run(tc.name+dns.TypeToString[tc.typ], func(t *testing.T) {
			q := new(dns.Msg)
			q.SetQuestion(tc.name, tc.typ)
			upstream := ExchangeFunc(func(ctx context.Context, q *dns.Msg) (*dns.Msg, error) {
				r := new(dns.Msg)
				r.SetReply(q)
				r.AuthenticatedData = true
				rr, _ := dns.NewRR(q.Question[0].Name + " 60 IN A 162.159.128.233")
				r.Answer = []dns.RR{rr}
				return r, nil
			})
			p := Policy{LocalIP: net.ParseIP("192.168.50.6"), Normal: upstream, Secure: upstream}
			r, err := p.Answer(context.Background(), q)
			if err != nil {
				t.Fatal(err)
			}
			if len(r.Answer) != tc.n {
				t.Fatalf("answers %v", r.Answer)
			}
			if tc.n > 0 && r.Answer[0].(*dns.A).A.String() != tc.want {
				t.Fatal(r)
			}
			if tc.want == "192.168.50.6" && (r.AuthenticatedData || r.Answer[0].Header().Ttl > 10) {
				t.Fatal("unsafe synthetic reply", r)
			}
		})
	}
}
func TestNegativeAndUpstreamFailure(t *testing.T) {
	q := new(dns.Msg)
	q.SetQuestion("missing.discord.com.", dns.TypeA)
	p := Policy{LocalIP: net.ParseIP("192.168.50.6"), Secure: ExchangeFunc(func(_ context.Context, q *dns.Msg) (*dns.Msg, error) {
		r := new(dns.Msg)
		r.SetRcode(q, dns.RcodeNameError)
		return r, nil
	})}
	r, e := p.Answer(context.Background(), q)
	if e != nil || r.Rcode != dns.RcodeNameError || len(r.Answer) != 0 {
		t.Fatal(r, e)
	}
	p.Secure = ExchangeFunc(func(context.Context, *dns.Msg) (*dns.Msg, error) { return nil, errors.New("offline") })
	if _, e = p.Answer(context.Background(), q); e == nil {
		t.Fatal("masked resolver failure")
	}
}
func TestPublicBackend(t *testing.T) {
	for _, s := range []string{"127.0.0.1", "192.168.50.6", "10.1.2.3", "169.254.1.1", "224.0.0.1", "0.0.0.0", "100.64.0.1", "192.0.0.1", "198.18.0.1", "255.255.255.255", "::1"} {
		if PublicIPv4(net.ParseIP(s)) {
			t.Fatal("allowed", s)
		}
	}
	if !PublicIPv4(net.ParseIP("162.159.128.233")) {
		t.Fatal("public blocked")
	}
}

// TLS bytes must survive inspection; parser must handle fragmented reads and deny absent SNI.
func TestClientHello(t *testing.T) {
	for _, host := range []string{"discord.com", "evil.example", ""} {
		a, b := net.Pipe()
		done := make(chan error, 1)
		go func() {
			defer a.Close()
			c := tls.Client(a, &tls.Config{ServerName: host, InsecureSkipVerify: true})
			done <- c.Handshake()
		}()
		b.SetReadDeadline(time.Now().Add(time.Second))
		name, prefix, err := ReadTLSHello(b)
		b.Close()
		<-done
		if host == "discord.com" {
			if err != nil || name != host || len(prefix) < 100 {
				t.Fatal(name, len(prefix), err)
			}
		} else if err == nil {
			t.Fatal("unapproved hello", host)
		}
	}
}
func TestHTTPRejectsOpenProxy(t *testing.T) {
	for _, raw := range []string{"CONNECT discord.com:443 HTTP/1.1\r\nHost: discord.com\r\n\r\n", "GET http://evil.test/ HTTP/1.1\r\nHost: discord.com\r\n\r\n", "GET / HTTP/1.1\r\nHost: evil.test\r\n\r\n"} {
		a, b := net.Pipe()
		go func() { defer a.Close(); io.WriteString(a, raw) }()
		_, _, e := ReadHTTPHost(b)
		b.Close()
		if e == nil {
			t.Fatal("open proxy", raw)
		}
	}
	a, b := net.Pipe()
	go func() { defer a.Close(); io.WriteString(a, "GET / HTTP/1.1\r\nHost: discord.com\r\n\r\n") }()
	h, p, e := ReadHTTPHost(b)
	b.Close()
	if e != nil || h != "discord.com" || len(p) == 0 {
		t.Fatal(h, e)
	}
}
