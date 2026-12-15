package relay

import (
	"context"
	"fmt"
	"github.com/miekg/dns"
	"io"
	"net"
	"time"
)

func DialViaSOCKS(ctx context.Context, resolver Exchanger, socks, host string, port uint16) (net.Conn, error) {
	if !Allowed(host) || (port != 443 && port != 80) {
		return nil, fmt.Errorf("unapproved outbound")
	}
	q := new(dns.Msg)
	q.SetQuestion(dns.Fqdn(host), dns.TypeA)
	r, e := resolver.Exchange(ctx, q)
	if e != nil {
		return nil, e
	}
	if !validReply(q, r) || r.Rcode != dns.RcodeSuccess {
		return nil, fmt.Errorf("invalid backend DNS")
	}
	// Follow only the answer's CNAME chain, never unrelated additional records.
	name := dns.Fqdn(host)
	seen := map[string]bool{}
	var ip net.IP
	for i := 0; i < 16 && !seen[Canonical(name)]; i++ {
		seen[Canonical(name)] = true
		next := ""
		for _, rr := range r.Answer {
			if Canonical(rr.Header().Name) != Canonical(name) {
				continue
			}
			switch v := rr.(type) {
			case *dns.A:
				if PublicIPv4(v.A) {
					ip = v.A.To4()
				}
			case *dns.CNAME:
				next = v.Target
			}
		}
		if ip != nil || next == "" {
			break
		}
		name = next
	}
	if ip == nil {
		return nil, fmt.Errorf("no public backend IPv4")
	}
	c, e := (&net.Dialer{Timeout: 4 * time.Second}).DialContext(ctx, "tcp4", socks)
	if e != nil {
		return nil, e
	}
	success := false
	defer func() {
		if !success {
			c.Close()
		}
	}()
	stop := context.AfterFunc(ctx, func() { c.Close() })
	defer stop()
	deadline := time.Now().Add(8 * time.Second)
	if d, ok := ctx.Deadline(); ok && d.Before(deadline) {
		deadline = d
	}
	c.SetDeadline(deadline)
	if _, e = c.Write([]byte{5, 1, 0}); e != nil {
		return nil, e
	}
	b := make([]byte, 2)
	if _, e = io.ReadFull(c, b); e != nil || b[0] != 5 || b[1] != 0 {
		return nil, fmt.Errorf("SOCKS negotiation failed: %v", e)
	}
	req := []byte{5, 1, 0, 1, ip[0], ip[1], ip[2], ip[3], byte(port >> 8), byte(port)}
	if _, e = c.Write(req); e != nil {
		return nil, e
	}
	b = make([]byte, 4)
	if _, e = io.ReadFull(c, b); e != nil || b[0] != 5 || b[1] != 0 || b[2] != 0 {
		return nil, fmt.Errorf("SOCKS connect failed: %v", e)
	}
	n := 0
	switch b[3] {
	case 1:
		n = 6
	case 4:
		n = 18
	case 3:
		x := make([]byte, 1)
		if _, e = io.ReadFull(c, x); e != nil {
			return nil, e
		}
		n = int(x[0]) + 2
	default:
		return nil, fmt.Errorf("invalid SOCKS address")
	}
	if _, e = io.CopyN(io.Discard, c, int64(n)); e != nil {
		return nil, e
	}
	c.SetDeadline(time.Time{})
	success = true
	return c, nil
}
