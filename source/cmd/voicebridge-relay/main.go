// Native macOS DNS relay supervisor. Separate installation from tr.ps5discord.native.
package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"ps5relay.local/dns/relay"
	"io"
	"net"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

const dest = "/Library/PrivilegedHelperTools/tr.voicebridge.relay"
const stateDir = "/private/var/run/tr.voicebridge.relay"
const socks = "127.0.0.1:19082"

type Config struct {
	PS5IP string `json:"ps5IP"`
}
type LAN struct {
	LocalIP   string `json:"localIP"`
	Gateway   string `json:"gateway"`
	Interface string `json:"interface"`
	Mask      string `json:"mask"`
	subnet    *net.IPNet
}
type Status struct {
	relay.ConsoleActivity
	State      string `json:"state"`
	Message    string `json:"message"`
	LocalIP    string `json:"localIP"`
	Gateway    string `json:"gateway"`
	PS5IP      string `json:"ps5IP"`
	Updated    int64  `json:"updated"`
	DNS        uint64 `json:"dns"`
	Redirected uint64 `json:"redirected"`
	TCP        uint64 `json:"tcp"`
	Rejected   uint64 `json:"rejected"`
	Errors     uint64 `json:"errors"`
	UID        int    `json:"uid"`
}

func main() {
	if e := run(); e != nil {
		fmt.Fprintln(os.Stderr, e)
		os.Exit(1)
	}
}
func run() error {
	if len(os.Args) < 2 {
		return fmt.Errorf("--check | --configure IPv4 | --serve | --worker")
	}
	if os.Args[1] == "--check" {
		lan, e := discoverLAN()
		if e != nil {
			return e
		}
		return json.NewEncoder(os.Stdout).Encode(lan)
	}
	if os.Geteuid() != 0 {
		return fmt.Errorf("administrator required")
	}
	switch os.Args[1] {
	case "--configure":
		if len(os.Args) != 3 {
			return fmt.Errorf("one IPv4 required")
		}
		if e := secureDir(stateDir); e != nil {
			return e
		}
		lock, e := sessionLock()
		if e != nil {
			return e
		}
		defer lock.Close()
		lan, e := discoverLAN()
		if e != nil {
			return e
		}
		if e = relay.ValidateClient(os.Args[2], net.ParseIP(lan.LocalIP), net.ParseIP(lan.Gateway), lan.subnet); e != nil {
			return e
		}
		return writeJSON(dest+"/config.json", Config{os.Args[2]}, 0600)
	case "--serve":
		return supervise()
	case "--worker":
		return worker()
	default:
		return fmt.Errorf("invalid operation")
	}
}
func discoverLAN() (LAN, error) {
	b, e := exec.Command("/sbin/route", "-n", "get", "-inet", "default").Output()
	if e != nil {
		return LAN{}, e
	}
	var l LAN
	for _, line := range strings.Split(string(b), "\n") {
		f := strings.Fields(line)
		if len(f) == 2 {
			switch f[0] {
			case "gateway:":
				l.Gateway = f[1]
			case "interface:":
				l.Interface = f[1]
			}
		}
	}
	if !strings.HasPrefix(l.Interface, "en") || net.ParseIP(l.Gateway).To4() == nil {
		return l, fmt.Errorf("normal Ethernet/Wi-Fi default route required; disable WARP/VPN for this experiment")
	}
	iface, e := net.InterfaceByName(l.Interface)
	if e != nil {
		return l, e
	}
	addrs, e := iface.Addrs()
	if e != nil {
		return l, e
	}
	for _, a := range addrs {
		ip, n, e := net.ParseCIDR(a.String())
		if e == nil && ip.To4() != nil && ip.IsPrivate() && n.Contains(net.ParseIP(l.Gateway)) {
			l.LocalIP = ip.String()
			l.Mask = net.IP(n.Mask).String()
			l.subnet = n
			return l, nil
		}
	}
	return l, fmt.Errorf("no private IPv4 LAN matching router")
}
func readConfig(path string, root bool) (Config, error) {
	var c Config
	f, e := os.OpenFile(path, os.O_RDONLY|syscall.O_NOFOLLOW, 0)
	if e != nil {
		return c, e
	}
	defer f.Close()
	st, e := f.Stat()
	if e != nil {
		return c, e
	}
	if !st.Mode().IsRegular() || st.Size() > 1024 || st.Mode().Perm()&0022 != 0 {
		return c, fmt.Errorf("unsafe config")
	}
	if root && st.Sys().(*syscall.Stat_t).Uid != 0 {
		return c, fmt.Errorf("config not root owned")
	}
	d := json.NewDecoder(io.LimitReader(f, 1025))
	d.DisallowUnknownFields()
	if e = d.Decode(&c); e != nil {
		return c, e
	}
	var extra any
	if d.Decode(&extra) != io.EOF {
		return c, fmt.Errorf("trailing config")
	}
	ip := net.ParseIP(c.PS5IP)
	if ip == nil || ip.To4() == nil || ip.String() != c.PS5IP {
		return c, fmt.Errorf("canonical IPv4 required")
	}
	return c, nil
}
func secureDir(p string) error {
	if e := os.Mkdir(p, 0755); e != nil && !os.IsExist(e) {
		return e
	}
	st, e := os.Lstat(p)
	if e != nil {
		return e
	}
	if !st.IsDir() || st.Mode()&os.ModeSymlink != 0 || st.Mode().Perm()&0022 != 0 || st.Sys().(*syscall.Stat_t).Uid != 0 {
		return fmt.Errorf("unsafe state directory")
	}
	return nil
}
func sessionLock() (*os.File, error) {
	f, e := os.OpenFile(stateDir+"/session.lock", os.O_CREATE|os.O_RDWR|syscall.O_NOFOLLOW, 0600)
	if e != nil {
		return nil, e
	}
	if e = syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); e != nil {
		f.Close()
		return nil, fmt.Errorf("stop DNS relay before reconfiguring")
	}
	return f, nil
}
func writeJSON(path string, v any, mode os.FileMode) error {
	b, e := json.Marshal(v)
	if e != nil {
		return e
	}
	f, e := os.CreateTemp(filepath.Dir(path), ".atomic-")
	if e != nil {
		return e
	}
	defer os.Remove(f.Name())
	if e = f.Chmod(mode); e == nil {
		_, e = f.Write(b)
	}
	if e == nil {
		e = f.Sync()
	}
	closeErr := f.Close()
	if e != nil {
		return e
	}
	if closeErr != nil {
		return closeErr
	}
	return os.Rename(f.Name(), path)
}
func stopChild(ctx context.Context, c *exec.Cmd, done <-chan error) {
	if c == nil || c.Process == nil {
		return
	}
	c.Process.Signal(syscall.SIGTERM)
	select {
	case <-done:
		return
	case <-ctx.Done():
		c.Process.Kill()
		<-done
	}
}
func ownedListener(ctx context.Context, pid int) error {
	for ctx.Err() == nil {
		out, e := exec.CommandContext(ctx, "/usr/sbin/lsof", "-nP", "-a", "-p", strconv.Itoa(pid), "-iTCP@"+socks, "-sTCP:LISTEN", "-t").Output()
		if e == nil && strings.TrimSpace(string(out)) == strconv.Itoa(pid) {
			return nil
		}
		select {
		case <-ctx.Done():
		case <-time.After(100 * time.Millisecond):
		}
	}
	return fmt.Errorf("tpws listener not ready")
}
func supervise() error {
	if e := secureDir(stateDir); e != nil {
		return e
	}
	lock, e := sessionLock()
	if e != nil {
		return e
	}
	defer lock.Close()
	status := Status{State: "starting", Message: "Portlar açılıyor", Updated: time.Now().Unix()}
	save := func() { status.Updated = time.Now().Unix(); writeJSON(stateDir+"/status.json", status, 0644) }
	save()
	var finalErr error
	defer func() {
		status.State = "stopped"
		status.Message = "DNS aktarıcı kapalı; modem geçidi korunur"
		if finalErr != nil {
			status.State = "error"
			status.Message = finalErr.Error()
		}
		save()
	}()
	finalErr = func() error {
		lan, e := discoverLAN()
		if e != nil {
			return e
		}
		conf, e := readConfig(dest+"/config.json", true)
		if e != nil {
			return e
		}
		if e = relay.ValidateClient(conf.PS5IP, net.ParseIP(lan.LocalIP), net.ParseIP(lan.Gateway), lan.subnet); e != nil {
			return e
		}
		status.LocalIP = lan.LocalIP
		status.Gateway = lan.Gateway
		status.PS5IP = conf.PS5IP
		save()
		ctx, cancel := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
		defer cancel()
		tpws := exec.Command(dest+"/tpws", "--bind-addr=127.0.0.1", "--port=19082", "--socks", "--no-resolve", "--uid=65534:65534", "--maxconn=128", "--debug=0", "--hostlist-domains=discord.com,discord.gg,discordapp.com,discordapp.net,discordcdn.com", "--split-pos=2", "--oob")
		if e = tpws.Start(); e != nil {
			return e
		}
		tpDone := make(chan error, 1)
		go func() { tpDone <- tpws.Wait() }()
		defer func() {
			c, cc := context.WithTimeout(context.Background(), 2*time.Second)
			defer cc()
			stopChild(c, tpws, tpDone)
		}()
		ready, cc := context.WithTimeout(ctx, 5*time.Second)
		e = ownedListener(ready, tpws.Process.Pid)
		cc()
		if e != nil {
			return e
		}
		child := exec.Command(dest+"/voicebridge-relay", "--worker")
		workerLog := &boundedLog{}
		child.Stderr = workerLog
		stdin, e := child.StdinPipe()
		if e != nil {
			return e
		}
		defer stdin.Close()
		out, e := child.StdoutPipe()
		if e != nil {
			return e
		}
		if e = child.Start(); e != nil {
			return e
		}
		childDone := make(chan error, 1)
		go func() { childDone <- child.Wait() }()
		defer func() {
			stdin.Close()
			c, cc := context.WithTimeout(context.Background(), 3*time.Second)
			defer cc()
			stopChild(c, child, childDone)
		}()
		events := make(chan Status, 2)
		go func() {
			defer close(events)
			scanner := bufio.NewScanner(out)
			scanner.Buffer(make([]byte, 4096), 8192)
			for scanner.Scan() {
				var v Status
				if json.Unmarshal(scanner.Bytes(), &v) != nil {
					return
				}
				select {
				case events <- v:
				case <-ctx.Done():
					return
				}
			}
		}()
		timer := time.NewTimer(8 * time.Second)
		defer timer.Stop()
		started := false
		for {
			select {
			case <-ctx.Done():
				return nil
			case e = <-tpDone:
				tpDone <- e
				return fmt.Errorf("tpws stopped")
			case e = <-childDone:
				childDone <- e
				return fmt.Errorf("worker stopped: %v %s", e, workerLog.String())
			case <-timer.C:
				if !started {
					return fmt.Errorf("worker ready timeout")
				}
			case v, ok := <-events:
				if !ok {
					select {
					case e := <-childDone:
						childDone <- e
						return fmt.Errorf("worker stopped: %v %s", e, workerLog.String())
					case <-time.After(300 * time.Millisecond):
						return fmt.Errorf("worker status pipe closed")
					}
				}
				if v.State != "running" || v.UID != 65534 {
					return fmt.Errorf("worker did not drop privileges")
				}
				started = true
				timer.Stop()
				status.State = "running"
				status.Message = "Deneysel DNS + TCP aktarıcı çalışıyor"
				status.UID = v.UID
				status.DNS = v.DNS
				status.Redirected = v.Redirected
				status.TCP = v.TCP
				status.Rejected = v.Rejected
				status.Errors = v.Errors
				status.ConsoleActivity = v.ConsoleActivity
				save()
			}
		}
	}()
	return finalErr
}
func worker() error {
	// Parent starts this exact binary with only a fixed argument; config remains root-only.
	if os.Getppid() == 1 {
		return fmt.Errorf("supervisor required")
	}
	lan, e := discoverLAN()
	if e != nil {
		return e
	}
	conf, e := readConfig(dest+"/config.json", true)
	if e != nil {
		return e
	}
	if e = relay.ValidateClient(conf.PS5IP, net.ParseIP(lan.LocalIP), net.ParseIP(lan.Gateway), lan.subnet); e != nil {
		return e
	}
	listeners := []net.Listener{}
	defer func() {
		for _, l := range listeners {
			l.Close()
		}
	}()
	for _, port := range []string{"53", "443", "80"} {
		l, e := net.Listen("tcp4", net.JoinHostPort(lan.LocalIP, port))
		if e != nil {
			return fmt.Errorf("TCP%s unavailable: %w", port, e)
		}
		listeners = append(listeners, l)
	}
	udp, e := net.ListenPacket("udp4", net.JoinHostPort(lan.LocalIP, "53"))
	if e != nil {
		return e
	}
	defer udp.Close()
	if e = syscall.Setgroups([]int{65534}); e != nil {
		return e
	}
	if e = syscall.Setgid(65534); e != nil {
		return e
	}
	if e = syscall.Setuid(65534); e != nil {
		return e
	}
	if os.Geteuid() != 65534 {
		return fmt.Errorf("UID drop failed")
	}
	ctx, cancel := signal.NotifyContext(context.Background(), syscall.SIGTERM, syscall.SIGINT)
	defer cancel()
	go func() { io.Copy(io.Discard, os.Stdin); cancel() }()
	secure := relay.NewSecureResolver()
	s := &relay.Service{LocalIP: net.ParseIP(lan.LocalIP), ClientIP: net.ParseIP(conf.PS5IP), Policy: relay.Policy{LocalIP: net.ParseIP(lan.LocalIP), Normal: relay.RouterResolver(net.JoinHostPort(lan.Gateway, "53")), Secure: secure}, Dial: func(ctx context.Context, h string, p uint16) (net.Conn, error) {
		return relay.DialViaSOCKS(ctx, secure, socks, h, p)
	}}
	done := make(chan error, 3)
	go func() { done <- s.ServeDNS(ctx, udp, listeners[0]) }()
	go func() { done <- s.ServeTCP(ctx, listeners[1], 443) }()
	go func() { done <- s.ServeTCP(ctx, listeners[2], 80) }()
	tick := time.NewTicker(time.Second)
	defer tick.Stop()
	emit := func() error {
		return json.NewEncoder(os.Stdout).Encode(Status{ConsoleActivity: s.ConsoleActivity(), State: "running", UID: os.Geteuid(), DNS: s.Counters.DNS.Load(), Redirected: s.Counters.Redirected.Load(), TCP: s.Counters.TCP.Load(), Rejected: s.Counters.Rejected.Load(), Errors: s.Counters.Errors.Load()})
	}
	if e = emit(); e != nil {
		return e
	}
	for {
		select {
		case <-ctx.Done():
			return nil
		case e := <-done:
			if e == nil || errors.Is(e, net.ErrClosed) {
				return nil
			}
			return e
		case <-tick.C:
			if e = emit(); e != nil {
				return e
			}
		}
	}
}

// Child diagnostics are bounded, transient, and contain startup errors only.
type boundedLog struct {
	mu sync.Mutex
	b  []byte
}

func (l *boundedLog) Write(p []byte) (int, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	n := len(p)
	left := 1024 - len(l.b)
	if len(p) > left {
		p = p[:left]
	}
	l.b = append(l.b, p...)
	return n, nil
}
func (l *boundedLog) String() string { l.mu.Lock(); defer l.mu.Unlock(); return string(l.b) }
