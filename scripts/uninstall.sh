#!/bin/bash
# Removes Doppio: the app, the root helper, their launchd entries and files.
# Usage: make uninstall   (or: sudo ./scripts/uninstall.sh)
set -euo pipefail

if [ -z "${DOPPIO_CLEAN_ENV:-}" ]; then
  exec /usr/bin/env -i DOPPIO_CLEAN_ENV=1 PATH=/usr/bin:/bin:/usr/sbin:/sbin \
    SUDO_UID="${SUDO_UID:-}" SUDO_USER="${SUDO_USER:-}" /bin/bash "$0" "$@"
fi

LABEL_HELPER=com.doppio.helper
LABEL_APP=com.doppio.app
APP_DST=/Applications/Doppio.app
HELPER=/Library/PrivilegedHelperTools/$LABEL_HELPER
DAEMON_PLIST=/Library/LaunchDaemons/$LABEL_HELPER.plist
SUPPORT="/Library/Application Support/Doppio"

die() { echo "uninstall: $*" >&2; exit 1; }
say() { echo "• $*"; }
# No SleepDisabled line: nobody ever ran `pmset disablesleep`, so sleep is not disabled.
sleep_disabled() { /usr/bin/pmset -g | /usr/bin/awk '$1 == "SleepDisabled" { v = $2 } END { print (v == "" ? 0 : v) }'; }
bundle_id() { /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist" 2>/dev/null || true; }
wait_gone() {
  for _ in $(/usr/bin/seq 40); do
    /bin/launchctl print "$1" >/dev/null 2>&1 || return 0
    /bin/sleep 0.25
  done
}

[ "$(/usr/bin/id -u)" = 0 ] || die "run it with sudo: sudo $0"
[ -n "${SUDO_USER:-}" ] && [ -n "${SUDO_UID:-}" ] && [ "$SUDO_UID" != 0 ] \
  || die "run it with sudo from your own account, not as root"
OWNER=$SUDO_USER
OWNER_UID=$SUDO_UID
HOME_DIR=$(/usr/bin/dscl . -read "/Users/$OWNER" NFSHomeDirectory | /usr/bin/awk '{ print $2 }')
AGENT_PLIST=$HOME_DIR/Library/LaunchAgents/$LABEL_APP.plist

say "Stopping the app and the helper"
/bin/launchctl bootout "gui/$OWNER_UID/$LABEL_APP" 2>/dev/null || true
/usr/bin/pkill -x -u "$OWNER_UID" Doppio 2>/dev/null || true
/bin/launchctl bootout "system/$LABEL_HELPER" 2>/dev/null || true   # SIGTERM: the helper clears its own flag
wait_gone "system/$LABEL_HELPER"

# Still SleepDisabled=1: clear it if Doppio set it or its state cannot be read;
# a flag another program set stays.
if [ "$(sleep_disabled)" = 1 ]; then
  if [ -f "$SUPPORT/state.json" ] && [ ! -L "$SUPPORT/state.json" ] \
     && ! /usr/bin/grep -q '"owned":false' "$SUPPORT/state.json"; then
    say "Restoring sleep (Doppio turned it off)"
    /usr/bin/pmset -a disablesleep 0
  else
    echo "Warning: another app turned off sleep (SleepDisabled=1); leaving it as is." >&2
    echo "         To restore sleep: sudo pmset -a disablesleep 0" >&2
  fi
fi

say "Removing files"
/bin/rm -f "$DAEMON_PLIST" "$HELPER"
if [ -d "$SUPPORT" ] && [ ! -L "$SUPPORT" ]; then
  /bin/rm -f "$SUPPORT/state.json" "$SUPPORT/.state.json.tmp" "$SUPPORT/config.json" "$SUPPORT/.config.json.new"
  /bin/rmdir "$SUPPORT" 2>/dev/null || echo "Note: other files remain in $SUPPORT." >&2
fi
/usr/bin/sudo -u "$OWNER" /bin/rm -f "$AGENT_PLIST"
/usr/bin/sudo -u "$OWNER" /usr/bin/defaults delete "$LABEL_APP" 2>/dev/null || true
if [ -d "$APP_DST" ] && [ ! -L "$APP_DST" ]; then
  if [ "$(bundle_id "$APP_DST")" = "$LABEL_APP" ]; then
    /bin/rm -rf "$APP_DST"
  else
    echo "Leaving $APP_DST in place: it is a different app." >&2
  fi
fi

echo
echo "Doppio is uninstalled. SleepDisabled now: $(sleep_disabled)"
