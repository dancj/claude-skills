#!/usr/bin/env bash
# Workout nudge: suggests a short movement break when a long task starts (lfg-style skills)
# or after a PR merge. Filters ~/.claude/workout/exercises.tsv by ~/.claude/workout/config.
set -euo pipefail

DIR="$HOME/.claude/workout"
categories="mobility stretching bodyweight dumbbell"; dumbbell_max_lbs=30; cooldown_min=30; exclude=""
# shellcheck source=/dev/null
[[ -f "$DIR/config" ]] && source "$DIR/config"
cooldown_min=${WORKOUT_COOLDOWN_MIN:-$cooldown_min}
STAMP="$HOME/.local/state/workout-nudge.last"
LOG="$HOME/.local/state/workout-nudge.log"
mkdir -p "$(dirname "$STAMP")"

input=$(cat)
event=$(jq -r '.hook_event_name // ""' <<<"$input")
skill=$(jq -r '.tool_input.skill // ""' <<<"$input")
cmd=$(jq -r '.tool_input.command // ""' <<<"$input")

case "$event" in
  PreToolUse)
    [[ "$skill" =~ (^|:)(lfg|multi-worker-pm|ce-work)$ ]] || exit 0
    why="Long task kicked off — move while it runs." ;;
  PostToolUse)
    [[ "$cmd" == *"gh pr merge"* ]] || exit 0
    why="Merged. Celebrate with reps." ;;
  *) exit 0 ;;
esac

now=$(date +%s)
last=$(cat "$STAMP" 2>/dev/null || echo 0)
(( now - last >= cooldown_min * 60 )) || exit 0

pick=$(awk -F'\t' -v cats=" $categories " -v max="$dumbbell_max_lbs" -v ex="$exclude" -v seed="$RANDOM" '
  BEGIN { srand(seed); ex = tolower(ex) }
  /^#/ || NF < 3 { next }
  index(cats, " " $1 " ") == 0 || $2 + 0 > max + 0 { next }
  ex != "" && tolower($3) ~ ex { next }
  { line = $3; if ($2 > 0) sub(/ — /, " @ " $2 "lb — ", line); pool[n++] = line }
  END { if (n) print pool[int(rand() * n)] }' "$DIR/exercises.tsv")
[[ -n "$pick" ]] || exit 0
echo "$now" >"$STAMP"

echo "$(date '+%F %T') $event $pick" >>"$LOG"
osascript -e "display notification \"$pick\" with title \"Workout break\" subtitle \"$why\" sound name \"Glass\"" >/dev/null 2>&1 || true
jq -n --arg m "🏋️ $why $pick" '{systemMessage: $m}'
