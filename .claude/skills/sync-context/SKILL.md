---
name: sync-context
description: Refresh CLAUDE.md and STATE.md from the actual repo so future sessions start with accurate, minimal context. Use only when the user types /sync-context.
disable-model-invocation: true
---

# /sync-context: keep the context files truthful

READ: `CLAUDE.md`, `STATE.md`, output of `bash scripts/status.sh`, `docs/04-modules/MODULES.md`, `DECISIONS.md` (tail), `OPEN-QUESTIONS.md` (open rows), `git log --oneline -15`, `git status --short`, project manifests (`package.json`, `pyproject.toml`, `Makefile`, `docker-compose*.yml`) for real commands.
WRITE: `CLAUDE.md` (Stack / Layout / Commands / one-liner only), `STATE.md`, `docs/04-modules/MODULES.md` (Status of modules if tracked in the One-liner).
DO NOT READ: source files, lockfiles, node_modules.

## Steps
1. Verify each command in CLAUDE.md exists in the manifests; correct or remove ones that do not. Add commands that exist and are used (run, test, lint, build, migrate, deploy).
2. Verify the Layout block against `find src tests deploy -maxdepth 2 -type d`. Update it.
3. Keep CLAUDE.md under 80 lines and 600 words. Move anything long into docs/ and link it. Never copy content from docs into CLAUDE.md.
4. Add up to 5 "Gotchas" lines to CLAUDE.md only for facts that burned time and are not in the specs (for example a flaky dependency, a non-obvious env var). Remove ones that no longer apply.
5. STATE.md: set Phase from the data (all specs exist → 4-testplan or later, tasks `doing`/`done` exist → 5-implementation), Last done (from git log and TASKS), Next (top 3 from status.sh), Blockers (from OPEN-QUESTIONS and `blocked` tasks). Keep under 30 lines.
6. Run `bash scripts/lint-docs.sh`; fix drift it reports (unregistered SPECs, orphan tasks).

## Finish
Reply with what changed in 3 lines or fewer.
