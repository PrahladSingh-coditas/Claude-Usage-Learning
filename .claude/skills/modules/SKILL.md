---
name: modules
description: Split the system into modules, scaffold one SPEC.md per module, draft contracts and the task skeleton. Use only when the user types /modules.
disable-model-invocation: true
---

# /modules: module and task planning

READ: `docs/02-requirements/BRD.md` (BR list), `docs/03-architecture/TECH-PLAN.md` (sections 2, 3, 4, 8), `docs/04-modules/MODULES.md`.
WRITE: `docs/04-modules/MODULES.md`, one `SPEC.md` per module (via script), `docs/03-architecture/MODULE-INTERFACES.md`, `docs/03-architecture/API-CONTRACT.md`, `TASKS.md`, `docs/05-testing/TRACEABILITY.md` (module column), `docs/01-discovery/TIMELINE.md` (effort summary).
DO NOT READ: code, deploy docs.

## Steps
1. Propose modules: cohesive, owns its data, 3-12 modules is typical. Each BR must land in exactly one owner module. Keep a shared `CORE` module only for real cross-cutting code.
2. Show the module list (ID, name, path, layer, phase, deps, one-liner) and confirm with AskUserQuestion before scaffolding. Avoid circular dependencies.
3. For each module run `bash scripts/new-module.sh <ID> <path> <Layer> <Phase>`. Then edit its row in MODULES.md: Name, Deps, One-liner.
4. MODULE-INTERFACES: table ownership and the public functions each module exposes to others, by name and signature. API-CONTRACT: conventions, error envelope and an endpoint table per module.
5. TASKS.md: a skeleton of 3-8 rows per module, IDs `<LAYER>-<MOD>-<NN>`, size S/M/L, deps, status `todo`. Add the same IDs to each SPEC §5 with a one-line task. Detail comes from `/spec`.
6. TRACEABILITY: fill the Module(s) column for every BR/NFR. Update TIMELINE effort summary (S=0.5d, M=2d, L=4d).
7. Fill each SPEC TL;DR and sections 1-3 only. Do not fill the rest here.

## Finish
STATE.md: `Phase: 3-modules`, Next = `/spec <MOD>` per module in dependency order. Run `bash scripts/lint-docs.sh` and `bash scripts/status.sh`. Reply with the module table and total task count.
