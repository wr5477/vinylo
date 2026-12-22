#!/bin/bash
# Hourly: start a fresh Claude session that continues HANDOFF.md, unless one is still running.
cd /d/dev/dict_sources/review || exit 1
mkdir -p logs
bash tools/backup.sh
LOCK=logs/run.lock
if [ -f "$LOCK" ] && [ $(( $(date +%s) - $(stat -c %Y "$LOCK") )) -lt 10800 ]; then
  echo "$(date) still running, skip" >> logs/scheduler.log; exit 0
fi
# Claude only after Gemini has finished every English batch (levels, English review, summary all then).
EN_DONE=$(/c/Users/jerom/AppData/Local/Programs/Python/Python312/python.exe -I -X utf8 tools/status.py | grep -c "^en_words: 616 done")
if [ "$EN_DONE" = 0 ] || [ -f report/EN_DONE ]; then
  echo "$(date) nothing for Claude now, skip" >> logs/scheduler.log; exit 0
fi
touch "$LOCK"
echo "$(date) start" >> logs/scheduler.log
/c/Users/jerom/.local/bin/claude -p "Read D:\dev\dict_sources\review\HANDOFF.md and continue the overnight dictionary review from where the files show it is. Run tools/status.py first. Follow the hard rules. Append what you did to NOTES.md before you stop." \
  --model opus \
  --allowedTools "Bash" "Read" "Write" "Edit" "Glob" "Grep" "Agent" "Task" "TodoWrite" \
  --add-dir "D:/dev/dict_sources" --add-dir "D:/dev/swe_2026-2" \
  > "logs/run_$(date +%Y%m%d_%H%M).log" 2>&1
echo "$(date) end $?" >> logs/scheduler.log
rm -f "$LOCK"
