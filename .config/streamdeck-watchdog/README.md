# Stream Deck watchdog

A macOS LaunchAgent exits immediately when the CalDigit TS4 is absent.  With the TS4 attached, it checks the running Stream Deck app's active log every 30 seconds.  If a Stream Deck Plus firmware read has failed for at least 10 seconds, it asks IOKit to reconnect that USB device by vendor ID, product ID and serial number.  It skips detached devices, suspended sessions and old app processes.

The watchdog records the attempt before the reset.  Only a later connection with a firmware version rearms it.  Resets must also be at least ten minutes apart.  If the Deck is still attached after 90 seconds without confirmation, the watchdog requests one macOS notification.  Replug the Deck if recovery fails.

## Installation

Install with Go, Xcode Command Line Tools and mise available.

```sh
mise --cd ~/.config/streamdeck-watchdog run install
```

Check the job and its recovery log.

```sh
/usr/bin/launchctl print "gui/$(/usr/bin/id -u)/com.tammersaleh.streamdeck-watchdog"
/usr/bin/tail ~/Library/Logs/streamdeck-watchdog.log
```

Run tests without resetting hardware.

```sh
mise --cd ~/.config/streamdeck-watchdog run test
```

Remove the job and executable.

```sh
mise --cd ~/.config/streamdeck-watchdog run uninstall
```

Uninstall preserves the log and per-device state in `~/Library/Application Support/StreamDeckWatchdog/`.  The parser depends on Stream Deck 8's log format.  Check `~/Library/Logs/ElgatoStreamDeck/StreamDeck.log` for `Read FW version: FAILED` if a future update changes detection.
