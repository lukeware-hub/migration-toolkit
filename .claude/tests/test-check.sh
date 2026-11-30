#!/bin/sh
# Scenario tests for check.sh. Usage: sh test-check.sh <scratch dir> <check.sh path>
SCR=$1; CHK=$2; F="$SCR/fx"
rm -rf "$F"; mkdir -p "$F/srcrepo/src"
cat > "$F/srcrepo/src/pricing.py" <<'PY'
from decimal import Decimal, ROUND_HALF_EVEN

def round_price(amount):
    if amount < 0:
        raise ValueError("negative")
    return amount.quantize(Decimal("0.01"), rounding=ROUND_HALF_EVEN)
PY
( cd "$F/srcrepo" && git init -q && git add -A && git -c user.email=t@t -c user.name=t commit -qm init )
SHA=$(git -C "$F/srcrepo" rev-parse HEAD)
SHA7=$(printf '%s' "$SHA" | cut -c1-7)
git clone -q "$F/srcrepo" "$F/snap"

gen() {
  D=$1; P="$F/proj"
  rm -rf "$P"; mkdir -p "$P/docs/migration/round-price" "$P/src" "$P/test" "$P/docs"
  SHA_USED=$SHA; [ "$D" = pin-bad ] && SHA_USED=0000000000000000000000000000000000000000
  S7=$SHA7; [ "$D" = badcite-sha ] && S7=abcdef1
  cat > "$P/docs/migration/MIGRATION.md" <<EOF
---
source_language: python
source_version: 3.12
source_repo: $F/srcrepo
source_ref: main
source_sha: $SHA_USED
source_snapshot: ../snap
source_root: .
target_language: nodejs
target_version: 22
target_root: .
doc_root: docs
unit_kind: endpoint
toolkit_version: 0.1.0
artifact_language: pt-BR
doc_language: pt-BR
limit_dispatch: 2
limit_review_rounds: 3
limit_fix_rounds: 2
---
# Migração

## Backlog
1. round-price | backend | endpoint | src/pricing.py | depends: none | service: none
EOF
  printf 'export function roundPrice(a) { return a }\n' > "$P/src/round.js"
  printf 'console.log("test")\n' > "$P/test/round.test.js"
  L6=6; [ "$D" = badcite-line ] && L6=99
  EX="$P/docs/migration/round-price/extraction.md"
  cat > "$EX" <<EOF
---
unit: round-price
stage: extract
status: ok
source_sha: $SHA_USED
---
# round-price

## Entry points
- \`src/pricing.py:3 @$S7\` round_price

### BR-ROUND-001 Negative amounts are rejected
- Class: none
- Statement: negative amounts raise ValueError. Evidence: \`src/pricing.py:4-5 @$S7\` "raise ValueError".

### BR-ROUND-002 Half-even rounding to cents
- Class: none
- Statement: quantize to 0.01 with ROUND_HALF_EVEN. Evidence: \`src/pricing.py:$L6 @$S7\` "ROUND_HALF_EVEN".

## Legacy decisions contrary to best practice
- none found: searched src/pricing.py for overrides
EOF
  EHASH=$(sh "$CHK" hash "$EX")
  PEND_BLK=no; PEND_RES="- resolution: EUR only"
  [ "$D" = pend ] && { PEND_BLK=yes; PEND_RES="- resolution:"; }
  FR2="### FR-002 Round half-even to cents
- Source: BR-ROUND-002"
  [ "$D" = uncovered ] && FR2="### FR-002 Round half-even to cents
- Source: none"
  SP="$P/docs/migration/round-price/spec.md"
  cat > "$SP" <<EOF
---
unit: round-price
stage: spec
status: ok
upstream_extraction: $EHASH
---
# Spec

### FR-001 Reject negative amounts
- Source: BR-ROUND-001

$FR2

## Pending

### PEND-001 Currency
- blocking: $PEND_BLK
$PEND_RES
EOF
  [ "$D" = extract-edit ] && printf '\nNote added after the spec.\n' >> "$EX"
  SHASH=$(sh "$CHK" hash "$SP")
  PL="$P/docs/migration/round-price/plan.md"
  cat > "$PL" <<EOF
---
unit: round-price
stage: plan
status: ok
upstream_spec: $SHASH
---
# Plan

### ID-001 Decimal handling
- status: accepted
- Trace: FR-001 -> T-001; FR-002 -> T-002
EOF
  PHASH=$(sh "$CHK" hash "$PL")
  T2_STATUS=done; T2_EV="node --test: pass"
  [ "$D" = blocked-task ] && T2_STATUS=blocked
  [ "$D" = done-noev ] && T2_EV=""
  TK="$P/docs/migration/round-price/tasks.md"
  cat > "$TK" <<EOF
---
unit: round-price
stage: tasks
status: ok
upstream_spec: $SHASH
upstream_plan: $PHASH
---
# Tasks

### T-001 Reject negative amounts
status: done
kind: test
depends: none
files: test/round.test.js
spec: FR-001
validation: node --test
evidence: node --test: pass

### T-002 Half-even rounding
status: $T2_STATUS
kind: impl
depends: T-001
files: src/round.js
spec: FR-002
validation: node --test
evidence: $T2_EV
EOF
  if [ "$T2_STATUS" = done ]; then
    SC=$( { printf '== src/round.js\n'; cat "$P/src/round.js"; printf '== test/round.test.js\n'; cat "$P/test/round.test.js"; } | cksum | awk '{ print $1 }')
  else
    SC=$( { printf '== test/round.test.js\n'; cat "$P/test/round.test.js"; } | cksum | awk '{ print $1 }')
  fi
  RVF=fixed; [ "$D" = review-open-ok ] && RVF=open
  RV="$P/docs/migration/round-price/review.md"
  cat > "$RV" <<EOF
---
unit: round-price
stage: review
status: ok
round: 1
evidence_level: L2
verify: pass
scope_hash: $SC
---
# Review

### RV-001 Example finding
status: $RVF
EOF
  DOC="$P/docs/round-price.md"
  XH=$(sh "$CHK" hash "$EX"); SH=$(sh "$CHK" hash "$SP"); PH=$(sh "$CHK" hash "$PL"); TH=$(sh "$CHK" hash "$TK")
  cat > "$DOC" <<EOF
---
unit: round-price
stage: doc
status: ok
scope_hash: $SC
---
# round-price

## Fontes
| Fonte | cksum |
|---|---|
| extraction | $XH |
| spec | $SH |
| plan | $PH |
| tasks | $TH |
EOF
  [ "$D" = missing-extract ] && rm -f "$EX"
  if [ "$D" = crlf ]; then
    for f in "$P/docs/migration/MIGRATION.md" "$EX" "$SP" "$PL" "$TK" "$RV" "$DOC"; do
      [ -f "$f" ] && awk '{ printf "%s\r\n", $0 }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
    done
  fi
}

PASS=0; FAIL=0
# run <name> <expected line>...: each expected text must appear in the status output of the scenario
run() {
  name=$1; shift
  out=$(cd "$F/proj" && sh "$CHK" status round-price 2>&1); cd "$F" || exit 1
  for e in "$@"; do
    if printf '%s\n' "$out" | grep -qF -- "$e"; then PASS=$((PASS + 1)); echo "ok    $name: $e"
    else FAIL=$((FAIL + 1)); echo "FAIL  $name: expected [$e]"; printf '%s\n' "$out" | sed 's/^/      | /'; fi
  done
}
expect() { # <name> <expected> <actual>
  if printf '%s\n' "$3" | grep -qF -- "$2"; then PASS=$((PASS + 1)); echo "ok    $1"
  else FAIL=$((FAIL + 1)); echo "FAIL  $1: expected [$2] got [$3]"; fi
}

gen none
EX="$F/proj/docs/migration/round-price/extraction.md"
IND=$(awk 'c>=2{print} /^---$/{c++}' "$EX" | cksum | awk '{ print $1 }')
expect "hash cross-check (independent awk vs check.sh hash)" "$IND" "$(sh "$CHK" hash "$EX")"

gen none;            run "valid unit" "round-price extract OK" "round-price build OK done=2/2" "round-price review OK round=1 open=0" "round-price doc OK" "round-price deps OK" "round-price ready YES platform=backend kind=endpoint" "toolkit OK"
gen extract-edit;    run "extraction edited after spec" "round-price spec STALE upstream_extraction" "ready NO"
gen badcite-line;    run "citation line out of range" "cite=src/pricing.py:99:out-of-range"
gen badcite-sha;     run "citation with wrong sha" "sha-mismatch"
gen pin-bad;         run "source_sha does not match snapshot" "pin INVALID" "ready NO"
gen pend;            run "blocking PEND open" "round-price spec BLOCKED open-blocking: PEND-001"
gen uncovered;       run "BR without FR in spec" "uncovered-BR-ROUND-002" "no-source-FR-002"
expect "ids names the uncovered BR" "no-spec-BR-ROUND-002" "$(cd "$F/proj" && sh "$CHK" ids round-price)"; cd "$F"
gen blocked-task;    run "task blocked" "round-price build BLOCKED T-002"
gen done-noev;       run "done task without evidence" "round-price build INVALID evidence:T-002"
gen review-open-ok;  run "review ok with open finding" "round-price review INVALID open=1 blocked=0 with status ok" "round-price doc STALE review-not-ok"
gen crlf;            run "all artifacts with CRLF (must stay OK)" "round-price doc OK" "ready YES"
gen missing-extract; run "extraction missing" "round-price extract MISSING" "upstream_extraction-file-missing"
gen none; printf 'changed\n' >> "$F/proj/src/round.js"; run "source file changed after review and doc" "round-price review STALE scope_hash" "round-price doc STALE"
gen none; expect "cites passes" "cites OK 3" "$(cd "$F/proj" && sh "$CHK" cites docs/migration/round-price/extraction.md)"; cd "$F"
gen none; expect "whole status lists the unit" "round-price ready YES" "$(cd "$F/proj" && sh "$CHK" status)"; cd "$F"

# withdrawn task: closed, no evidence needed, out of the denominator
gen none; TK="$F/proj/docs/migration/round-price/tasks.md"
printf '\n### T-003 Retired step\nstatus: withdrawn\nkind: impl\ndepends: none\nfiles:\nevidence:\n' >> "$TK"
run "withdrawn task" "round-price build OK done=2/2"

# review status ok needs evidence L2 or L3
gen none; RV="$F/proj/docs/migration/round-price/review.md"
awk '{ if ($0 == "evidence_level: L2") print "evidence_level: L1"; else print }' "$RV" > "$RV.tmp" && mv "$RV.tmp" "$RV"
run "review ok with L1 evidence" "round-price review INVALID evidence_level=L1 with status ok"

# review round limit, kept in the artifact
gen none; RV="$F/proj/docs/migration/round-price/review.md"
awk '{ if ($0 == "status: ok") print "status: draft"; else if ($0 == "round: 1") print "round: 4"; else print }' "$RV" > "$RV.tmp" && mv "$RV.tmp" "$RV"
run "review past limit_review_rounds" "round-price review BLOCKED" "limit_review_rounds=3"

# dispatch limit, kept in the artifact
gen none; SPF="$F/proj/docs/migration/round-price/spec.md"
awk 'NR > 1 && !done && $0 == "---" { print "attempts: 3"; done = 1 } { if ($0 == "status: ok") print "status: draft"; else print }' "$SPF" > "$SPF.tmp" && mv "$SPF.tmp" "$SPF"
run "spec past limit_dispatch" "round-price spec BLOCKED limit_dispatch attempts=3 limit=2"

# pt-BR headings and labels are accepted as aliases
gen none; EX="$F/proj/docs/migration/round-price/extraction.md"
awk '{ sub(/^## Legacy decisions contrary to best practice$/, "## Decisões legadas contrárias às boas práticas"); sub(/^- Class:/, "- Classe:"); print }' "$EX" > "$EX.tmp" && mv "$EX.tmp" "$EX"
out=$(cd "$F/proj" && sh "$CHK" status round-price 2>&1); cd "$F"
expect "pt-BR headings keep the extraction valid" "round-price extract OK" "$out"

# dependency states read from the Backlog
gen none; MG="$F/proj/docs/migration/MIGRATION.md"
awk '{ if ($0 ~ /^1\. round-price/) { print "1. round-price | backend | endpoint | src/pricing.py | depends: other | service: none"; print "2. other | backend | endpoint | src/other.py | depends: round-price | service: none" } else print }' "$MG" > "$MG.tmp" && mv "$MG.tmp" "$MG"
run "dependency cycle" "round-price deps CYCLE round-price>other>round-price"
gen none; MG="$F/proj/docs/migration/MIGRATION.md"
awk '{ if ($0 ~ /^1\. round-price/) { print "1. round-price | backend | endpoint | src/pricing.py | depends: other | service: none"; print "2. other | backend | endpoint | src/other.py | depends: none | service: none" } else print }' "$MG" > "$MG.tmp" && mv "$MG.tmp" "$MG"
run "dependency not reviewed yet" "round-price deps WAIT other"

# dashboard: versioned header, one unit line, english machine values
gen none; out=$(cd "$F/proj" && sh "$CHK" dashboard 2>&1); cd "$F"
expect "dashboard header" "$(printf 'dashboard\tv1')" "$out"
expect "dashboard unit health" "health=ready" "$out"
expect "dashboard counts" "$(printf 'tasks_done=2\ttasks_withdrawn=0\ttasks_open=0\ttasks_total=2')" "$out"
expect "dashboard end" "$(printf 'end\tunits=1')" "$out"
gen pend; out=$(cd "$F/proj" && sh "$CHK" dashboard 2>&1); cd "$F"
expect "dashboard blocked unit" "health=blocked" "$out"

# upgrade: a project without toolkit_version gets an edit item
gen none; MG="$F/proj/docs/migration/MIGRATION.md"
grep -v '^toolkit_version:' "$MG" > "$MG.tmp" && mv "$MG.tmp" "$MG"
out=$(cd "$F/proj" && sh "$CHK" upgrade 2>&1); cd "$F"
expect "upgrade asks for toolkit_version" "upgrade project migration edit set toolkit_version" "$out"
gen none; out=$(cd "$F/proj" && sh "$CHK" upgrade 2>&1); cd "$F"
expect "upgrade on a clean project" "upgrade DONE 0 items" "$out"

out=$(cd "$F/proj" && sh "$CHK" bogus 2>&1; echo "exit=$?"); cd "$F"
expect "misuse exits 2" "exit=2" "$out"

echo "----"
echo "pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
