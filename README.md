<div align="center">

<img src="docs/images/icon.png" width="128" alt="The Doppio icon: a glass cup of coffee under a night sky">

# Doppio

*A double. Lid on. To go.*

**Keeps your MacBook awake with the lid closed, on battery and without an external display.**

[![CI](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml/badge.svg)](https://github.com/pdudzinsky/doppio/actions/workflows/ci.yml)
[![Version 0.1.0](https://img.shields.io/badge/version-0.1.0-blue)](CHANGELOG.md)
[![macOS 26 or later](https://img.shields.io/badge/macOS-26%2B-blue)](#requirements)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

English · [Polski](README.pl.md)

<img src="docs/images/en/demo.gif" width="860" alt="Animation, 30 seconds. Closing the lid puts the MacBook to sleep, and Claude Code stops with it. With Doppio turned on in the menu bar, Claude keeps working with the lid closed, and the session goes on from a phone. Then Claude gets a long job with the words “When you’re done with everything, put the Mac to sleep”, finishes it and puts the Mac to sleep itself.">

</div>

Type `/remote-control` in Claude Code, start a long task, turn on Stay Awake in the menu bar, close the lid and walk away. Your MacBook keeps working, and you follow the session from your phone through [Remote Control](https://code.claude.com/docs/en/remote-control).

## Why Doppio

A doppio is a double espresso. This one is for your MacBook.

Claude Code can work for hours without you, and with Remote Control you run its session from your phone. But the session lives on your MacBook: close the lid, and the Mac goes to sleep, the work stops halfway, and you cannot wake it from your phone.

Doppio is made for agents that work while you are away from the computer. Keeping the Mac awake is only half of that. Nobody is there to watch it, so staying awake has to end on its own when something goes wrong, and a message to the agent has to be enough to put the Mac to sleep.

macOS has a few ways to keep a Mac awake, but each lacks something here:

| Way | What is missing |
| --- | --- |
| `caffeinate` in Terminal | On battery, closing the lid puts the Mac to sleep anyway. |
| An external display | It keeps a closed MacBook awake, but only at your desk and, as a rule, with the power adapter connected. |
| `sudo pmset -a disablesleep 1` | It works with the lid closed, but it stays on until someone remembers to turn it off. Until then, macOS does not put the Mac to sleep even when the battery is critically low or the Mac overheats. |

Doppio changes the same system setting as `pmset` in the table and adds what is missing there. You turn Stay Awake on in the menu bar, and it ends on its own: at the time you set, before the battery runs out, when the Mac gets too hot, after a restart, and when the app stops working. A small helper takes care of that, the only part of Doppio that runs as root ([How it works](#how-it-works)).

Other apps keep a closed MacBook awake too, for example [Amphetamine](https://apps.apple.com/us/app/amphetamine/id937984704?mt=12) or the open-source [Double Shot](https://github.com/noahelhadedy/double-shot) and [Sleepless](https://github.com/Aboudjem/Sleepless). What sets Doppio apart is the conversation with the agent: you tell Claude Code, also from your phone, when the Mac may sleep, and Claude Code puts it to sleep.

## What you can use it for

- **A long task for the agent before you leave.** Give it to Claude Code, close the lid and go. Add “when you’re done, put the laptop to sleep”, and you come back to finished work and a sleeping Mac ([how to set it up](#put-the-macbook-to-sleep-from-your-phone)).
- **The next task from your phone.** The session goes on while you are out: you answer the agent’s questions and tell it what to do next.
- **Other long jobs.** A long build, a large download or a backup: the MacBook finishes it with the lid closed. Connect the power adapter for the longest ones: on battery, Stay Awake ends below 20%.
- **Work until a set time.** Turn on Stay Awake for 1, 2 or 4 hours, or until 23:30. Then the Mac sleeps as usual again, even if you forget about it.

## Requirements

- a MacBook with Apple silicon
- macOS 26 or later
- the Command Line Tools, up to date (step 1 below); Xcode is not needed
- an administrator account, because the installer uses `sudo`; Doppio then works only in the account that installed it
- to run the session from your phone: Claude Code signed in through claude.ai (an API key is not enough) and [Remote Control](https://code.claude.com/docs/en/remote-control); on Team and Enterprise plans, an Owner has to turn it on first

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

3. Optional: try the demo first. A cup appears in the menu bar: click it to see the real menu, with a “Demo mode” row. The demo installs nothing and leaves sleep alone. Quit it from its own menu.

   ```bash
   make run-mock
   ```

4. Install Doppio. Part of it runs as root, so read [scripts/install.sh](scripts/install.sh) before you type your password. Terminal shows nothing while you type it.

   ```bash
   make install
   ```

   macOS may tell you that Doppio added background items: these are its helper and the app, which opens at login. Installing also quits the demo, if it is still running.

5. Click the cup in the menu bar and choose Turn On Stay Awake: the cup fills with coffee. If you cannot see the cup (a full menu bar hides icons, also behind the notch), open Doppio from Spotlight; its menu then opens at the pointer. Before you close the lid, put the MacBook where air can move around it, [not in a bag](#before-you-close-the-lid).

6. If you use Claude Code, let it put the MacBook to sleep when you ask, also from your phone, as in the animation above. [What this changes](#set-up-claude-code).

   ```bash
   make claude-code
   ```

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

Installing turns off Stay Awake; turn it on again afterwards. If you [set up Claude Code](#set-up-claude-code), run `make claude-code` again too: the skill and its rules may have changed.

### Uninstall

```bash
cd ~/doppio
make uninstall
```

This removes everything in the table and Doppio’s settings, and restores sleep if Doppio had turned it off. The folder with the source code stays; you can delete it afterwards. If it is already gone, clone it again first. If you [set up Claude Code](#set-up-claude-code), also delete `~/.claude/skills/doppio` and Doppio’s lines in `~/.claude/settings.json`.

## Using Doppio

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/status-dark.png">
  <img src="docs/images/en/status-light.png" width="376" align="middle" alt="The top of the Doppio menu: Stay Awake until 18:50, 3 hr 42 min remaining, battery 64%">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/en/time-limit-dark.png">
  <img src="docs/images/en/time-limit-light.png" width="376" align="middle" alt="The time limit window: a 24-hour dial set to 07:30 tomorrow">
</picture>

</div>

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

## Put the MacBook to sleep from your phone

First [set up Claude Code](#set-up-claude-code), once, while you are at the Mac, and type `/remote-control` in the session you want to run from your phone. On the phone, you find it in the Code tab of the Claude app, or at [claude.ai/code](https://claude.ai/code). Then tell Claude Code “you can put the laptop to sleep now”, or say in advance “when you’re done, put the laptop to sleep” or “put the laptop to sleep at 23:30”. The answer tells you when Stay Awake ends: in two minutes, unless you name another time. A MacBook with the lid closed then goes to sleep. Until then you can still write “no, wait”.

- To wake the Mac, open the lid; you cannot do that from your phone. Every Claude Code session on the Mac pauses until then.
- With the lid open, the Mac does not go to sleep at that time, only when you close the lid, or once it is idle. Apps can prevent the second, and the Claude app is one of them.

Claude Code uses three commands, which work in Terminal and in scripts as well. None of them turns Stay Awake on.

| Command | What it does |
| --- | --- |
| `/Applications/Doppio.app/Contents/MacOS/Doppio sleep` | ends Stay Awake in two minutes, unless it ends sooner anyway |
| `/Applications/Doppio.app/Contents/MacOS/Doppio sleep 23:30` | ends it at that time instead (24-hour clock), today or tomorrow, even if a time limit would end it sooner |
| `/Applications/Doppio.app/Contents/MacOS/Doppio cancel` | takes `sleep` back, also several in a row: Stay Awake gets the time limit it had before them, unless that is sooner |
| `/Applications/Doppio.app/Contents/MacOS/Doppio status` | says whether Stay Awake is on, and until when |

Each prints one line. The exit code is 0 when the command did its job.

### Set up Claude Code

First [update](#update) Doppio, unless you have just installed it. Then run this; if the source code is somewhere other than `~/doppio`, change the first line:

```bash
cd ~/doppio
make claude-code
```

It changes two things in `~/.claude`, the folder of Claude Code, and leaves all other settings and files there as they are:

1. It adds the [skill](integrations/claude-code/doppio/SKILL.md) that tells Claude Code when to use the commands.

2. It adds the entries below to `settings.json`. With the three rules, Claude Code runs the commands without asking while you are away. The last entry matters only if you use the sandbox of Claude Code, which would otherwise keep the commands away from the helper.

   ```json
   {
     "permissions": {
       "allow": [
         "Bash(/Applications/Doppio.app/Contents/MacOS/Doppio sleep *)",
         "Bash(/Applications/Doppio.app/Contents/MacOS/Doppio cancel)",
         "Bash(/Applications/Doppio.app/Contents/MacOS/Doppio status)"
       ]
     },
     "sandbox": {
       "excludedCommands": [
         "/Applications/Doppio.app/Contents/MacOS/Doppio *"
       ]
     }
   }
   ```

If a session that was already open does not know the skill, type `/reload-skills` in it.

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
- The app and its commands talk to the helper over XPC. The helper accepts connections only from the user who installed it. [SECURITY.md](SECURITY.md) describes the limits of that check.

## Language

Doppio speaks English and Polish. It takes its language from macOS: whichever of the two comes first in the Preferred Languages list (System Settings > General > Language & Region), or English when neither is on the list. To choose a language for Doppio alone, add Doppio under Applications in the same settings, or run this command (for Polish, `pl` instead of `en`):

```bash
defaults write com.doppio.app AppleLanguages -array en
```

To undo it: `defaults delete com.doppio.app AppleLanguages`. After any of these changes, quit Doppio and open it again (quitting turns off Stay Awake). The commands, `make install`, `make claude-code` and `make uninstall` always print in English.

## Development

| Command | What it does |
| --- | --- |
| `make test` | runs the tests; none of them changes the power settings |
| `make run-mock` | opens the demo (a “Demo mode” row in the menu), without the helper |
| `make snapshots` | renders the menu header, icons and windows to `build/snapshots`, with the menu structure (`menus.txt`) |
| `make readme-images` | redraws the still pictures in this README from the snapshots |
| `make icon` | redraws the icon, `Resources/AppIcon.icns`, from `scripts/icon.swift` |
| `make help` | lists every target |

[CONTRIBUTING.md](CONTRIBUTING.md) explains how the code is laid out and what a pull request needs. [CHANGELOG.md](CHANGELOG.md) lists what changed. Please report bugs and ideas as [issues](https://github.com/pdudzinsky/doppio/issues), and security problems the way [SECURITY.md](SECURITY.md) describes.

## License

MIT, see [LICENSE](LICENSE).

Doppio is an independent project, not affiliated with or endorsed by Anthropic.
