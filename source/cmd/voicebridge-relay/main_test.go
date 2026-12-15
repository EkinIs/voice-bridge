package main

import (
	"context"
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

// Configuration must reject extra JSON fields, symlinks and noncanonical addresses.
func TestReadConfig(t *testing.T) {
	d := t.TempDir()
	p := filepath.Join(d, "config.json")
	for _, bad := range []string{`{"ps5IP":"192.168.50.21","extra":true}`, `{"ps5IP":"192.168.50.21;id"}`, `{"ps5IP":"192.168.50.21"} {}`} {
		os.WriteFile(p, []byte(bad), 0600)
		if _, e := readConfig(p, false); e == nil {
			t.Fatal("accepted", bad)
		}
	}
	os.WriteFile(p, []byte(`{"ps5IP":"192.168.50.21"}`), 0600)
	c, e := readConfig(p, false)
	if e != nil || c.PS5IP != "192.168.50.21" {
		t.Fatal(c, e)
	}
	os.Symlink(p, p+"link")
	if _, e = readConfig(p+"link", false); e == nil {
		t.Fatal("followed symlink")
	}
}

// Parent cancellation must reap a real long-lived process, not leave an orphan listener.
func TestStopChild(t *testing.T) {
	c := exec.Command("/bin/sleep", "60")
	if e := c.Start(); e != nil {
		t.Fatal(e)
	}
	done := make(chan error, 1)
	go func() { done <- c.Wait() }()
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	stopChild(ctx, c, done)
	if c.ProcessState == nil || !c.ProcessState.Exited() && c.ProcessState.String() == "" {
		t.Fatal("child not reaped")
	}
}
func TestStatusAtomic(t *testing.T) {
	p := filepath.Join(t.TempDir(), "status.json")
	if e := writeJSON(p, Status{State: "running", LocalIP: "192.168.50.6"}, 0644); e != nil {
		t.Fatal(e)
	}
	b, _ := os.ReadFile(p)
	var s Status
	if e := json.Unmarshal(b, &s); e != nil || s.State != "running" {
		t.Fatal(s, e)
	}
}
