package relay

import (
	"net"
	"time"
)

// ConsoleActivity contains no destinations, payloads or browsing history.
// A zero LastSeen means no console traffic has been observed in this service session.
type ConsoleActivity struct {
	DNS      uint64 `json:"ps5DNS"`
	TCP      uint64 `json:"ps5TCP"`
	LastSeen int64  `json:"ps5LastSeen"`
}

func (s *Service) ConsoleActivity() ConsoleActivity {
	s.consoleMu.Lock()
	defer s.consoleMu.Unlock()
	return s.console
}
func (s *Service) isConsole(a net.Addr) bool {
	if a == nil {
		return false
	}
	host, _, err := net.SplitHostPort(a.String())
	if err != nil {
		return false
	}
	ip := net.ParseIP(host)
	return ip != nil && ip.Equal(s.ClientIP) && !ip.Equal(s.LocalIP)
}
func (s *Service) observeConsole(a net.Addr, dns bool, at int64) {
	if !s.isConsole(a) {
		return
	}
	s.consoleMu.Lock()
	defer s.consoleMu.Unlock()
	if dns {
		s.console.DNS++
	} else {
		s.console.TCP++
	}
	if at > s.console.LastSeen {
		s.console.LastSeen = at
	}
}

type activityConn struct {
	net.Conn
	observed func()
}

func (c *activityConn) Read(b []byte) (int, error) {
	n, e := c.Conn.Read(b)
	if n > 0 {
		c.observed()
	}
	return n, e
}
func (s *Service) monitorConsole(c net.Conn, a net.Addr) net.Conn {
	if !s.isConsole(a) {
		return c
	}
	return &activityConn{Conn: c, observed: func() {
		now := time.Now().Unix()
		s.consoleMu.Lock()
		if now > s.console.LastSeen {
			s.console.LastSeen = now
		}
		s.consoleMu.Unlock()
	}}
}
