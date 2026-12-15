// Package relay implements an experimental, source-restricted Discord DNS/TCP relay.
package relay

import (
	"context"
	"fmt"
	"github.com/miekg/dns"
	"net"
	"strings"
)

type Exchanger interface {
	Exchange(context.Context, *dns.Msg) (*dns.Msg, error)
}
type ExchangeFunc func(context.Context, *dns.Msg) (*dns.Msg, error)

func (f ExchangeFunc) Exchange(c context.Context, q *dns.Msg) (*dns.Msg, error) { return f(c, q) }
func Canonical(s string) string                                                 { return strings.ToLower(strings.TrimSuffix(s, ".")) }
func under(h, root string) bool                                                 { return h == root || strings.HasSuffix(h, "."+root) }
func Allowed(h string) bool {
	h = Canonical(h)
	if h == "discord.gg" || h == "gateway.discord.gg" {
		return true
	}
	for _, root := range []string{"discord.com", "discordapp.com", "discordapp.net", "discordcdn.com"} {
		if under(h, root) {
			return true
		}
	}
	return false
}
func Discord(h string) bool {
	h = Canonical(h)
	return Allowed(h) || under(h, "discord.gg") || under(h, "discord.media") || under(h, "discord.net")
}

type Policy struct {
	LocalIP        net.IP
	Normal, Secure Exchanger
}

func (p Policy) Answer(ctx context.Context, q *dns.Msg) (*dns.Msg, error) {
	if q == nil || len(q.Question) != 1 || q.Opcode != dns.OpcodeQuery || q.Question[0].Qclass != dns.ClassINET {
		return nil, fmt.Errorf("single IN query required")
	}
	question := q.Question[0]
	control := Allowed(question.Name)
	upstream := p.Normal
	if Discord(question.Name) {
		upstream = p.Secure
	}
	if upstream == nil {
		return nil, fmt.Errorf("resolver unavailable")
	}
	r, e := upstream.Exchange(ctx, q)
	if e != nil {
		return nil, e
	}
	if !validReply(q, r) {
		return nil, fmt.Errorf("mismatched DNS reply")
	}
	if r.Rcode == dns.RcodeSuccess && control && (question.Qtype == dns.TypeAAAA || question.Qtype == dns.TypeHTTPS || question.Qtype == dns.TypeSVCB) {
		r := new(dns.Msg)
		r.SetReply(q)
		r.RecursionAvailable = true
		return r, nil
	}
	if control && question.Qtype == dns.TypeA && r.Rcode == dns.RcodeSuccess {
		ttl := uint32(10)
		found := false
		for _, rr := range r.Answer {
			if rr.Header().Ttl < ttl {
				ttl = rr.Header().Ttl
			}
			if _, ok := rr.(*dns.A); ok {
				found = true
			}
		}
		if found {
			out := new(dns.Msg)
			out.SetReply(q)
			out.RecursionAvailable = true
			out.Answer = []dns.RR{&dns.A{Hdr: dns.RR_Header{Name: question.Name, Rrtype: dns.TypeA, Class: dns.ClassINET, Ttl: ttl}, A: p.LocalIP.To4()}}
			return out, nil
		}
	}
	return r, nil
}
func validReply(q, r *dns.Msg) bool {
	return r != nil && r.Response && r.Id == q.Id && r.Opcode == q.Opcode && len(r.Question) == 1 && r.Question[0] == q.Question[0]
}

// Exclude all non-public IPv4 ranges, including shared address and benchmark space.
func PublicIPv4(ip net.IP) bool {
	ip = ip.To4()
	if ip == nil || !ip.IsGlobalUnicast() || ip.IsPrivate() || ip.IsLoopback() || ip.IsLinkLocalUnicast() {
		return false
	}
	for _, s := range []string{"0.0.0.0/8", "100.64.0.0/10", "192.0.0.0/24", "192.0.2.0/24", "192.88.99.0/24", "198.18.0.0/15", "198.51.100.0/24", "203.0.113.0/24", "240.0.0.0/4"} {
		_, n, _ := net.ParseCIDR(s)
		if n.Contains(ip) {
			return false
		}
	}
	return true
}
