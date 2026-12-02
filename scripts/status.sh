#!/usr/bin/env bash
# Prints phase, task counts per module/status, and the next 3 actionable tasks. Zero LLM tokens.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

phase="$(grep -m1 '^Phase:' STATE.md 2>/dev/null | sed 's/^Phase:[[:space:]]*//')"
echo "Phase: ${phase:-unknown}"
echo "Modules: $(grep -E '^\| [A-Z][A-Z0-9]* \|' docs/04-modules/MODULES.md | grep -vc '^| ID |')"

awk -F'|' '
function t(s){gsub(/^[ \t]+|[ \t]+$/,"",s);return s}
/^\| [A-Z]+-[A-Z][A-Z0-9]*-[0-9]+ \|/ {
  id=t($2); m=t($3); s=t($7); n[m SUBSEP s]++; tot[m]++; mods[m]=1; st[s]++; all++
  status[id]=s; deps[id]=t($6); order[++k]=id; title[id]=t($4); sz[id]=t($5)
}
END {
  if (!all) { print "Tasks: none yet"; exit }
  printf "Tasks: %d  (todo %d, doing %d, review %d, done %d, blocked %d)  progress %d%%\n", all, st["todo"], st["doing"], st["review"], st["done"], st["blocked"], (st["done"]*100)/all
  print "Per module:"
  for (m in mods) printf "  %-10s total %-3d done %-3d doing %-3d todo %-3d blocked %d\n", m, tot[m], n[m SUBSEP "done"], n[m SUBSEP "doing"], n[m SUBSEP "todo"], n[m SUBSEP "blocked"]
  print "Next up:"
  shown=0
  for (i=1;i<=k && shown<3;i++) {
    id=order[i]; if (status[id]!="todo" && status[id]!="doing") continue
    ok=1; nd=split(deps[id], d, /[ ,]+/)
    for (j=1;j<=nd;j++) if (d[j]!="" && d[j]!="-" && status[d[j]]!="done") ok=0
    if (ok) { printf "  %s [%s] %s (%s)\n", id, status[id], title[id], sz[id]; shown++ }
  }
  if (!shown) print "  (nothing unblocked)"
}' TASKS.md
