package main

import (
	"fmt"
	"path/filepath"
	"testing"
	"time"
)

const failure = "DeviceComm err [TEST]: Preheat Read FW version: FAILED"
const connected = "ESDAppController inf Device connected, id: @(1)[4057/132/TEST], serial number: TEST, firmware version: 2.0.3.9, bcdDevice: 1.10"

var now = time.Date(2026, 1, 1, 1, 0, 0, 0, time.UTC)

func line(msg string) string {
	return fmt.Sprintf("%s  42-123 %s\n", now.Add(-time.Minute).Format(time.RFC3339Nano), msg)
}

func TestLog(t *testing.T) {
	bad := line(failure)
	good := line(connected)
	for _, tc := range []struct {
		log  string
		want string
	}{
		{"", ""}, {"garbage", ""}, {bad, "failed"}, {bad + line("device purged @(1)[4057/132/TEST]"), "failed"},
		{bad + good, "healthy"}, {good + bad, "failed"},
		{bad + line("device detached @(1)[4057/132/TEST]"), ""},
		{bad + line("Session -> suspend"), ""}, {bad + line("Session -> resume"), ""},
		{line("DeviceComm err [OTHER]: Preheat Read FW version: FAILED"), ""},
		{line("Device connected, id: @(1)[4057/132/TEST], firmware version: ,"), ""},
	} {
		if got := latest(tc.log, "42", "TEST"); got.Kind != tc.want {
			t.Errorf("%q got %q want %q", tc.log, got.Kind, tc.want)
		}
	}
	if latest(bad, "43", "TEST").Kind != "" {
		t.Fatal("previous process")
	}
}
func TestOneReset(t *testing.T) {
	path := filepath.Join(t.TempDir(), "state")
	tick := func(offset, event time.Duration, kind, want string) {
		t.Helper()
		s, err := load(path)
		if err != nil {
			t.Fatal(err)
		}
		a := s.decide(now.Add(offset), Event{kind, now.Add(event)})
		if a != want {
			t.Fatalf("at %s got %q want %q", offset, a, want)
		}
		if err := save(path, s); err != nil {
			t.Fatal(err)
		}
	}
	tick(0, -time.Second, "failed", "")
	tick(0, -time.Minute, "failed", "reset")
	tick(time.Minute, 0, "failed", "")
	tick(2*time.Minute, 0, "failed", "notify")
	tick(time.Hour, -time.Minute, "healthy", "")
	tick(time.Hour, time.Minute, "failed", "")
	tick(time.Hour, 59*time.Minute, "healthy", "recovered")
	tick(time.Hour, 59*time.Minute, "failed", "")
	tick(61*time.Minute, 60*time.Minute, "failed", "reset")
	tick(62*time.Minute, 62*time.Minute, "healthy", "recovered")
	tick(63*time.Minute, 62*time.Minute+time.Second, "failed", "")
	tick(72*time.Minute, 62*time.Minute+time.Second, "failed", "reset")
}
func TestInvalidState(t *testing.T) {
	if _, err := load("main_test.go"); err == nil {
		t.Fatal("corrupt state must block reset")
	}
}

func TestAbsentDevice(t *testing.T) {
	path := filepath.Join(t.TempDir(), "absent")
	if err := check(path, Event{"failed", time.Now().Add(-time.Minute)}, "IMPOSSIBLE/TEST"); err != nil {
		t.Fatal(err)
	}
	if s, err := load(path); err != nil || s.Pending {
		t.Fatal("absent device consumed an attempt")
	}
}

func TestTravel(t *testing.T) {
	if docked("absent test hub") {
		t.Fatal("missing dock")
	}
	path := filepath.Join(t.TempDir(), "state")
	pending := State{Reset: time.Now().Add(-time.Hour), Pending: true}
	if err := save(path, pending); err != nil {
		t.Fatal(err)
	}
	if err := check(path, Event{}, "IMPOSSIBLE/TEST"); err != nil {
		t.Fatal(err)
	}
	s, err := load(path)
	if err != nil || s.Notified || !s.Pending {
		t.Fatal("unplugged deck must not notify or rearm")
	}
}
