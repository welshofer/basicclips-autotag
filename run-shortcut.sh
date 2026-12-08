#!/bin/zsh
# Runs the "Auto-Tag Clips" shortcut. Called hourly by launchd and by "Run Now" in the menu bar app.
# Records the outcome in ~/Library/Application Support/basicclips-autotag/last-run.json
HERE="${0:A:h}"
SHORTCUT="Auto-Tag Clips"
LOG="$HOME/Library/Logs/basicclips-autotag.log"
STATE="$HOME/Library/Application Support/basicclips-autotag/last-run.json"
LOCK="${TMPDIR:-/tmp}/basicclips-autotag.lock"
TRIGGER="${1:-schedule}"

ts() { date '+%Y-%m-%d %H:%M:%S'; }
state() {  # running(true/false) result started finished before after
  mkdir -p "${STATE:h}"
  printf '{"running": %s, "result": "%s", "trigger": "%s", "started": "%s", "finished": "%s", "unsorted_before": %s, "unsorted_after": %s}\n' \
    "$1" "$2" "$TRIGGER" "$3" "$4" "${5:-null}" "${6:-null}" > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
}

# Paused while the Shortcut is mid-edit: a half-edited Shortcut can apply wrong tags/folders.
# Delete the file named PAUSED in this folder to resume.
if [[ -e "$HERE/PAUSED" ]]; then
  echo "$(ts) run: PAUSED file present, skipping ($TRIGGER)" >> "$LOG"
  state false "paused (delete PAUSED in the project folder to resume)" "$(ts)" "$(ts)"
  exit 0
fi

mkdir "$LOCK" 2>/dev/null || { echo "$(ts) run: previous run still active, skipping" >> "$LOG"; exit 0; }
trap 'rmdir "$LOCK"' EXIT

START="$(ts)"
if ! /usr/bin/shortcuts list | /usr/bin/grep -qx "$SHORTCUT"; then
  echo "$START run: shortcut \"$SHORTCUT\" not found, skipping" >> "$LOG"
  state false "shortcut not built yet" "$START" "$(ts)"
  exit 0
fi

BEFORE="$("$HERE/autotag" count 2>/dev/null)"; [[ "$BEFORE" == <-> ]] || BEFORE=null
state true "running" "$START" "" "$BEFORE"
echo "$START run: starting ($TRIGGER, $BEFORE unsorted)" >> "$LOG"

# Write the plan first: the Shortcut reads it and never passes clip content to the shell,
# which is what triggered Shortcuts' per-clip "use clip in a shell script?" prompt.
# The Shortcut files at most 25 clips per pass, so keep passing until the unsorted count
# stops dropping (what is left then has no link or no classification) or 40 passes are done.
PREV="$BEFORE"; PASS=0
while :; do
  PASS=$(( PASS + 1 ))
  "$HERE/autotag" plan > /dev/null 2>> "$LOG"
  /usr/bin/shortcuts run "$SHORTCUT" >> "$LOG" 2>&1
  RC=$?
  AFTER="$("$HERE/autotag" count 2>/dev/null)"; [[ "$AFTER" == <-> ]] || AFTER=null
  echo "$(ts) run: pass $PASS done ($AFTER unsorted)" >> "$LOG"
  (( RC == 0 )) || break
  [[ "$PREV" != null && "$AFTER" != null ]] || break
  (( AFTER > 0 && AFTER < PREV && PASS < 40 )) || break
  PREV="$AFTER"
done
if (( RC == 0 )); then
  if [[ "$BEFORE" != null && "$AFTER" != null ]]; then RESULT="filed $(( BEFORE - AFTER )) clips"; else RESULT="ok"; fi
else
  RESULT="failed (exit $RC), see log"
fi
state false "$RESULT" "$START" "$(ts)" "$BEFORE" "$AFTER"
echo "$(ts) run: finished: $RESULT" >> "$LOG"
