package main

import (
	"encoding/json"
	"os"
	"strings"
	"time"
)

type Event struct {
	Kind string
	At   time.Time
}

// Only the active log can authorize a reset.  A purge follows a failed read.
func latest(log, pid, serial string) Event {
	var e Event
	for line := range strings.Lines(log) {
		stamp, body, ok := strings.Cut(line, " ")
		if !ok || !strings.HasPrefix(strings.TrimSpace(body), pid+"-") {
			continue
		}
		at, err := time.Parse(time.RFC3339Nano, stamp)
		if err != nil {
			continue
		}
		switch {
		case strings.Contains(body, "Session ->"):
			e = Event{}
		case strings.Contains(body, "["+serial+"]") && strings.Contains(body, "Read FW version: FAILED"):
			e = Event{"failed", at}
		case strings.Contains(body, "[4057/132/"+serial+"]"):
			if strings.Contains(body, "device detached") || strings.Contains(body, "device attached") {
				e = Event{}
			}
			if strings.Contains(body, "Device connected,") {
				e = Event{}
				_, v, ok := strings.Cut(body, "firmware version: ")
				if ok && len(v) > 0 && v[0] >= '0' && v[0] <= '9' {
					e = Event{"healthy", at}
				}
			}
		}
	}
	return e
}

type State struct {
	Reset, Healthy    time.Time
	Pending, Notified bool
}

func (s *State) decide(now time.Time, e Event) string {
	if e.Kind == "healthy" && !e.At.After(now) && e.At.After(s.Reset) && e.At.After(s.Healthy) {
		s.Healthy = e.At
		if s.Pending {
			s.Pending = false
			s.Notified = false
			return "recovered"
		}
	}
	if s.Pending {
		if !s.Notified && now.Sub(s.Reset) >= 90*time.Second {
			s.Notified = true
			return "notify"
		}
		return ""
	}
	if e.Kind == "failed" && e.At.After(s.Healthy) && e.At.After(s.Reset) && now.Sub(e.At) >= 10*time.Second && now.Sub(s.Reset) >= 10*time.Minute {
		s.Reset = now
		s.Pending = true
		return "reset"
	}
	return ""
}

func load(path string) (State, error) {
	var s State
	b, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		return s, nil
	}
	if err != nil {
		return s, err
	}
	err = json.Unmarshal(b, &s)
	return s, err
}

func save(path string, s State) error {
	b, err := json.Marshal(s)
	if err != nil {
		return err
	}
	tmp := path + ".tmp"
	if err = os.WriteFile(tmp, b, 0600); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}
