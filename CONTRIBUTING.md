# Contributing to Doppio

Bug reports, ideas, translations and code are all welcome. For anything bigger than a small fix, please open an issue first, so that we can agree on the approach before you write it.

By taking part you agree to follow the [code of conduct](CODE_OF_CONDUCT.md). Report security problems the way [SECURITY.md](SECURITY.md) describes, not in a public issue.

## Set up

You need what the README lists under [Requirements](README.md#requirements). Xcode is not needed.

```bash
git clone https://github.com/pdudzinsky/doppio.git
cd doppio
make test
make run-mock
```

For a pull request, clone your own fork instead. `make test` runs the unit tests, `make run-mock` opens the app with a demo helper, and `make help` lists every other target.

## Never change the power settings from a test

The real helper turns off sleep for the whole Mac, and it can put the Mac to sleep. Tests must do neither:

- Unit tests use the in-memory stand-ins in `Sources/DoppioCore/Fakes.swift`: `MemoryFlag`, `FixedPower`, `RecordingSleeper` and `MemoryStore`.
- `make run-mock` and `make snapshots` run without the helper.
- A test may read the setting (`PmsetFlag().readSleepDisabled()` runs `pmset -g`) but never change it: no `pmset` command that writes, no `writeSleepDisabled` on a real `PmsetFlag`, no `IOPMSleeper`. Do not start `doppiod` by hand.
- `Doppio sleep` and `Doppio cancel` talk to the installed helper even when you run them from `.build` or `build`. Test them with the stand-ins, like the helper (`Tests/DoppioMenuTests/TerminalCommandTests.swift`).

To try a change with the real helper, install it with `make install`. If your Mac then won’t sleep, run `sudo pmset -a disablesleep 0`.

## Where things are

| Folder | What is in it |
| --- | --- |
| `Sources/DoppioCore` | the helper’s engine, the guards, the time limit, the state file and the XPC protocol |
| `Sources/doppiod` | the root helper: runs the engine under launchd |
| `Sources/DoppioMenu` | what the menu shows and says, in both languages, and what the commands do and answer, without AppKit |
| `Sources/Doppio` | the app: the menu, the windows, the icon and the snapshots |
| `Tests` | tests of `DoppioCore` and `DoppioMenu` (Swift Testing) |
| `scripts` | installing, uninstalling, setting up Claude Code, and drawing the icon and the README’s pictures |
| `Resources` | `Info.plist` and the icon |
| `integrations` | the skill for Claude Code |

## What to keep in step

- **Texts**: every text is declared in the `Words` protocol (`Sources/DoppioMenu/Language.swift`) and has an English and a Polish version, in `English.swift` and `Polish.swift` beside it. A text missing in one of them does not compile. A new text also goes into `Catalog` and `TableTests.polish` in `Tests/DoppioMenuTests/LanguageTests.swift`. If you do not speak Polish, put the English text in both and say so in the pull request; the test `polishHasNoEnglish` may then fail until the Polish text is there. The answers of the commands (`Sources/DoppioMenu/TerminalCommand.swift`) are the exception: they are in English only.
- **Documents**: `README.md` and `README.pl.md` say the same, and so do `RECOVERY.md` and `RECOVERY.pl.md`. The app shows the recovery guide in a window and reads its headings, steps and commands, so run `make test` after you change it. The commands for Claude Code are in both READMEs, in `scripts/claude-code.sh` and in `integrations/claude-code/doppio/SKILL.md`, and the tests compare them all with the program.
- **Protocol**: the app and the helper compare `DoppioIDs.protocolVersion`. The comment beside it in `Sources/DoppioCore/Shared.swift` says when to raise it.
- **Looks**: after a visible change run `make snapshots` and look through `build/snapshots`. `make readme-images` redraws the still pictures in the README; no command here redraws the animation at its top (`demo.gif`).
- **Changelog**: add a line under “Unreleased” in [CHANGELOG.md](CHANGELOG.md) for every change a user can notice. If the heading is not there, add it above the newest release.

## Commits and pull requests

- Write commit subjects as `type: what changes`, for example `fix: keep the time limit after the lid opens`. The types are `feat`, `fix`, `docs`, `test`, `refactor`, `ci` and `chore`.
- Keep a pull request to one topic, and say how you checked it.
- `make test` must pass; the one accepted failure is `polishHasNoEnglish` while a Polish text is still missing. On every pull request CI builds the app, runs the tests, installs and removes Doppio on a clean Mac, and checks the scripts.

Your contribution is licensed under the [MIT License](LICENSE), like the rest of the project.

## Releases

The maintainer makes a release in two steps:

1. A pull request raises the version in `Resources/Info.plist` (`CFBundleShortVersionString`, and `CFBundleVersion` by one) and in the badge of both READMEs. In [CHANGELOG.md](CHANGELOG.md) the changes under “Unreleased” move under the new number and its date. `make test` fails while the version differs between these files.
2. After the merge, the commit on `main` gets a tag such as `v0.1.0` and a GitHub release with that part of the changelog and a link to [Install](README.md#install) in the README.
