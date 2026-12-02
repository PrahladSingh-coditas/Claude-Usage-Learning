# Release Checklist

> **TL;DR** Go/no-go gate. `/deploy-check` evaluates this list against the repo and reports blockers. Copy the checklist per release and tick it.

## Pre-deploy
- [ ] All Must-have BRs: tests passing (TRACEABILITY.md has no gaps)
- [ ] No open Sev-1/Sev-2 defects; UAT signed off
- [ ] All TASKS.md rows for the release are `done`
- [ ] `bash scripts/lint-docs.sh` passes
- [ ] CI green on the release commit; build is reproducible
- [ ] Migrations tested on a copy of stage data; rollback script exists
- [ ] Secrets and config present in target environment (ENVIRONMENTS.md)
- [ ] Backups taken; restore tested at least once
- [ ] Monitoring and alerts live for the new version (RUNBOOK.md)
- [ ] Security checks done (dependency scan, secrets scan, authz tests)
- [ ] Client approval to deploy recorded in DECISIONS.md

## Deploy
- [ ] Deploy to stage, run smoke tests
- [ ] Deploy to prod in the agreed window
- [ ] Run smoke tests on prod

## Post-deploy
- [ ] Watch error rate and key metrics for the agreed period
- [ ] Notify stakeholders
- [ ] Tag release, update STATE.md

## Rollback
Trigger conditions, exact steps, data considerations. <!-- fill -->
