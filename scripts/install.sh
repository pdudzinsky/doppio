#!/bin/bash
# Installs Doppio for the user who runs it through sudo:
#   /Applications/Doppio.app                          the menu-bar app
#   /Library/PrivilegedHelperTools/com.doppio.helper  the root helper (doppiod)
#   /Library/LaunchDaemons/com.doppio.helper.plist    starts the helper at boot
#   /Library/Application Support/Doppio/config.json   which user's app may talk to the helper
#   ~/Library/LaunchAgents/com.doppio.app.plist       starts the app at login
# Usage: make install   (or: sudo ./scripts/install.sh build/Doppio.app)
set -euo pipefail

# Root runs with a clean environment and absolute paths only.
if [ -z "${DOPPIO_CLEAN_ENV:-}" ]; then
  exec /usr/bin/env -i DOPPIO_CLEAN_ENV=1 PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    SUDO_UID="${SUDO_UID:-}" SUDO_USER="${SUDO_USER:-}" /bin/bash "$0" "$@"
fi

LABEL_HELPER=com.doppio.helper
LABEL_APP=com.doppio.app
APP_DST=/Applications/Doppio.app
HELPER_DIR=/Library/PrivilegedHelperTools
HELPER=$HELPER_DIR/$LABEL_HELPER
DAEMON_PLIST=/Library/LaunchDaemons/$LABEL_HELPER.plist
SUPPORT="/Library/Application Support/Doppio"

die() { echo "install: $*" >&2; exit 1; }
say() { echo "• $*"; }
not_link() { [ ! -L "$1" ] || die "$1 is a symbolic link; aborting"; }
# No SleepDisabled line: nobody ever ran `pmset disablesleep`, so sleep is not disabled.
sleep_disabled() { /usr/bin/pmset -g | /usr/bin/awk '$1 == "SleepDisabled" { v = $2 } END { print (v == "" ? 0 : v) }'; }
bundle_id() { /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true; }
wait_gone() {  # launchd job name
  for _ in $(/usr/bin/seq 40); do
    /bin/launchctl print "$1" >/dev/null 2>&1 || return 0
    /bin/sleep 0.25
  done
}

[ "$(/usr/bin/id -u)" = 0 ] || die "run it with sudo: sudo $0 build/Doppio.app"
[ -n "${SUDO_USER:-}" ] && [ -n "${SUDO_UID:-}" ] && [ "$SUDO_UID" != 0 ] \
  || die "run it with sudo from your own account, not as root"
OWNER=$SUDO_USER
OWNER_UID=$SUDO_UID

# A NOPASSWD rule covering everything or pmset makes every process of this user root:
# any of them can then keep the Mac awake without Doppio's guards.
if nopasswd=$(/usr/bin/sudo -l -U "$OWNER" 2>/dev/null | /usr/bin/grep -E 'NOPASSWD:.*(ALL|pmset)'); then
  echo "Warning: sudo lets $OWNER run commands without a password:" >&2
  echo "$nopasswd" | /usr/bin/sed 's/^/         /' >&2
  echo "         Any process running as $OWNER can then turn off sleep and bypass the Doppio guards." >&2
fi

major=$(/usr/bin/sw_vers -productVersion | /usr/bin/cut -d. -f1)
[ "$major" -ge 26 ] || die "Doppio requires macOS 26 or later"

SRC=${1:-build/Doppio.app}
[ -f "$SRC/Contents/Info.plist" ] && [ -x "$SRC/Contents/MacOS/Doppio" ] && [ -x "$SRC/Contents/Helpers/doppiod" ] \
  || die "no built app at $SRC (build it with: make app)"
[ "$(bundle_id "$SRC")" = "$LABEL_APP" ] || die "$SRC is not the Doppio app"

HOME_DIR=$(/usr/bin/dscl . -read "/Users/$OWNER" NFSHomeDirectory | /usr/bin/awk '{ print $2 }')
[ -d "$HOME_DIR" ] || die "cannot find the home folder of user $OWNER"
AGENTS_DIR=$HOME_DIR/Library/LaunchAgents
AGENT_PLIST=$AGENTS_DIR/$LABEL_APP.plist

if [ -e "$APP_DST" ] || [ -L "$APP_DST" ]; then
  not_link "$APP_DST"
  [ "$(bundle_id "$APP_DST")" = "$LABEL_APP" ] || die "$APP_DST is a different app; remove or rename it"
fi

# SleepDisabled set by another program: Doppio leaves it alone.
if [ "$(sleep_disabled)" = 1 ] && ! /usr/bin/grep -q '"owned":true' "$SUPPORT/state.json" 2>/dev/null; then
  echo "Warning: another app has already turned off sleep (SleepDisabled=1). Doppio will not change that." >&2
  echo "         To restore sleep: sudo pmset -a disablesleep 0" >&2
fi

