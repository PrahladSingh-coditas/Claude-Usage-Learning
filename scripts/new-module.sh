#!/usr/bin/env bash
# Usage: scripts/new-module.sh <ID> <path> [layer=Backend] [phase=TBD]
# Creates <path>/SPEC.md from docs/templates/SPEC_TEMPLATE.md and appends a row to docs/04-modules/MODULES.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ID="${1:-}"; MPATH="${2:-}"; LAYER="${3:-Backend}"; PHASE="${4:-TBD}"

if [[ -z "$ID" || -z "$MPATH" ]]; then
  echo "Usage: $0 <ID> <path> [layer] [phase]" >&2; exit 2
fi
if [[ ! "$ID" =~ ^[A-Z][A-Z0-9]*$ ]]; then
  echo "ERROR: module ID must be uppercase letters/digits starting with a letter (got '$ID')" >&2; exit 2
fi
if [[ "$MPATH" = /* || "$MPATH" == *..* ]]; then
  echo "ERROR: path must be relative to the repo root and contain no '..'" >&2; exit 2
fi
MPATH="${MPATH%/}"

TEMPLATE="$ROOT/docs/templates/SPEC_TEMPLATE.md"
REGISTRY="$ROOT/docs/04-modules/MODULES.md"
SPEC="$ROOT/$MPATH/SPEC.md"

[[ -f "$TEMPLATE" && -f "$REGISTRY" ]] || { echo "ERROR: template or registry missing" >&2; exit 1; }
if grep -qE "^\| ${ID} \|" "$REGISTRY"; then echo "ERROR: module $ID already in MODULES.md" >&2; exit 1; fi
if [[ -e "$SPEC" ]]; then echo "ERROR: $MPATH/SPEC.md already exists" >&2; exit 1; fi

mkdir -p "$ROOT/$MPATH"
# Extract the fenced ```markdown block, then substitute placeholders.
awk '/^```markdown$/{f=1;next} /^```$/{if(f){exit}} f' "$TEMPLATE" \
  | sed -e "s|{{ID}}|$ID|g" -e "s|{{PATH}}|$MPATH/|g" -e "s|{{LAYER}}|$LAYER|g" -e "s|{{PHASE}}|$PHASE|g" \
  > "$SPEC"

# Registry row. Path is repo-relative; Spec link is relative to docs/04-modules/.
printf '| %s | %s | %s/ | %s | %s | - | [SPEC](../../%s/SPEC.md) | TBD |\n' \
  "$ID" "$ID" "$MPATH" "$LAYER" "$PHASE" "$MPATH" >> "$REGISTRY"

echo "Created $MPATH/SPEC.md and registered $ID. Next: /spec $ID"
