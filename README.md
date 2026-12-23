<div align="center">

<img src="docs/images/icon.png" width="128" alt="The Doppio icon: a glass cup of coffee under a night sky">

# Doppio

**Keeps your MacBook awake with the lid closed, on battery and without an external display.**

[![CI](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml/badge.svg)](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml)
[![Version 0.1.0](https://img.shields.io/badge/version-0.1.0-blue)](CHANGELOG.md)
[![macOS 26 or later](https://img.shields.io/badge/macOS-26%2B-blue)](#requirements)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

English · [Polski](README.pl.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/status-dark.png">
  <img src="docs/images/en/status-light.png" width="376" align="middle" alt="The top of the Doppio menu: Stay Awake until 18:50, 3 hr 42 min remaining, battery 64%">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/time-limit-dark.png">
  <img src="docs/images/en/time-limit-light.png" width="376" align="middle" alt="The time limit window: a 24-hour dial set to 07:30 tomorrow">
</picture>

</div>

Start a long Claude Code task, turn on Stay Awake in the menu bar, close the lid and walk away. Your MacBook keeps working, and you follow the session from your phone through [Remote Control](https://code.claude.com/docs/en/remote-control). A build, a download or a backup works just as well.

`caffeinate` is not enough here: without an external display, closing the lid puts a MacBook to sleep anyway. Doppio turns off sleep for the whole system through a small helper, its only part that runs as root ([How it works](#how-it-works)).

Stay Awake runs with no time limit or until a time you set. It also ends on its own before the battery runs out or the Mac overheats.

For now, Doppio does this one thing. A command that puts the MacBook to sleep from your phone is the next stage.

## Requirements

- a MacBook with Apple silicon
- macOS 26 or later
- the Command Line Tools, up to date (step 1 below); Xcode is not needed
- an administrator account, because the installer uses `sudo`; Doppio then works only in the account that installed it

## Install

There is no ready-made download yet, because Doppio is not signed with an Apple Developer ID. You build it from source on your own Mac; the build itself takes a minute or two. Paste each command below into Terminal (Applications > Utilities) and press Return.

1. Install the Command Line Tools, if you do not have them yet:

   ```bash
   xcode-select --install
   ```

   A window opens: click Install and wait until it finishes before you go on. If Terminal says that the tools are already installed, just make sure that no update to them is waiting in System Settings > General > Software Update.

   If Terminal shows “Possible Malware, Paste Blocked”, this is how macOS warns people who rarely use Terminal. Check the command, then choose Paste Anyway.

2. Download the source code:

   ```bash
   git clone https://github.com/pdudzinsky/doppio.git
   cd doppio
   ```

3. Optional: try the demo first. It shows the real menu, with a “Demo mode” row, but installs nothing and leaves sleep alone. Quit it from its own menu.

   ```bash
   make run-mock
   ```

4. Install Doppio. Part of it runs as root, so read [scripts/install.sh](scripts/install.sh) before you type your password. Terminal shows nothing while you type it.

   ```bash
   make install
   ```

   macOS may tell you that Doppio added background items: these are its helper and the app, which opens at login. Installing also quits the demo, if it is still running.

5. Click the cup in the menu bar and choose Turn On Stay Awake: the cup fills with coffee. If you cannot see the cup (a full menu bar hides icons, also behind the notch), open Doppio from Spotlight; its menu then opens at the pointer.

### What gets installed

| Path | What it is |
| --- | --- |
| `/Applications/Doppio.app` | the menu bar app |
| `/Library/PrivilegedHelperTools/com.doppio.helper` | the helper, which runs as root |
| `/Library/LaunchDaemons/com.doppio.helper.plist` | starts the helper with the Mac |
| `/Library/Application Support/Doppio/` | the helper’s configuration and state |
| `~/Library/LaunchAgents/com.doppio.app.plist` | opens the app at login |

### Update

If the source code is somewhere other than `~/doppio`, change the first line:

```bash
cd ~/doppio
git pull
make install
```

If you downloaded a release as a zip file, `git pull` does not work there: download the [newest release](https://github.com/pdudzinsky/doppio/releases/latest) and run `make install` in its folder.

Installing turns off Stay Awake; turn it on again afterwards.

### Uninstall

```bash
cd ~/doppio
make uninstall
```

This removes everything in the table and Doppio’s settings, and restores sleep if Doppio had turned it off. The folder with the source code stays; you can delete it afterwards. If it is already gone, clone it again first.

## Using Doppio

A click, a right-click and a Control-click on the cup open the same menu. Opening Doppio again from the Finder or Spotlight opens it too.

- **The cup**: empty when Stay Awake is off, with coffee and steam when it is on. A dot in the corner means an unread notice, a “!” something you need to take care of, and a dimmed cup that Doppio is connecting to the helper.
- **The top of the menu** shows the status: the mode and when it ends (“Stay Awake until 18:50”, “3 hr 42 min remaining”), whether your Mac sleeps when you close the lid, the battery, and what keeps Stay Awake from turning on, or what ended it and when.
- **Commands**: Turn On Stay Awake, Turn On with Time Limit › (For 1 Hour, For 2 Hours or For 4 Hours, each with its end time, or Until a Specific Time…), and while Stay Awake is on, Turn Off Stay Awake and Change Time Limit › (the same choices, No Time Limit and, when a limit is set, Extend by 1 Hour).
- **When needed**: Restore Sleep, Copy Recovery Command and Clear Notice.
- **Always**: Recovery Guide (RECOVERY.md in a window) and Quit Doppio (⌘Q). Quitting turns off Stay Awake.

### When Stay Awake ends on its own

- the time limit runs out;
- on battery, the charge falls below 20% or less than 30 min of battery remains (turning Stay Awake on needs at least 25%);
- macOS reports that the battery is critically low;
- the battery reaches 45 °C or your Mac gets too hot;
- the app is gone for more than 120 s;
- your Mac restarts or the helper quits unexpectedly;
- another app, or the recovery command below, turns sleep back on.

If the lid is closed, your Mac then goes to sleep. The menu shows why Stay Awake ended and, if the app was running at the time, when. The icon gets a dot until you open the menu. The end of a time limit is the exception: only a quiet “Time limit ended at …” row, without a dot.

### Before you close the lid

A closed MacBook that stays awake gets warm. Leave it where air can move around it, not in a bag or under a blanket. While sleep is turned off, macOS itself does not put the Mac to sleep when it overheats or the battery is critically low. Doppio watches both and ends Stay Awake instead.

Closing the lid also turns off the display. Whether your Mac locks then, and how soon, is up to System Settings > Lock Screen (“Require password after screen saver begins or display is turned off”).

## In an emergency

`sudo pmset -a disablesleep 0` always restores sleep. [RECOVERY.md](RECOVERY.md) covers the rest; the menu shows it as Recovery Guide, with a button that copies the command.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/recovery-guide-dark.png">
  <img src="docs/images/en/recovery-guide-light.png" width="600" alt="The Recovery Guide window: the command that restores sleep, with a Copy button, the steps, and other situations below">
</picture>
</div>

## How it works

Doppio uses the system-wide `SleepDisabled` setting (`pmset -a disablesleep`), which only root can change.

- **Doppio.app** is the menu bar app. It runs as you and changes no power settings itself.
- **doppiod** is a small helper that runs as root (a LaunchDaemon). Only the helper changes `SleepDisabled`. It also enforces the time limit and the battery and temperature limits, and restores sleep after a crash, a restart or an uninstall.
- The app and the helper talk over XPC. The helper accepts connections only from the user who installed it. [SECURITY.md](SECURITY.md) describes the limits of that check.

## Language

Doppio speaks English and Polish. It takes its language from macOS: whichever of the two comes first in the Preferred Languages list (System Settings > General > Language & Region), or English when neither is on the list. To choose a language for Doppio alone, add Doppio under Applications in the same settings, or run this command (for Polish, `pl` instead of `en`):

```bash
defaults write com.doppio.app AppleLanguages -array en
```

To undo it: `defaults delete com.doppio.app AppleLanguages`. After any of these changes, quit Doppio and open it again (quitting turns off Stay Awake). `make install` and `make uninstall` always print in English.

## Development

| Command | What it does |
| --- | --- |
| `make test` | runs the tests; none of them changes the power settings |
| `make run-mock` | opens the demo (a “Demo mode” row in the menu), without the helper |
| `make snapshots` | renders the menu header, icons and windows to `build/snapshots`, with the menu structure (`menus.txt`) |
| `make readme-images` | redraws the pictures in this README from the snapshots |
| `make icon` | redraws the icon, `Resources/AppIcon.icns`, from `scripts/icon.swift` |
| `make help` | lists every target |

[CONTRIBUTING.md](CONTRIBUTING.md) explains how the code is laid out and what a pull request needs. [CHANGELOG.md](CHANGELOG.md) lists what changed. Please report bugs and ideas as [issues](https://github.com/pdudzinsky/doppio/issues), and security problems the way [SECURITY.md](SECURITY.md) describes.

## License

MIT, see [LICENSE](LICENSE).

Doppio is an independent project, not affiliated with or endorsed by Anthropic.
