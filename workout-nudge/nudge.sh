#!/usr/bin/env bash
# Workout nudge: suggests a short movement break when a long task starts (lfg-style skills)
# or after a PR merge. Filters ~/.claude/workout/exercises.tsv by ~/.claude/workout/config.
# `nudge.sh stats` summarizes the done/skipped log; `nudge.sh pause [2h]` / `resume` silence it.
set -euo pipefail

DIR="$HOME/.claude/workout"
categories="mobility stretching bodyweight dumbbell"; dumbbell_max_lbs=30; cooldown_min=30; exclude=""; ask_done=1; active_hours="8-17"; active_days="mon tue wed thu fri"
# shellcheck source=/dev/null
[[ -f "$DIR/config" ]] && source "$DIR/config"
cooldown_min=${WORKOUT_COOLDOWN_MIN:-$cooldown_min}
STATE="$HOME/.local/state"
STAMP="$STATE/workout-nudge.last"
LOG="$STATE/workout-log.tsv"   # timestamp, trigger, status (done/skipped/missed/suggested), exercise
mkdir -p "$STATE"

PAUSED="$STATE/workout-nudge.paused"   # holds the epoch to resume at; 0 = until `resume`

case "${1:-}" in
  pause)
    if [[ -n "${2:-}" ]]; then
      [[ "$2" =~ ^([0-9]+)([mhd]?)$ ]] || { echo "usage: nudge.sh pause [N[m|h|d]]  (default minutes)" >&2; exit 1; }
      mult=$(case "${BASH_REMATCH[2]}" in h) echo 3600 ;; d) echo 86400 ;; *) echo 60 ;; esac)
      echo $(( $(date +%s) + BASH_REMATCH[1] * mult )) >"$PAUSED"; echo "Paused for $2."
    else
      echo 0 >"$PAUSED"; echo "Paused until: nudge.sh resume"
    fi
    exit 0 ;;
  resume) rm -f "$PAUSED"; echo "Resumed."; exit 0 ;;
esac

if [[ "${1:-}" == stats ]]; then
  [[ -f "$LOG" ]] || { echo "No workouts logged yet."; exit 0; }
  week=$(date -v-7d '+%F' 2>/dev/null || date -d '7 days ago' '+%F')
  awk -F'\t' -v week="$week" '
    { all[$3]++; if (substr($1, 1, 10) >= week) wk[$3]++ }
    END {
      split("done skipped missed suggested", s, " ")
      printf "%-10s %6s %6s\n", "", "7 days", "total"
      for (i = 1; i <= 4; i++) if (all[s[i]]) printf "%-10s %6d %6d\n", s[i], wk[s[i]], all[s[i]]
    }' "$LOG"
  echo; echo "Last 5:"; tail -n 5 "$LOG" | awk -F'\t' '{ printf "  %s  %-8s %s\n", $1, $3, $4 }'
  exit 0
fi

input=$(cat)
if [[ -f "$PAUSED" ]]; then
  until=$(cat "$PAUSED")
  if (( until == 0 || $(date +%s) < until )); then exit 0; fi
  rm -f "$PAUSED"
fi
if [[ -n "$active_days" ]]; then
  today=$(LC_ALL=C date +%a | tr '[:upper:]' '[:lower:]')
  [[ " $(tr '[:upper:]' '[:lower:]' <<<"$active_days") " == *" $today "* ]] || exit 0
fi
if [[ "$active_hours" =~ ^([0-9]{1,2})-([0-9]{1,2})$ ]]; then
  hour=$((10#$(date +%H)))
  (( hour >= 10#${BASH_REMATCH[1]} && hour < 10#${BASH_REMATCH[2]} )) || exit 0
fi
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

log() { printf '%s\t%s\t%s\t%s\n' "$(date '+%F %T')" "$event" "$1" "$pick" >>"$LOG"; }

if [[ "$ask_done" == 1 ]] && command -v osascript >/dev/null; then
  # Detached so the hook returns at once; the dialog waits up to 15 min, then logs "missed".
  (
    status=$(osascript \
      -e 'on run argv' \
      -e 'set r to display dialog (item 1 of argv) with title "Workout break" with icon note buttons {"Skip", "Done"} giving up after 900' \
      -e 'if gave up of r then return "missed"' \
      -e 'if button returned of r is "Done" then return "done"' \
      -e 'return "skipped"' \
      -e 'end run' "$why"$'\n\n'"$pick" 2>/dev/null || echo skipped)
    log "$status"
  ) </dev/null >/dev/null 2>&1 &
  disown
else
  log suggested
  osascript -e 'on run argv' -e 'display notification (item 2 of argv) with title "Workout break" subtitle (item 1 of argv) sound name "Glass"' \
    -e 'end run' "$why" "$pick" >/dev/null 2>&1 || true
fi

jq -n --arg m "🏋️ $why $pick" '{systemMessage: $m}'
