#!/bin/bash
# Sets up Claude Code so that it can put this MacBook to sleep through Doppio. It runs as you, not through sudo, and
# changes two files:
#   ~/.claude/skills/doppio/SKILL.md  the skill, which tells Claude Code when to use Doppio's commands
#   ~/.claude/settings.json           three rules, so that it may run the commands without asking, and an exception
#                                     from its sandbox, because from inside they cannot reach the helper
# Every other setting stays, and a second run changes nothing.
# Usage: make claude-code
set -euo pipefail

# Only the tools of macOS itself; jq is one of them.
PATH=/usr/bin:/bin

PROGRAM=/Applications/Doppio.app/Contents/MacOS/Doppio
SKILL_SRC=$(dirname "$0")/../integrations/claude-code/doppio/SKILL.md
CLAUDE_DIR=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
SKILL=$CLAUDE_DIR/skills/doppio/SKILL.md
SETTINGS=$CLAUDE_DIR/settings.json

die() { echo "claude-code: $*; nothing was changed" >&2; exit 1; }
say() { echo "• $*"; }

[ "$(id -u)" != 0 ] || die "run it without sudo, or the files would belong to root"
[[ $CLAUDE_DIR == /* ]] || die "CLAUDE_CONFIG_DIR has to be a full path, not $CLAUDE_DIR"

# First work out the new settings, so that a file that cannot be read stops the script before anything changes.
# An empty file counts as no settings.
file=$SETTINGS
before='{}'
if [ -e "$SETTINGS" ] || [ -L "$SETTINGS" ]; then
  # A link stays a link: the file behind it changes.
  file=$(realpath "$SETTINGS") || die "$SETTINGS is a link to a missing file"
  before=$(jq -s 'if length > 1 then error("more than one value") else .[0] // {} end' "$file") \
    || die "cannot read $SETTINGS as JSON"
fi
# The entries go first in their lists: deleting their lines by hand then never leaves a comma at the end of a list.
after=$(jq --arg program "$PROGRAM" '
  def adding($entries): (. // []) | ($entries - .) + .;
  .permissions.allow |= adding(["sleep *", "cancel", "status"] | map("Bash(\($program) \(.))"))
  | .sandbox.excludedCommands |= adding(["\($program) *"])
' <<<"$before") || die "$SETTINGS does not look like settings of Claude Code"

# The new file is complete before it takes the place of the old one, and has the same permissions.
new=''
if [ "$after" != "$before" ]; then
  # A copy of a locked file would be locked too, and stay behind.
  [ ! -e "$file" ] || [ -w "$file" ] || die "cannot write $file"
  trap 'rm -f "$new"' EXIT
  { mkdir -p "$(dirname "$file")" && new=$(mktemp "$file.XXXXXX") \
      && { [ ! -e "$file" ] || cp -p "$file" "$new"; } && printf '%s\n' "$after" > "$new"; } \
    || die "cannot write $file"
fi

if cmp -s "$SKILL_SRC" "$SKILL"; then
  say "The skill is up to date: $SKILL"
else
  { mkdir -p "$(dirname "$SKILL")" && cp "$SKILL_SRC" "$SKILL"; } || die "cannot write $SKILL"
  say "Copied the skill to $SKILL"
fi

if [ -z "$new" ]; then
  say "The settings already have the entries for Doppio: $SETTINGS"
else
  mv -f "$new" "$file"
  say "Added to $SETTINGS:"
  # Through standard input: settings can hold secrets, and other programs can see the arguments of a process.
  jq -rs '
    def added(list): (.[1] | list) - (.[0] | list // []) | .[] | "    " + .;
    added(.permissions.allow), (added(.sandbox.excludedCommands) | . + "  (kept out of the sandbox)")
  ' <<<"$before$after"
fi

echo
if grep -q 'sleep HH:MM' "$PROGRAM" 2>/dev/null; then
  echo "Claude Code can now put this Mac to sleep. Tell it, for example: you can put the laptop to sleep now."
else
  # An older app refuses a time. One without the commands would start as a second Doppio, say nothing and do nothing.
  echo "Note: the Doppio in /Applications is missing or too old for this. Run make install as well."
fi
echo "If a session that was already open does not know the skill, type /reload-skills in it."
