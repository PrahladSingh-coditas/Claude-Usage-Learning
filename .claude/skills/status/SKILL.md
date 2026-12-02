---
name: status
description: Show project phase, task progress and the next tasks using scripts only. Use only when the user types /status.
disable-model-invocation: true
---

# /status

1. Run `bash scripts/status.sh` and `bash scripts/lint-docs.sh`.
2. Reply with: phase, progress line, per-module table (as printed), the next 3 tasks, and any lint errors. Add one line on open blockers: `grep -c "open" OPEN-QUESTIONS.md` rows with Status `open`.
3. Do not read any other file. Do not modify anything.
