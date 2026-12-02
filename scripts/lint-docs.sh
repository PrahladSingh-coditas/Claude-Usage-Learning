#!/usr/bin/env bash
# Consistency checks for the doc system. Zero LLM tokens. Exit 1 on errors, 0 otherwise (warnings do not fail).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
errors=0; warns=0
err()  { echo "ERROR: $*"; errors=$((errors+1)); }
warn() { echo "WARN:  $*"; warns=$((warns+1)); }

trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; echo "${s%"${s##*[![:space:]]}"}"; }

# 1. TL;DR present in the first 15 lines of every managed doc.
while IFS= read -r f; do
  head -n 15 "$f" | grep -q 'TL;DR' || err "$f: missing TL;DR block in first 15 lines"
done < <(ls STATE.md TASKS.md DECISIONS.md OPEN-QUESTIONS.md 2>/dev/null; find docs -name '*.md' ! -path 'docs/templates/SPEC_TEMPLATE.md' | sort)

# 2. Module registry rows -> SPEC.md exists and has a TL;DR; collect module IDs.
MODS=""
while IFS='|' read -r _ id name path rest; do
  id="$(trim "$id")"; path="$(trim "$path")"
  [[ "$id" == "ID" ]] && continue
  [[ "$id" =~ ^[A-Z][A-Z0-9]*$ ]] || continue
  MODS="$MODS $id "
  spec="${path%/}/SPEC.md"
  if [[ ! -f "$spec" ]]; then err "MODULES.md: $id has no $spec"
  else head -n 15 "$spec" | grep -q 'TL;DR' || err "$spec: missing TL;DR"; fi
done < <(grep -E '^\| [A-Z][A-Z0-9]* \|' docs/04-modules/MODULES.md)

# 3. Every SPEC.md outside docs/ should be registered.
while IFS= read -r s; do
  d="$(dirname "$s")"
  grep -qE "\| ${d#./}/? \|" docs/04-modules/MODULES.md || warn "$s is not registered in MODULES.md"
done < <(find . -name SPEC.md -not -path './docs/*' -not -path './node_modules/*' -not -path './.git/*' 2>/dev/null)

# 4. TASKS rows: valid ID format, known module, valid status, task ID prefix matches module.
while IFS='|' read -r _ tid mod title size deps status _; do
  tid="$(trim "$tid")"; mod="$(trim "$mod")"; status="$(trim "$status")"; size="$(trim "$size")"
  [[ "$tid" =~ ^[A-Z]+-[A-Z][A-Z0-9]*-[0-9]+$ ]] || continue
  [[ "$MODS" == *" $mod "* ]] || err "TASKS.md: $tid references unknown module '$mod'"
  [[ "$tid" == *"-$mod-"* ]] || err "TASKS.md: $tid does not match module '$mod'"
  [[ "$status" =~ ^(todo|doing|review|done|blocked)$ ]] || err "TASKS.md: $tid has invalid status '$status'"
  [[ "$size" =~ ^(S|M|L)$ ]] || err "TASKS.md: $tid has invalid size '$size' (S/M/L)"
done < <(grep -E '^\| [A-Z]+-[A-Z]' TASKS.md)

# 5. Duplicate task IDs.
dups="$(grep -oE '^\| [A-Z]+-[A-Z][A-Z0-9]*-[0-9]+' TASKS.md | sort | uniq -d)"
[[ -z "$dups" ]] || err "TASKS.md: duplicate task IDs: $(echo "$dups" | tr -d '| ' | tr '\n' ' ')"

# 6. Every BR/NFR defined in the BRD appears in TRACEABILITY.md.
if [[ -f docs/02-requirements/BRD.md ]]; then
  for br in $(grep -oE '^\| (BR|NFR)-[0-9]+' docs/02-requirements/BRD.md | tr -d '| ' | sort -u); do
    grep -qE "\| ${br} \|" docs/05-testing/TRACEABILITY.md || err "TRACEABILITY.md: $br from BRD is missing"
  done
fi

# 7. Doc length guard (token budget).
for f in CLAUDE.md; do
  w=$(wc -w < "$f"); (( w <= 700 )) || warn "$f is $w words (target <= 600); keep the router thin"
done
while IFS= read -r f; do
  l=$(wc -l < "$f"); (( l <= 400 )) || warn "$f is $l lines (target <= 400); split it"
done < <(find docs -name '*.md'; find . -name SPEC.md -not -path './docs/*' -not -path './.git/*' -not -path './node_modules/*')

echo "lint-docs: $errors error(s), $warns warning(s)"
(( errors == 0 ))
