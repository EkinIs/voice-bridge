package relay

import (
	"bufio"
	"context"
	"crypto/tls"
	"fmt"
	"github.com/miekg/dns"
	"io"
	"net"
	"net/http"
	"strings"
	"testing"
	"time"
)

// Suppression must preserve NXDOMAIN and resolver failures for every record type.
func TestNegativeHints(t *testing.T) {
	for _, typ := range []uint16{dns.TypeAAAA, dns.TypeHTTPS, dns.TypeSVCB} {
		q := new(dns.Msg)
		q.SetQuestion("missing.discord.com.", typ)
		p := Policy{Secure: ExchangeFunc(func(_ context.Context, q *dns.Msg) (*dns.Msg, error) {
			r := new(dns.Msg)
			r.SetRcode(q, dns.RcodeNameError)
			return r, nil
		})}
		r, e := p.Answer(context.Background(), q)
		if e != nil || r.Rcode != dns.RcodeNameError {
			t.Fatal(typ, r, e)
		}
		p.Secure = ExchangeFunc(func(context.Context, *dns.Msg) (*dns.Msg, error) { return nil, fmt.Errorf("offline") })
		if _, e = p.Answer(context.Background(), q); e == nil {
			t.Fatal("masked DoH failure")
		}
	}
}

// HTTP listener must not tunnel a second unchecked virtual host over an approved first request.
func TestHTTPRedirectNoTunnel(t *testing.T) {
	ln, e := net.Listen("tcp4", "127.0.0.1:0")
	if e != nil {
		t.Fatal(e)
	}
	defer ln.Close()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	s := &Service{LocalIP: net.ParseIP("127.0.0.1"), Dial: func(context.Context, string, uint16) (net.Conn, error) {
		return nil, fmt.Errorf("unexpected outgoing HTTP tunnel")
	}}
	go s.ServeTCP(ctx, ln, 80)
	c, e := net.DialTimeout("tcp4", ln.Addr().String(), time.Second)
	if e != nil {
		t.Fatal(e)
	}
	defer c.Close()
	c.SetDeadline(time.Now().Add(time.Second))
	io.WriteString(c, "GET /path?q=1 HTTP/1.1\r\nHost: discord.com\r\n\r\nGET / HTTP/1.1\r\nHost: evil.test\r\n\r\n")
	r, e := http.ReadResponse(bufio.NewReader(c), nil)
	if e != nil {
		t.Fatal(e)
	}
	if r.StatusCode != 308 || r.Header.Get("Location") != "https://discord.com/path?q=1" || !r.Close {
		t.Fatal(r)
	}
}
func TestFragmentedHelloAndHeaderLimit(t *testing.T) {
	a, b := net.Pipe()
	finished := make(chan struct{})
	go func() {
		defer close(finished)
		defer a.Close()
		tls.Client(a, &tls.Config{ServerName: "gateway.discord.gg", InsecureSkipVerify: true}).Handshake()
	}()
	header := make([]byte, 5)
	if _, e := io.ReadFull(b, header); e != nil {
		t.Fatal(e)
	}
	size := int(header[3])<<8 | int(header[4])
	body := make([]byte, size)
	if _, e := io.ReadFull(b, body); e != nil {
		t.Fatal(e)
	}
	b.Close()
	<-finished
	raw := []byte{}
	for _, chunk := range [][]byte{body[:17], body[17:]} {
		raw = append(raw, header[:3]...)
		raw = append(raw, byte(len(chunk)>>8), byte(len(chunk)))
		raw = append(raw, chunk...)
	}
	c, d := net.Pipe()
	go func() {
		defer c.Close()
		for len(raw) > 0 {
			n := 13
			if len(raw) < n {
				n = len(raw)
			}
			if _, e := c.Write(raw[:n]); e != nil {
				return
			}
			raw = raw[n:]
		}
	}()
	d.SetReadDeadline(time.Now().Add(time.Second))
	host, _, e := ReadTLSHello(d)
	d.Close()
	if e != nil || host != "gateway.discord.gg" {
		t.Fatal(host, e)
	}
	c, d = net.Pipe()
	go func() {
		defer c.Close()
		io.WriteString(c, "GET / HTTP/1.1\r\nHost: "+strings.Repeat("x", 70000)+"\r\n\r\n")
	}()
	d.SetReadDeadline(time.Now().Add(time.Second))
	_, _, e = ReadHTTPHost(d)
	d.Close()
	if e == nil {
		t.Fatal("oversized header accepted")
	}
}
