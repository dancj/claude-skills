#!/usr/bin/env bash
# Installs the workout nudge into ~/.claude/workout and registers its hooks in ~/.claude/settings.json.
# Safe to re-run: keeps an existing config and exercise list, and never adds the hooks twice.
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/.claude/workout"
SETTINGS="$HOME/.claude/settings.json"
HOOK='bash "$HOME/.claude/workout/nudge.sh"'

command -v jq >/dev/null || { echo "jq is required: brew install jq" >&2; exit 1; }

mkdir -p "$DEST"
install -m 755 "$SRC/nudge.sh" "$DEST/nudge.sh"
[[ -f "$DEST/config" ]] || cp "$SRC/config.example" "$DEST/config"
[[ -f "$DEST/exercises.tsv" ]] || cp "$SRC/exercises.tsv" "$DEST/exercises.tsv"

[[ -f "$SETTINGS" ]] || echo '{}' >"$SETTINGS"
cp "$SETTINGS" "$SETTINGS.bak-workout"
jq --arg hook "$HOOK" '
  def add(event; matcher):
    if any(.hooks[event][]?.hooks[]?; .command == $hook) then .
    else .hooks[event] += [{matcher: matcher, hooks: [{type: "command", command: $hook, timeout: 5}]}] end;
  add("PreToolUse"; "Skill") | add("PostToolUse"; "Bash")
' "$SETTINGS.bak-workout" >"$SETTINGS"

echo "Installed to $DEST. Edit $DEST/config, then start a new Claude Code session."
