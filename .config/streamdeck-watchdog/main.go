package main

import (
	"fmt"
	"log"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"syscall"
	"time"
)

func main() {
	if !docked("TS4 USB2.0 Hub") {
		return
	}
	home, err := os.UserHomeDir()
	if err != nil {
		log.Fatal(err)
	}
	dir := filepath.Join(home, "Library/Application Support/StreamDeckWatchdog")
	if err = os.MkdirAll(dir, 0700); err != nil {
		log.Fatal(err)
	}
	lock, err := os.OpenFile(filepath.Join(dir, "lock"), os.O_CREATE|os.O_RDWR, 0600)
	if err != nil {
		log.Fatal(err)
	}
	defer lock.Close()
	if err = syscall.Flock(int(lock.Fd()), syscall.LOCK_EX|syscall.LOCK_NB); err != nil {
		log.Fatal(err)
	}
	out, err := exec.Command("/usr/bin/pgrep", "-x", "Stream Deck").Output()
	pid := strings.TrimSpace(string(out))
	if err != nil || !regexp.MustCompile("^[0-9]+$").MatchString(pid) {
		return
	}
	b, err := os.ReadFile(filepath.Join(home, "Library/Logs/ElgatoStreamDeck/StreamDeck.log"))
	if err != nil {
		log.Fatal(err)
	}
	serials := map[string]bool{}
	for _, m := range regexp.MustCompile(`\[4057/132/([A-Za-z0-9_-]+)\]`).FindAllSubmatch(b, -1) {
		serials[string(m[1])] = true
	}
	for serial := range serials {
		if err := check(filepath.Join(dir, serial+".json"), latest(string(b), pid, serial), serial); err != nil {
			log.Print(err)
		}
	}
}

func check(path string, e Event, serial string) error {
	s, err := load(path)
	if err != nil {
		return err
	}
	before := s
	action := s.decide(time.Now(), e)
	if s == before {
		return nil
	}
	if (action == "reset" || action == "notify") && !present(serial) {
		return nil
	}
	// Persist the attempt before touching USB, even if the process dies mid-reset.
	if err = save(path, s); err != nil {
		return err
	}
	switch action {
	case "reset":
		log.Print("Resetting Stream Deck Plus after firmware read failure")
		return reset(serial)
	case "recovered":
		log.Print("Stream Deck read the firmware successfully after reset")
	case "notify":
		log.Print("Recovery unconfirmed.  Automatic resets paused until a successful connection.")
		out, err := exec.Command("/usr/bin/osascript", "-e", `display notification "Reconnect the Stream Deck.  Automatic resets paused until it reconnects." with title "Stream Deck recovery unconfirmed"`).CombinedOutput()
		if err != nil {
			return fmt.Errorf("notification: %w %s", err, out)
		}
	}
	return nil
}
