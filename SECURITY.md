# Security policy

Doppio runs a root LaunchDaemon (`doppiod`) that changes the Mac's sleep settings. Reports are welcome.

## Supported versions

Only the newest version on the `main` branch gets security fixes.

## Reporting a vulnerability

Report vulnerabilities privately through GitHub: open the security tab of this repository and click **Report a vulnerability**. Please do not describe a vulnerability in a public issue. If you do not see that button, open an issue that says only that you have a security report, without details, and the maintainer will arrange a private way to send it.

## Scope

- privilege escalation through `doppiod`, `scripts/install.sh` or `scripts/uninstall.sh`;
- any way for a process other than the owner's Doppio app to keep the Mac awake, or to stop the helper from returning the Mac to normal sleep.

Known limit of version 0.1: the helper accepts XPC connections from any process of the user who installed it (the UID in `/Library/Application Support/Doppio/config.json`), not only from the signed app. The worst such a process can do is keep the Mac awake; the battery and temperature guards still end the mode. A code-signing requirement comes with signed releases.
