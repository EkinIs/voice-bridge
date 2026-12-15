package relay

import (
	"bufio"
	"bytes"
	"context"
	"crypto/tls"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"time"
)

const maxHeader = 65536

var helloDone = errors.New("hello inspected")

type capture struct {
	net.Conn
	prefix bytes.Buffer
}

func (c *capture) Read(p []byte) (int, error) {
	remaining := maxHeader - c.prefix.Len()
	if remaining <= 0 {
		return 0, fmt.Errorf("header too large")
	}
	if len(p) > remaining {
		p = p[:remaining]
	}
	n, e := c.Conn.Read(p)
	c.prefix.Write(p[:n])
	return n, e
}

// Deliberately discard the inspection server's alert: TLS is never terminated on the wire.
func (c *capture) Write(p []byte) (int, error) { return len(p), nil }
func ReadTLSHello(c net.Conn) (string, []byte, error) {
	wrapper := &capture{Conn: c}
	host := ""
	server := tls.Server(wrapper, &tls.Config{MinVersion: tls.VersionTLS12, GetConfigForClient: func(h *tls.ClientHelloInfo) (*tls.Config, error) {
		host = Canonical(h.ServerName)
		return nil, helloDone
	}})
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	err := server.HandshakeContext(ctx)
	if !errors.Is(err, helloDone) || !Allowed(host) {
		return "", nil, fmt.Errorf("unapproved or invalid TLS hello")
	}
	return host, append([]byte(nil), wrapper.prefix.Bytes()...), nil
}
func ReadHTTPHost(c net.Conn) (string, []byte, error) {
	wrapper := &capture{Conn: c}
	r, e := http.ReadRequest(bufio.NewReader(wrapper))
	if e != nil {
		return "", nil, e
	}
	// Only ordinary origin-form HTTP; no CONNECT/absolute-form request proxying.
	if r.Method == http.MethodConnect || !strings.HasPrefix(r.RequestURI, "/") || strings.HasPrefix(r.RequestURI, "//") || r.URL.IsAbs() {
		return "", nil, fmt.Errorf("proxy request forbidden")
	}
	h := r.Host
	if strings.Contains(h, ":") {
		host, port, e := net.SplitHostPort(h)
		if e != nil || port != "80" {
			return "", nil, fmt.Errorf("invalid HTTP authority")
		}
		h = host
	}
	h = Canonical(h)
	if !Allowed(h) {
		return "", nil, fmt.Errorf("unapproved HTTP host")
	}
	return h, append([]byte(nil), wrapper.prefix.Bytes()...), nil
}

// Prefix inspection does not consume or rewrite bytes sent to the real TLS server.
func Pipe(client, backend net.Conn, prefix []byte) error {
	defer backend.Close()
	if _, e := backend.Write(prefix); e != nil {
		return e
	}
	done := make(chan struct{}, 1)
	go func() {
		io.Copy(backend, client)
		if c, ok := backend.(interface{ CloseWrite() error }); ok {
			c.CloseWrite()
		} else {
			backend.Close()
		}
		done <- struct{}{}
	}()
	io.Copy(client, backend)
	client.Close()
	backend.Close()
	<-done
	return nil
}
