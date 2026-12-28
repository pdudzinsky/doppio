# Doppio: recovery guide · [Polski](RECOVERY.pl.md)

## Your Mac won’t sleep or Doppio isn’t responding?
<!-- symbol: lifepreserver -->

To restore sleep right away, copy this command and run it in Terminal:

```
sudo pmset -a disablesleep 0
```

1. Open Terminal (Applications › Utilities).
2. Open a new window (⌘N), paste the command (⌘V) and press Return.
3. If Terminal asks for a password (Password:), type your Mac password and press Return. Terminal shows nothing while you type it.

Doppio does not undo this: it notices the change, and Stay Awake ends.

To check that it worked, run this command. It shows 0 when your Mac can sleep again, or 1 when sleep is still turned off:

```
pmset -g | grep SleepDisabled
```

## The menu shows a helper error
<!-- symbol: exclamationmark.triangle -->

When the Doppio menu shows “Doppio helper isn’t running”, “Doppio helper isn’t responding”, “Doppio helper version doesn’t match”, “Unreadable response from the helper” or “Stay Awake isn’t available”, reinstall Doppio. Run this command in the folder with Doppio’s source code (doppio in your home folder, if you followed the README); it asks for your password:

```
make install
```

Installing starts the helper again, in the version that matches the app. If you no longer have the folder, download the source code again: [github.com/pdudzinsky/doppio](https://github.com/pdudzinsky/doppio).

## The helper can’t save its state
<!-- symbol: internaldrive -->

When the menu shows “Doppio helper can’t save its state”:

1. Check that the disk has free space.
2. If the message is still there a minute later, reinstall Doppio. Run this command in the folder with Doppio’s source code:

   ```
   make install
   ```

   Installing creates the helper’s state folder (`/Library/Application Support/Doppio`) if it is missing, and restores its owner and permissions.

## Stop, disable or remove Doppio
<!-- symbol: power -->

### Stop Doppio

The helper (it restores sleep itself when it stops):

```
sudo launchctl bootout system/com.doppio.helper
```

If the helper was not responding, it might not restore sleep. Then also run the recovery command at the top of this guide.

The app: choose Quit Doppio in the Doppio menu or, if the menu does not open, run:

```
launchctl bootout gui/$(id -u)/com.doppio.app
```

If the cup is still in the menu bar after that, quit Doppio in Activity Monitor.

### Disable the helper for good

Disable it without removing it:

```
sudo launchctl disable system/com.doppio.helper
```

Then stop the helper as above. Disabling alone does not stop a running helper.

To enable it again, reinstall Doppio (installing also undoes the disabling). Run this command in the folder with Doppio’s source code:

```
make install
```

Or run these two commands, in this order:

```
sudo launchctl enable system/com.doppio.helper
```

```
sudo launchctl bootstrap system /Library/LaunchDaemons/com.doppio.helper.plist
```

### Remove everything

If you have deleted the folder with Doppio’s source code, download it again first: [github.com/pdudzinsky/doppio](https://github.com/pdudzinsky/doppio). In that folder, run one of these commands:

```
make uninstall
```

```
sudo ./scripts/uninstall.sh
```

If you set up Claude Code, its skill and settings for Doppio stay. The README says how to delete them: [Uninstall](https://github.com/pdudzinsky/doppio#uninstall).

## Check the state and read the logs
<!-- symbol: doc.text.magnifyingglass -->

The state of sleep: 1 means sleep is turned off; 0, or no line at all, means your Mac can sleep.

```
pmset -g | grep SleepDisabled
```

Doppio’s logs from the past 24 hours:

```
log show --last 1d --predicate 'subsystem == "com.doppio"'
```
