# Workout nudge

A Claude Code hook that suggests a short movement break while you code. It fires at two moments:

- **A long task starts** — Claude invokes the `lfg`, `multi-worker-pm` or `ce-work` skill. Move while it runs.
- **A PR merges** — Claude runs `gh pr merge`. Celebrate with reps.

Each nudge picks one exercise at random from your list, filtered by your config. It pops a macOS dialog with **Done** and **Skip** buttons and posts a message in the Claude Code session. Your answer is logged; no answer within 15 minutes logs as `missed`. A cooldown (30 minutes by default) keeps it from nagging, shared across every Claude Code session you have open.

No model calls, no network, no tokens: it's a shell script.

## Install

Needs `jq` and `bash`. Notifications use `osascript`, so they're macOS-only; elsewhere you still get the in-session message.

```bash
./install.sh
```

This copies the files to `~/.claude/workout/` and adds two hooks to `~/.claude/settings.json` (backed up to `settings.json.bak-workout` first). Re-running it updates `nudge.sh` but keeps your config and exercise list. Start a new Claude Code session to pick up the hooks.

Tip: add an alias to `~/.zshrc` (or `~/.bashrc`) so `workout stats`, `workout pause 2h` and `workout resume` work from any shell:

```bash
alias workout='~/.claude/workout/nudge.sh'
```

## Configure

`~/.claude/workout/config`:

```bash
categories="mobility stretching bodyweight dumbbell"  # any of: mobility stretching bodyweight dumbbell jumprope
dumbbell_max_lbs=30                                    # dumbbell moves needing more weight are skipped
cooldown_min=30                                        # minimum minutes between nudges
exclude=""                                             # never suggest these, e.g. "burpee|wall sit"
ask_done=1                                             # 1 = Done / Skip dialog; 0 = notification only, logged as "suggested"
active_hours="8-17"                                    # only nudge 8:00–16:59 local; "" = any time
active_days="mon tue wed thu fri"                      # only nudge on these days; "" = every day
```

`~/.claude/workout/exercises.tsv` is the exercise list, one per line, tab-separated:

```
category	lbs	exercise — prescription
dumbbell	30	Goblet squats — 3x12
mobility	0	Cat-cow — 10 slow reps
```

`lbs` is the dumbbell weight the exercise needs (`0` for none). Add your own lines with any category name, then list that category in `config`.

## Pause

```bash
~/.claude/workout/nudge.sh pause       # until you resume
~/.claude/workout/nudge.sh pause 2h    # N minutes by default, or Nm / Nh / Nd
~/.claude/workout/nudge.sh resume
```

Pausing applies to every Claude Code session at once.

## Change the triggers

Edit the `case` block in `nudge.sh`: the skill-name regex for `PreToolUse`, the command match for `PostToolUse`.

## Track your workouts

Every nudge is logged to `~/.local/state/workout-log.tsv` (timestamp, trigger, status, exercise). Summarize it:

```bash
~/.claude/workout/nudge.sh stats
```

```
           7 days  total
done            4     19
skipped         1      6
missed          0      2
```

## Uninstall

Remove the two hook entries pointing at `~/.claude/workout/nudge.sh` from `~/.claude/settings.json`, then `rm -rf ~/.claude/workout`.
