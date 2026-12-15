package relay

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/pem"
	"github.com/miekg/dns"
	"io"
	"math/big"
	"net"
	"testing"
	"time"
)

func TestSourceACL(t *testing.T) {
	s := &Service{LocalIP: net.ParseIP("192.168.50.6"), ClientIP: net.ParseIP("192.168.50.21")}
	for _, tc := range []struct {
		ip   string
		want bool
	}{{"192.168.50.21:1234", true}, {"192.168.50.6:1234", true}, {"192.168.50.22:1234", false}, {"127.0.0.1:1234", false}} {
		a, e := net.ResolveTCPAddr("tcp", tc.ip)
		if e != nil {
			t.Fatal(e)
		}
		if s.Authorized(a) != tc.want {
			t.Fatal(tc)
		}
	}
}

// Real TLS server and client: catches altered prefix, TLS termination and lost response bytes.
func TestRelayPreservesTLS(t *testing.T) {
	key, _ := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	template := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: "discord.com"}, DNSNames: []string{"discord.com"}, NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour), KeyUsage: x509.KeyUsageDigitalSignature, ExtKeyUsage: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth}}
	der, e := x509.CreateCertificate(rand.Reader, template, template, &key.PublicKey, key)
	if e != nil {
		t.Fatal(e)
	}
	keyDER, _ := x509.MarshalECPrivateKey(key)
	cert, e := tls.X509KeyPair(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}), pem.EncodeToMemory(&pem.Block{Type: "EC PRIVATE KEY", Bytes: keyDER}))
	if e != nil {
		t.Fatal(e)
	}
	roots := x509.NewCertPool()
	roots.AppendCertsFromPEM(pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}))
	ln, e := tls.Listen("tcp4", "127.0.0.1:0", &tls.Config{Certificates: []tls.Certificate{cert}})
	if e != nil {
		t.Fatal(e)
	}
	defer ln.Close()
	go func() {
		c, e := ln.Accept()
		if e != nil {
			return
		}
		defer c.Close()
		io.CopyN(c, c, 4)
	}()
	front, e := net.Listen("tcp4", "127.0.0.1:0")
	if e != nil {
		t.Fatal(e)
	}
	defer front.Close()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	s := &Service{LocalIP: net.ParseIP("127.0.0.1"), ClientIP: net.ParseIP("127.0.0.2"), Dial: func(ctx context.Context, host string, port uint16) (net.Conn, error) {
		if host != "discord.com" || port != 443 {
			t.Errorf("wrong route %s:%d", host, port)
		}
		return (&net.Dialer{}).DialContext(ctx, "tcp4", ln.Addr().String())
	}}
	go s.ServeTCP(ctx, front, 443)
	c, e := tls.DialWithDialer(&net.Dialer{Timeout: 3 * time.Second}, "tcp4", front.Addr().String(), &tls.Config{ServerName: "discord.com", RootCAs: roots})
	if e != nil {
		t.Fatal(e)
	}
	defer c.Close()
	c.SetDeadline(time.Now().Add(3 * time.Second))
	c.Write([]byte("ping"))
	b := make([]byte, 4)
	if _, e = io.ReadFull(c, b); e != nil || string(b) != "ping" {
		t.Fatal(string(b), e)
	}
	if string(c.ConnectionState().PeerCertificates[0].Raw) != string(der) {
		t.Fatal("certificate changed")
	}
}
func TestDNSUnauthorized(t *testing.T) {
	q := new(dns.Msg)
	q.SetQuestion("example.com.", dns.TypeA)
	s := &Service{LocalIP: net.ParseIP("192.168.50.6"), ClientIP: net.ParseIP("192.168.50.21")}
	r := s.DNSAnswer(context.Background(), &net.UDPAddr{IP: net.ParseIP("192.168.50.22"), Port: 1234}, q)
	if r.Rcode != dns.RcodeRefused {
		t.Fatal(r)
	}
}
func TestConfigSubnet(t *testing.T) {
	_, subnet, _ := net.ParseCIDR("192.168.50.6/24")
	for _, bad := range []string{"192.168.50.1", "192.168.50.6", "192.168.50.0", "192.168.50.255", "8.8.8.8", "192.168.50.21;id", "::1"} {
		if ValidateClient(bad, net.ParseIP("192.168.50.6"), net.ParseIP("192.168.50.1"), subnet) == nil {
			t.Fatal("accepted", bad)
		}
	}
	if e := ValidateClient("192.168.50.21", net.ParseIP("192.168.50.6"), net.ParseIP("192.168.50.1"), subnet); e != nil {
		t.Fatal(e)
	}
}

// Idle DNS TCP clients must not bypass the resource limit; unauthorized clients close immediately.
func TestDNSListenerACLAndLimit(t *testing.T) {
	ln, e := net.Listen("tcp4", "127.0.0.1:0")
	if e != nil {
		t.Fatal(e)
	}
	defer ln.Close()
	s := &Service{LocalIP: net.ParseIP("192.168.50.6"), ClientIP: net.ParseIP("192.168.50.21")}
	bounded := s.RestrictDNSListener(ln)
	done := make(chan struct{})
	go func() {
		defer close(done)
		c, _ := bounded.Accept()
		if c != nil {
			c.Close()
		}
	}()
	c, e := net.Dial("tcp4", ln.Addr().String())
	if e != nil {
		t.Fatal(e)
	}
	defer c.Close()
	c.SetReadDeadline(time.Now().Add(time.Second))
	b := make([]byte, 1)
	_, e = c.Read(b)
	if e == nil {
		t.Fatal("unauthorized connection left open")
	}
	if n, ok := e.(net.Error); ok && n.Timeout() {
		t.Fatal("ACL failed to close idle connection")
	}
	bounded.Close()
	<-done
}
