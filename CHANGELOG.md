# Changelog

What changed in Doppio, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## 0.1.0 - 2026-12-28

The first release.

### Added

- Stay Awake: keeps a MacBook awake with the lid closed, on battery and without an external display.
- A time limit: 1, 2 or 4 hours, or until a time picked on a 24-hour dial. It can be extended, changed or removed while Stay Awake is on.
- Guards that end Stay Awake when the battery is low, critically low or hot, or when the Mac gets too hot.
- A root helper that is the only part to change `SleepDisabled`. It restores sleep after a crash, a restart or an uninstall, and when the app has been gone for more than 120 s.
- A menu bar menu with the status, the commands, and the reason when Stay Awake ended on its own.
- A Recovery Guide window that also works when the helper does not.
- Three commands for Terminal, scripts and agents (the program is `/Applications/Doppio.app/Contents/MacOS/Doppio`): `Doppio sleep` ends Stay Awake in two minutes, or at a time you give (`Doppio sleep 23:30`), so that a MacBook with the lid closed goes to sleep, `Doppio cancel` takes that back, and `Doppio status` says whether Stay Awake is on and until when.
- A skill for Claude Code that uses them when you tell it to put the laptop to sleep, also from your phone. `make claude-code` [sets it up](https://github.com/pdudzinsky/doppio#set-up-claude-code).
- English and Polish, chosen by macOS.
- `make install` and `make uninstall`, and a demo that installs nothing and leaves sleep alone (`make run-mock`).