say "Stopping the previous version, if it is running"
/bin/launchctl bootout "gui/$OWNER_UID/$LABEL_APP" 2>/dev/null || true
# Also copies opened by hand (Finder, make run-mock): the new login item must be the only Doppio.
/usr/bin/pkill -x -u "$OWNER_UID" Doppio 2>/dev/null || true
/bin/launchctl bootout "system/$LABEL_HELPER" 2>/dev/null || true   # SIGTERM: the helper clears its own flag
wait_gone "system/$LABEL_HELPER"

say "Copying the app to $APP_DST"
staging=$(/usr/bin/mktemp -d /Applications/.Doppio-install.XXXXXX)
trap '/bin/rm -rf "$staging"' EXIT
/usr/bin/ditto "$SRC" "$staging/Doppio.app"
/usr/sbin/chown -R root:wheel "$staging/Doppio.app"
/bin/chmod -R go-w,a+rX "$staging/Doppio.app"   # readable also when it was built with a strict umask
not_link "$APP_DST"
/bin/rm -rf "$APP_DST"
/bin/mv "$staging/Doppio.app" "$APP_DST"

say "Installing the helper in $HELPER"
[ -d "$HELPER_DIR" ] || /usr/bin/install -d -o root -g wheel -m 755 "$HELPER_DIR"
not_link "$HELPER_DIR"
not_link "$HELPER"
/bin/rm -f "$HELPER.new"
/usr/bin/install -o root -g wheel -m 755 "$APP_DST/Contents/Helpers/doppiod" "$HELPER.new"
/bin/mv -f "$HELPER.new" "$HELPER"

say "Saving the configuration in $SUPPORT"
not_link "$SUPPORT"
[ -d "$SUPPORT" ] || /usr/bin/install -d -o root -g wheel -m 755 "$SUPPORT"
/usr/sbin/chown root:wheel "$SUPPORT"
/bin/chmod 755 "$SUPPORT"
# A state file root did not write is not trusted.
if [ -e "$SUPPORT/state.json" ] || [ -L "$SUPPORT/state.json" ]; then
  if [ -L "$SUPPORT/state.json" ] || [ "$(/usr/bin/stat -f %u "$SUPPORT/state.json")" != 0 ]; then
    /bin/rm -f "$SUPPORT/state.json"
  fi
fi
/bin/rm -f "$SUPPORT/.config.json.new"
printf '{"ownerUID":%d}\n' "$OWNER_UID" > "$SUPPORT/.config.json.new"
/usr/sbin/chown root:wheel "$SUPPORT/.config.json.new"
/bin/chmod 644 "$SUPPORT/.config.json.new"
/bin/mv -f "$SUPPORT/.config.json.new" "$SUPPORT/config.json"

say "Registering the helper with launchd"
not_link "$DAEMON_PLIST"
/bin/rm -f "$DAEMON_PLIST.new"
/bin/cat > "$DAEMON_PLIST.new" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL_HELPER</string>
  <key>ProgramArguments</key>
  <array>
    <string>$HELPER</string>
  </array>
  <key>MachServices</key>
  <dict>
    <key>$LABEL_HELPER</key>
    <true/>
  </dict>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>AssociatedBundleIdentifiers</key>
  <array>
    <string>$LABEL_APP</string>
  </array>
</dict>
</plist>
PLIST
/usr/sbin/chown root:wheel "$DAEMON_PLIST.new"
/bin/chmod 644 "$DAEMON_PLIST.new"
/usr/bin/plutil -lint -s "$DAEMON_PLIST.new"
/bin/mv -f "$DAEMON_PLIST.new" "$DAEMON_PLIST"
# Installing means wanting the helper: undo a `launchctl disable` (RECOVERY.md, “Disable the helper for good”).
/bin/launchctl enable "system/$LABEL_HELPER"
/bin/launchctl bootstrap system "$DAEMON_PLIST"

say "Setting the app to open at login"
/usr/bin/sudo -u "$OWNER" /bin/mkdir -p "$AGENTS_DIR"
/usr/bin/sudo -u "$OWNER" /usr/bin/tee "$AGENT_PLIST" >/dev/null <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>$LABEL_APP</string>
  <key>ProgramArguments</key>
  <array>
    <string>$APP_DST/Contents/MacOS/Doppio</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <dict>
    <key>SuccessfulExit</key>
    <false/>
  </dict>
  <key>LimitLoadToSessionType</key>
  <string>Aqua</string>
  <key>ProcessType</key>
  <string>Interactive</string>
</dict>
</plist>
PLIST
/bin/launchctl enable "gui/$OWNER_UID/$LABEL_APP" 2>/dev/null || true
/bin/launchctl bootstrap "gui/$OWNER_UID" "$AGENT_PLIST" 2>/dev/null \
  || echo "Note: the app will open at your next login (or open $APP_DST now)." >&2

echo
echo "Doppio is installed. Look for the cup in the menu bar; if it is hidden there, open Doppio from Spotlight."
echo "SleepDisabled now: $(sleep_disabled)"
echo "In an emergency (RECOVERY.md): sudo pmset -a disablesleep 0"
