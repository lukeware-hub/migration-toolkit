#!/bin/sh
# check.sh: state of the migration artifacts of one project.
# POSIX sh, LF line endings. Run from the target project root.
# The output is the result; the exit status is 0 when the check ran, 2 on misuse.
#
#   sh check.sh status [unit]   toolkit, pin, deadline and architecture lines, then one line per stage,
#                               "<unit> deps OK|WAIT|CYCLE" and "<unit> ready YES|NO platform=<p> kind=<k>"
#   sh check.sh dashboard       machine-readable summary (tab separated, versioned) for the migrate-dashboard mod
#   sh check.sh upgrade         what each unit must redo after a toolkit upgrade, and the stage to dispatch
#   sh check.sh pin             snapshot HEAD must equal source_sha
#   sh check.sh deadline        project deadline of MIGRATION.md: none, or the days left (OVERDUE when passed)
#   sh check.sh preflight       runtimes and docker images the unit needs on this machine (OK, MISSING, UNKNOWN, WAIVED)
#   sh check.sh probes <unit>   each rule declared numeric, serialization or encoding has a Probe line with its output
#   sh check.sh cites <file>    each path:line @sha7 resolves in the snapshot; each quoted snippet is inside its range
#   sh check.sh symbols <file>  each backticked identifier next to a citation appears in the cited file (advisory)
#   sh check.sh env             env and config names the source reads, with path:line; never values (heuristic)
#   sh check.sh ids [unit]      duplicate ids; BR->spec, FR->tasks and TS->tasks coverage
#   sh check.sh adr [unit]      ADR files: keys, sections, citations, unique ids; DEC->ADR coverage of the unit
#   sh check.sh hash <file>     contract hash: cksum of the body without Gaps, Closure checklist, Notes, Open items
#   sh check.sh hash-full <file> cksum of the whole body (no frontmatter), LF only
#   sh check.sh hash-migration  contract hash of MIGRATION.md (ARCHITECTURE.md stamps it): frontmatter without
#                               deadline, limits and toolkit_version, body without Backlog
#   sh check.sh show <unit> <stage> <id>...  only the named "### <id>" blocks of an artifact
#   sh check.sh scope <unit>    cksum of the files of the done tasks (review and doc stamp it)
#   sh check.sh contract        SubagentStop hook: reads the hook JSON on stdin
#
# Frontmatter is read as flat "key: value" lines between the first two "---"; surrounding quotes are removed.
# Files must be UTF-8 without BOM. A unit is a directory under docs/migration/.
# Headings and labels that this script reads are machine keys: each one is accepted in English or in its pt-BR
# alias (see heading_alts), so artifacts and docs can be written in artifact_language and doc_language.

# Byte-wise, locale-independent sorting and matching: hashes must be equal on every machine.
LC_ALL=C; export LC_ALL

TOOLKIT_VERSION=0.1.0
DASHBOARD_FORMAT=v1
MIG=docs/migration/MIGRATION.md

# A citation: path:line[-line] @sha7. Paths may hold [ ] ( ) @ + ~ (route folders such as [id] or (group)).
CITE_ERE='[][A-Za-z0-9_./()@+~-]+:[0-9]+(-[0-9]+)? @[0-9a-f]{7}'
# The same for awk builds without interval support.
CITE_AWK='[][A-Za-z0-9_./()@+~-]+:[0-9]+(-[0-9]+)? @[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]'

# heading_alts <English key>: "English|pt-BR" alternation of a heading or label this script reads.
heading_alts() {
  case "$1" in
    'Gaps') echo 'Gaps|Lacunas' ;;
    'Closure checklist') echo 'Closure checklist|Checklist de fechamento' ;;
    'Notes') echo 'Notes|Notas' ;;
    'Open items') echo 'Open items|Itens em aberto' ;;
    'Legacy decisions contrary to best practice') echo 'Legacy decisions contrary to best practice|Decisões legadas contrárias às boas práticas' ;;
    'Decision') echo 'Decision|Decisão' ;;
    'Legacy evidence') echo 'Legacy evidence|Evidência legada' ;;
    'Reason to keep the legacy behavior') echo 'Reason to keep the legacy behavior|Motivo para manter o comportamento legado' ;;
    'Best practice contradicted') echo 'Best practice contradicted|Boa prática contrariada' ;;
    'Justification') echo 'Justification|Justificativa' ;;
    'Consequences') echo 'Consequences|Consequências' ;;
    'Route and params') echo 'Route and params|Rota e parâmetros' ;;
    'Screen') echo 'Screen|Tela' ;;
    'UI states') echo 'UI states|Estados da UI' ;;
    'Interactions and events') echo 'Interactions and events|Interações e eventos' ;;
    'Navigation in and out') echo 'Navigation in and out|Navegação de entrada e saída' ;;
    'Strings and i18n') echo 'Strings and i18n|Textos e i18n' ;;
    'Accessibility') echo 'Accessibility|Acessibilidade' ;;
    'Command line') echo 'Command line|Linha de comando' ;;
    'Messages and delivery') echo 'Messages and delivery|Mensagens e entrega' ;;
    'Schedule') echo 'Schedule|Agendamento' ;;
    'Public API') echo 'Public API|API pública' ;;
    'Data objects') echo 'Data objects|Objetos de dados' ;;
    'Backlog') echo 'Backlog' ;;
    'Class') echo 'Class|Classe' ;;
    'Probe') echo 'Probe|Sonda' ;;
    'Source') echo 'Source|Fonte' ;;
    'blocking') echo 'blocking|bloqueante' ;;
    'resolution') echo 'resolution|resolução' ;;
    *) echo "$1" ;;
  esac
}

# has_heading <file> <English heading>: the file has "## <heading>" in English or in its alias
has_heading() {
  tr -d '\r' < "$1" | grep -Eqx "## ($(heading_alts "$2"))"
}

# fm <file> <key>: value of a frontmatter key
fm() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk -v k="$2" '
    NR == 1 { if ($0 != "---") exit; infm = 1; next }
    infm && $0 == "---" { exit }
    infm && index($0, k ":") == 1 {
      v = substr($0, length(k) + 2)
      sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
      if (v ~ /^".*"$/ || v ~ /^\047.*\047$/) v = substr(v, 2, length(v) - 2)
      print v; exit
    }'
}

# body <file>: the text after the closing "---", LF only
body() {
  tr -d '\r' < "$1" | awk '
    NR == 1 && $0 == "---" { s = 1; next }
    s == 1 && $0 == "---" { s = 2; next }
    s == 1 { next }
    { print }'
}

# bhash <file>: cksum of the body
bhash() {
  [ -f "$1" ] || return 0
  body "$1" | cksum | awk '{ print $1 }'
}

# chash <file>: cksum of the contract part of the body: every line except the sections that hold
# notes and progress (Gaps, Closure checklist, Notes, Open items). Downstream stages stamp this one.
chash() {
  [ -f "$1" ] || return 0
  re="^## ($(heading_alts 'Gaps')|$(heading_alts 'Closure checklist')|$(heading_alts 'Notes')|$(heading_alts 'Open items'))\$"
  body "$1" | awk -v re="$re" '
    /^## / { skip = ($0 ~ re) }
    !skip { print }' | cksum | awk '{ print $1 }'
}

# mhash: contract hash of MIGRATION.md. Frontmatter without the keys that change during the run (deadline,
# limits, toolkit_version) and body without the Backlog, so adding a unit or moving the deadline does not make
# ARCHITECTURE.md stale.
mhash() {
  [ -f "$MIG" ] || return 0
  tr -d '\r' < "$MIG" | awk '
    NR == 1 && $0 == "---" { fmode = 1; print; next }
    fmode && $0 == "---" { fmode = 0; print; next }
    fmode && /^(deadline|limit_[a-z_]+|toolkit_version):/ { next }
    !fmode && /^## / { skip = ($0 == "## Backlog") }
    !skip { print }' | cksum | awk '{ print $1 }'
}

# up_match <stamp> <file>: the stamp is the contract hash of the file, or the full-body hash of an
# artifact written before the contract hash existed (same body, so not stale)
up_match() {
  [ "$1" = "$(chash "$2")" ] || [ "$1" = "$(bhash "$2")" ]
}

# show_blocks <file> <id>...: the "### <id>" blocks named, each up to the next heading of level 2 or 3
show_blocks() {
  f=$1; shift
  ids=" $* "
  tr -d '\r' < "$f" | awk -v ids="$ids" '
    /^## / { on = 0; next }
    /^### / { id = $2; sub(/:$/, "", id); on = (index(ids, " " id " ") > 0) }
    on { print }'
}

sha7() { printf '%s' "$1" | cut -c1-7; }

line() {
  d=${4:--}; d=${d# }
  printf '%s %s %s %s\n' "$1" "$2" "$3" "$d"
}

valid_unit() {
  case "$1" in
    ''|*[!a-z0-9-]*|-*|*-|*--*) return 1 ;;
  esac
  return 0
}

# units: one unit id per line, from the directories under docs/migration/
units() {
  for d in docs/migration/*/; do
    [ -d "$d" ] || continue
    u=$(basename "$d")
    [ "$u" = adr ] && continue
    if valid_unit "$u"; then echo "$u"; else echo "check: ignored directory $u" >&2; fi
  done
}

# has_id <file> <id>: the id appears as a whole token
has_id() {
  [ -f "$1" ] && grep -Eq "(^|[^A-Za-z0-9-])$2([^A-Za-z0-9-]|\$)" "$1"
}

# ids_of <file> <heading id regex>: ids of "### <id>" headings
ids_of() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | grep -E "^### $2" | awk '{ sub(/:$/, "", $2); print $2 }'
}

# dup_ids <file>: " dup=<id>" for every repeated id heading
dup_ids() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | grep -E '^### (BR|FR|TS|PEND|ID|T|RV)-' \
    | awk '{ sub(/:$/, "", $2); print $2 }' | sort | uniq -d \
    | while IFS= read -r i; do printf ' dup=%s' "$i"; done
}

# open_blocking_pend <spec>: ids of PEND blocks with "blocking: yes" and no resolution
open_blocking_pend() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk -v bre="^- ($(heading_alts blocking)): *(yes|sim)" -v rre="^- ($(heading_alts resolution)):" '
    function emit() { if (id != "" && blk && !res) print id }
    /^### PEND-/ { emit(); id = $2; sub(/:$/, "", id); blk = 0; res = 0; next }
    /^### / { emit(); id = ""; next }
    $0 ~ bre { blk = 1; next }
    $0 ~ rre { v = $0; sub(rre, "", v); gsub(/^[ \t]+|[ \t]+$/, "", v); if (v != "") res = 1; next }
    END { emit() }'
}

# tasks_tsv <tasks>: id, status, kind, depends, files, evidence (tab separated)
tasks_tsv() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk '
    function val(s) { sub(/^[a-z_]+:[ \t]*/, "", s); sub(/[ \t]+$/, "", s); return s }
    function flush() { if (id != "") printf "%s\t%s\t%s\t%s\t%s\t%s\n", id, st, kd, dp, fl, ev }
    /^### T-[0-9]+/ { flush(); id = $2; sub(/:$/, "", id); st = kd = dp = fl = ev = ""; next }
    /^status:/ { st = val($0); next }
    /^kind:/ { kd = val($0); next }
    /^depends:/ { dp = val($0); next }
    /^files:/ { fl = val($0); next }
    /^evidence:/ { ev = val($0); next }
    END { flush() }'
}

# task_issues <tasks>: " task=<id>:<problem>" tokens
task_issues() {
  tasks_tsv "$1" | awk -F '\t' '
    NF == 0 { next }
    { n++; id[n] = $1; st[n] = $2; kd[n] = $3; dp[n] = $4; known[$1] = 1 }
    END {
      for (i = 1; i <= n; i++) {
        if (st[i] !~ /^(pending|in_progress|done|blocked|withdrawn)$/) printf " task=%s:bad-status", id[i]
        if (kd[i] !~ /^(setup|capture|test|impl|verify)$/) printf " task=%s:bad-kind", id[i]
        m = split(dp[i], parts, ",")
        for (j = 1; j <= m; j++) {
          d = parts[j]; gsub(/[ \t]/, "", d)
          if (d != "" && d != "none" && !(d in known)) printf " task=%s:unknown-dep-%s", id[i], d
        }
      }
    }'
}

# cites_bad <file>: "cite=<path>:<lines>:<reason>" for each bad citation
cites_bad() {
  [ -f "$1" ] || return 0
  s7=$(sha7 "$(fm "$MIG" source_sha)")
  sroot=$(fm "$MIG" source_root); sroot=${sroot:-.}
  snap=$(fm "$MIG" source_snapshot)
  tr -d '\r' < "$1" | grep -Eo "$CITE_ERE" | sort -u \
  | while IFS= read -r c; do
      p=${c%%:*}; rest=${c#*:}; lp=${rest%% *}; cs=${c##* @}
      if [ "$cs" != "$s7" ]; then printf 'cite=%s:%s:sha-mismatch\n' "$p" "$lp"; continue; fi
      f="$snap/$sroot/$p"
      if [ ! -f "$f" ]; then printf 'cite=%s:%s:missing-file\n' "$p" "$lp"; continue; fi
      start=${lp%%-*}; end=${lp#*-}; [ "$end" = "$lp" ] && end=$start
      total=$(awk 'END { print NR }' "$f")
      if [ "$end" -lt "$start" ] || [ "$start" -lt 1 ] || [ "$end" -gt "$total" ]; then
        printf 'cite=%s:%s:out-of-range\n' "$p" "$lp"
      fi
    done
}

cites_tokens() { cites_bad "$1" | while IFS= read -r t; do printf ' %s' "$t"; done; }

ADR_DIR=docs/migration/adr

# section <file> <heading>: body of "## <heading>", up to the next "## " heading
section() {
  tr -d '\r' < "$1" | awk -v hre="^## ($(heading_alts "$2"))" '
    $0 ~ (hre "$") { on = 1; next }
    /^## / { on = 0 }
    on { print }'
}

# dec_issues <extraction>: " dec-section-absent" or " no-evidence-<DEC id>" for the legacy decision section
dec_issues() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk -v hre="^## ($(heading_alts 'Legacy decisions contrary to best practice'))" -v cre="$CITE_AWK" '
    $0 ~ hre { sec = 1; seen = 1; next }
    /^## / { sec = 0 }
    sec && /^- DEC-[0-9][0-9][0-9]:/ {
      id = $2; sub(/:$/, "", id)
      cnt[id]++
      if (cnt[id] == 2) printf " dup-%s", id
      if ($0 !~ cre) printf " no-evidence-%s", id
    }
    END { if (!seen) printf " dec-section-absent" }'
}

# adr_file_issues <file>: " <problem>" tokens for one ADR file
adr_file_issues() {
  f=$1; b=$(basename "$f" .md); out=""
  case "$b" in
    ADR-[0-9][0-9][0-9]-*) pre=$(printf '%s' "$b" | cut -c1-7) ;;
    *) printf ' name-invalid'; return ;;
  esac
  [ "$(fm "$f" id)" = "$pre" ] || out="$out id-mismatch"
  for k in status unit candidate source_sha; do
    [ -n "$(fm "$f" "$k")" ] || out="$out key-$k"
  done
  case "$(fm "$f" status)" in accepted|superseded) ;; *) out="$out status-invalid" ;; esac
  for h in "Decision" "Legacy evidence" "Reason to keep the legacy behavior" "Best practice contradicted" "Justification" "Consequences"; do
    has_heading "$f" "$h" || out="$out sec-$(printf '%s' "$h" | tr ' ' '_')"
  done
  section "$f" "Legacy evidence" | grep -Eq "$CITE_ERE" || out="$out no-legacy-cite"
  section "$f" "Best practice contradicted" | grep -Eq 'https?://|@[0-9a-f]{7}' || out="$out no-practice-source"
  bad=$(cites_bad "$f" | tr '\n' ' ')
  [ -n "$bad" ] && out="$out $bad"
  printf '%s' "$out"
}

# dec_coverage <unit>: " missing-adr-<DEC id>" for each DEC without an ADR, " orphan-<ADR>" for each ADR without a DEC
dec_coverage() {
  ex="docs/migration/$1/extraction.md"; out=""
  [ -f "$ex" ] || { printf ' extraction-absent'; return; }
  has_heading "$ex" 'Legacy decisions contrary to best practice' || { printf ' dec-section-absent'; return; }
  decs=$(section "$ex" "Legacy decisions contrary to best practice" | grep -Eo '^- DEC-[0-9]{3}' | sed 's/^- //' | sort -u)
  for d in $decs; do
    found=0
    for af in "$ADR_DIR"/ADR-*.md; do
      [ -f "$af" ] || continue
      if [ "$(fm "$af" unit)" = "$1" ] && [ "$(fm "$af" candidate)" = "$d" ]; then found=1; break; fi
    done
    [ "$found" = 1 ] || out="$out missing-adr-$d"
  done
  for af in "$ADR_DIR"/ADR-*.md; do
    [ -f "$af" ] || continue
    [ "$(fm "$af" unit)" = "$1" ] || continue
    c=$(fm "$af" candidate)
    printf '%s\n' "$decs" | grep -qx "$c" || out="$out orphan-$(basename "$af" .md)"
  done
  printf '%s' "$out"
}

# adr_issues [unit]: problems of the ADR files (the unit's own when a unit is given), duplicate ids, DEC coverage
adr_issues() {
  u=$1; out=""
  for af in "$ADR_DIR"/ADR-*.md; do
    [ -f "$af" ] || continue
    if [ -n "$u" ] && [ "$(fm "$af" unit)" != "$u" ]; then continue; fi
    p=$(adr_file_issues "$af")
    [ -n "$p" ] && out="$out $(basename "$af" .md):$p"
  done
  for d in $(for af in "$ADR_DIR"/ADR-*.md; do [ -f "$af" ] && fm "$af" id; done | sort | uniq -d); do
    out="$out dup-$d"
  done
  [ -n "$u" ] && out="$out$(dec_coverage "$u")"
  printf '%s' "$out"
}

# adr_cmd [unit]: one line, "<unit|adr> adr OK|INVALID n=<count>"
adr_cmd() {
  u=${1:-}
  if [ -n "$u" ]; then valid_unit "$u" || { echo "unit INVALID $u"; return; }; fi
  n=$(ls "$ADR_DIR"/ADR-*.md 2>/dev/null | wc -l | tr -d ' ')
  bad=$(adr_issues "$u")
  label=${u:-adr}
  if [ -z "$bad" ]; then echo "$label adr OK n=$n"; else echo "$label adr INVALID n=$n$bad"; fi
}

# rules_without_evidence <extraction>: " no-evidence-<BR id>" for each rule block without a citation
rules_without_evidence() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk -v cre="$CITE_AWK" '
    function flush() { if (cur != "" && !ok) printf " no-evidence-%s", cur; cur = ""; ok = 0 }
    /^### BR-/ { flush(); cur = $2; sub(/:$/, "", cur); next }
    /^### / { flush(); next }
    cur != "" && $0 ~ cre { ok = 1 }
    END { flush() }'
}

# rules_without_quote <extraction>: " no-quote-<BR id>" for each rule block whose citation carries no quoted snippet
rules_without_quote() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk '
    function flush() { if (cur != "" && !ok) printf " no-quote-%s", cur; cur = ""; ok = 0 }
    /^### BR-/ { flush(); cur = $2; sub(/:$/, "", cur); next }
    /^### / { flush(); next }
    cur != "" && /@[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]`? +"[^"]+"/ { ok = 1 }
    END { flush() }'
}

# A snippet is a quoted text right after a citation: `path:line @sha7` "snippet" (the backtick is optional).
# Quotes that follow no citation are prose and are not checked.
QUOTE_PAIR="$CITE_ERE"'`? +"[^"]+"'

# quotes_bad <file>: "quote=<path>:<lines>:not-in-range" for each snippet that is not on one line of its cited range.
# The snippet is read from the snapshot.
quotes_bad() {
  [ -f "$1" ] || return 0
  sroot=$(fm "$MIG" source_root); sroot=${sroot:-.}
  snap=$(fm "$MIG" source_snapshot)
  tr -d '\r' < "$1" | grep -Eo "$QUOTE_PAIR" | while IFS= read -r pair; do
    c=$(printf '%s' "$pair" | grep -Eo "^$CITE_ERE")
    q=$(printf '%s' "$pair" | awk '{ sub(/^[^"]*"/, ""); sub(/"$/, ""); print }')
    p=${c%%:*}; r=${c#*:}; lp=${r%% *}
    start=${lp%%-*}; end=${lp#*-}; [ "$end" = "$lp" ] && end=$start
    f="$snap/$sroot/$p"
    if [ ! -f "$f" ]; then printf 'quote=%s:%s:file-missing\n' "$p" "$lp"; continue; fi
    if sed -n "${start},${end}p" "$f" | tr -d '\r' | grep -qF -- "$q"; then :
    else printf 'quote=%s:%s:not-in-range\n' "$p" "$lp"; fi
  done
}

# rules_without_probe <extraction>: " no-class-<BR id>" for each rule block without a valid "- Class:" line
# (none, numeric, serialization or encoding); " no-probe-<BR id>" for each rule declared numeric, serialization or
# encoding that has no "- Probe:" line with its command and decisive output ("->").
rules_without_probe() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk -v cl="^- ($(heading_alts Class)): *" -v pr="^- ($(heading_alts Probe)): .*->" '
    function flush() {
      if (cur != "") {
        if (!any) printf " no-class-%s", cur
        else if (cls && !prb) printf " no-probe-%s", cur
      }
      cur = ""; any = 0; cls = 0; prb = 0
    }
    /^### BR-/ { flush(); cur = $2; sub(/:$/, "", cur); next }
    /^### / { flush(); next }
    cur != "" && $0 ~ (cl "(none|numeric|serialization|encoding)") { any = 1 }
    cur != "" && $0 ~ (cl "(numeric|serialization|encoding)") { cls = 1 }
    cur != "" && $0 ~ pr { prb = 1 }
    END { flush() }'
}

# do_probes <unit>: one line, "<unit> probes OK|INVALID", for the rules declared measurable in the extraction
do_probes() {
  f="docs/migration/$1/extraction.md"
  [ -f "$f" ] || { echo "$1 probes MISSING"; return; }
  bad=$(rules_without_probe "$f")
  if [ -z "$bad" ]; then echo "$1 probes OK -"; else echo "$1 probes INVALID$bad"; fi
}

# frs_without_source <spec>: " no-source-<FR id>" for each FR block without "Source: BR-"
frs_without_source() {
  [ -f "$1" ] || return 0
  tr -d '\r' < "$1" | awk -v sre="($(heading_alts Source)):[ ]*BR-[A-Z0-9-]+-[0-9][0-9][0-9]" '
    function flush() { if (cur != "" && !ok) printf " no-source-%s", cur; cur = ""; ok = 0 }
    /^### FR-/ { flush(); cur = $2; sub(/:$/, "", cur); next }
    /^### / { flush(); next }
    cur != "" && $0 ~ sre { ok = 1 }
    END { flush() }'
}

PLATFORMS='backend web mobile cli batch library data'
KINDS='endpoint feature screen job consumer command library sql shared'

# backlog_tsv: the Backlog of MIGRATION.md, one unit per line: id, platform, kind, entry, depends (comma list
# or none), service. Line form: "N. <id> | <platform> | <kind> | <entry> | depends: <ids|none> | service: <s>".
backlog_tsv() {
  [ -f "$MIG" ] || return 0
  tr -d '\r' < "$MIG" | awk '
    /^## / { on = ($0 == "## Backlog"); next }
    on && /^[0-9]+\. / {
      sub(/^[0-9]+\. /, "")
      n = split($0, f, "|")
      for (i = 1; i <= n; i++) gsub(/^[ \t]+|[ \t]+$/, "", f[i])
      dep = ""; svc = ""
      for (i = 4; i <= n; i++) {
        if (f[i] ~ /^depends:/) { dep = f[i]; sub(/^depends:[ \t]*/, "", dep); gsub(/[ \t]/, "", dep) }
        else if (f[i] ~ /^service:/) { svc = f[i]; sub(/^service:[ \t]*/, "", svc) }
      }
      if (dep == "") dep = "none"
      printf "%s\t%s\t%s\t%s\t%s\t%s\n", f[1], f[2], f[3], f[4], dep, svc
    }'
}

# backlog_field <unit> <column 2..6>: one column of the unit's Backlog line, empty when the unit is not listed
backlog_field() {
  backlog_tsv | awk -F '\t' -v u="$1" -v c="$2" '$1 == u { print $c; exit }'
}

# unit_platform [unit]: the platform of the unit's Backlog line, else unit_platform of MIGRATION.md, else backend
unit_platform() {
  p=""
  [ -n "${1:-}" ] && p=$(backlog_field "$1" 2)
  [ -n "$p" ] || p=$(fm "$MIG" unit_platform)
  printf '%s' "${p:-backend}"
}

# unit_kind [unit]: the kind of the unit's Backlog line, else unit_kind of MIGRATION.md, else endpoint
unit_kind() {
  k=""
  [ -n "${1:-}" ] && k=$(backlog_field "$1" 3)
  [ -n "$k" ] || k=$(fm "$MIG" unit_kind)
  printf '%s' "${k:-endpoint}"
}

in_list() { case " $2 " in *" $1 "*) return 0 ;; esac; return 1; }

# platform_sections_bad <doc> <platform> <kind>: " sec-<name>-absent" tokens for the sections the unit doc needs
platform_sections_bad() {
  f=$1; pl=$2; kd=$3
  case "$pl" in
    web|mobile)
      has_heading "$f" 'Route and params' || has_heading "$f" 'Screen' || printf ' sec-route-or-screen-absent'
      for s in 'UI states' 'Interactions and events' 'Navigation in and out' 'Strings and i18n' 'Accessibility'; do
        has_heading "$f" "$s" || printf ' sec-%s-absent' "$(printf '%s' "$s" | tr ' ' '_')"
      done ;;
  esac
  case "$kd" in
    command) need='Command line' ;;
    job) need='Schedule' ;;
    consumer) need='Messages and delivery' ;;
    library) need='Public API' ;;
    sql) need='Data objects' ;;
    *) need='' ;;
  esac
  [ -z "$need" ] || has_heading "$f" "$need" || printf ' sec-%s-absent' "$(printf '%s' "$need" | tr ' ' '_')"
}

# deps_line <unit>: "<unit> deps OK -", "<unit> deps WAIT <ids>" (a dependency whose review is not OK yet),
# "<unit> deps CYCLE <path>" or "<unit> deps UNKNOWN <ids>" (a dependency missing from the Backlog)
deps_line() {
  u=$1; bt=$(backlog_tsv)
  dep=$(printf '%s\n' "$bt" | awk -F '\t' -v u="$u" '$1 == u { print $5; exit }')
  case "$dep" in ''|none) echo "$u deps OK -"; return ;; esac
  cyc=$(printf '%s\n' "$bt" | awk -F '\t' -v start="$u" '
    { d[$1] = $5 }
    function walk(n, path,    m, parts, i) {
      if (n in onpath) { if (n == start) found = path; return }
      if (n in seen) return
      seen[n] = 1; onpath[n] = 1
      if (d[n] != "" && d[n] != "none") {
        m = split(d[n], parts, ",")
        for (i = 1; i <= m && found == ""; i++) if (parts[i] != "") walk(parts[i], path ">" parts[i])
      }
      delete onpath[n]
    }
    END { walk(start, start); print found }')
  if [ -n "$cyc" ]; then echo "$u deps CYCLE $cyc"; return; fi
  wait=""; unk=""
  for d in $(printf '%s' "$dep" | tr ',' ' '); do
    printf '%s\n' "$bt" | awk -F '\t' -v d="$d" '$1 == d { f = 1 } END { exit !f }' || { unk="$unk,$d"; continue; }
    rv=$(review_line "$d" | awk '{ print $3 }')
    [ "$rv" = OK ] || wait="$wait,$d"
  done
  if [ -n "$unk" ]; then echo "$u deps UNKNOWN ${unk#,}"
  elif [ -n "$wait" ]; then echo "$u deps WAIT ${wait#,}"
  else echo "$u deps OK -"; fi
}

# deadline_line: the project deadline. "none" when MIGRATION.md sets no date; a date gives the
# days left, negative and marked OVERDUE once it has passed. CHECK_TODAY (YYYY-MM-DD) replaces
# today's date; the tests use it.
deadline_line() {
  d=$(fm "$MIG" deadline)
  case "$d" in
    ''|none) echo "deadline none days=-"; return ;;
  esac
  case "$d" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
    *) echo "deadline INVALID value=$d"; return ;;
  esac
  today=${CHECK_TODAY:-$(date -u +%Y-%m-%d)}
  # Pure awk calendar (proleptic Gregorian, days from civil): no GNU "date -d", so it runs on BSD and macOS too.
  days=$(awk -v a="$d" -v b="$today" '
    function valid(s,    y, m, d, ml) {
      y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
      if (m < 1 || m > 12 || d < 1) return 0
      ml = substr("312831303130313130313031", (m - 1) * 2 + 1, 2) + 0
      if (m == 2 && ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0)) ml = 29
      return d <= ml
    }
    function dn(s,    y, m, d, era, yoe, doy, doe) {
      y = substr(s, 1, 4) + 0; m = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
      if (m <= 2) y--
      era = int(y / 400); yoe = y - era * 400
      doy = int((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1
      doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
      return era * 146097 + doe
    }
    BEGIN { if (!valid(a) || !valid(b)) print "INVALID"; else print dn(a) - dn(b) }')
  [ "$days" = INVALID ] && { echo "deadline INVALID value=$d"; return; }
  if [ "$days" -lt 0 ]; then echo "deadline $d days=$days OVERDUE"
  else echo "deadline $d days=$days"; fi
}

pin_line() {
  sha=$(fm "$MIG" source_sha); snap=$(fm "$MIG" source_snapshot)
  if [ -z "$snap" ] || [ ! -d "$snap" ]; then echo "pin MISSING snapshot=${snap:-absent}"; return; fi
  if [ -z "$sha" ]; then echo "pin INVALID source_sha-absent"; return; fi
  head=$(git -C "$snap" rev-parse HEAD 2>/dev/null)
  if [ -z "$head" ]; then echo "pin INVALID snapshot-not-a-git-checkout"; return; fi
  if [ "$head" = "$sha" ]; then echo "pin OK $(sha7 "$sha")"
  else echo "pin INVALID head=$(sha7 "$head") source_sha=$(sha7 "$sha")"; fi
}

# scope_hash <unit>: cksum over the files of the done tasks, LF-normalized
scope_hash() {
  troot=$(fm "$MIG" target_root); troot=${troot:-.}
  tasks_tsv "docs/migration/$1/tasks.md" | awk -F '\t' '$2 == "done" { print $5 }' \
    | tr ',' '\n' | awk '{ gsub(/^[ \t]+|[ \t]+$/, "") } $0 != ""' | sort -u \
    | while IFS= read -r p; do
        if [ -f "$troot/$p" ]; then printf '== %s\n' "$p"; tr -d '\r' < "$troot/$p"
        else printf '== %s MISSING\n' "$p"; fi
      done | cksum | awk '{ print $1 }'
}

req_up() {
  case "$1" in
    spec) echo extraction ;;
    plan) echo spec ;;
    tasks) echo "spec plan" ;;
  esac
}

# check_artifact <unit> <stage> <file>: extraction, spec, plan, tasks
check_artifact() {
  u=$1; s=$2; f=$3; state=""; bad=""; stale=""; info=""
  [ -f "$f" ] || { line "$u" "$s" MISSING; return; }
  st=$(fm "$f" status)
  case "$st" in
    draft) state=DRAFT ;;
    ok) state=OK ;;
    blocked) state=BLOCKED ;;
    *) line "$u" "$s" INVALID "status=${st:-absent}"; return ;;
  esac
  [ "$(fm "$f" unit)" = "$u" ] || bad="$bad unit-key"
  [ "$(fm "$f" stage)" = "$s" ] || bad="$bad stage-key"
  for x in $(req_up "$s"); do
    v=$(fm "$f" "upstream_$x")
    if [ -z "$v" ]; then bad="$bad upstream_$x-absent"
    elif [ ! -f "docs/migration/$u/$x.md" ]; then bad="$bad upstream_$x-file-missing"
    elif ! up_match "$v" "docs/migration/$u/$x.md"; then stale="$stale upstream_$x"
    fi
  done
  case "$s" in
    extract)
      bad="$bad$(dup_ids "$f")$(cites_tokens "$f")$(rules_without_evidence "$f")$(rules_without_quote "$f")$(rules_without_probe "$f")$(dec_issues "$f")"
      es=$(fm "$f" source_sha)
      if [ -z "$es" ]; then bad="$bad source_sha-absent"
      elif [ "$es" != "$(fm "$MIG" source_sha)" ]; then stale="$stale source_sha"
      fi ;;
    spec)
      for id in $(ids_of "docs/migration/$u/extraction.md" 'BR-[A-Z0-9-]+-[0-9]{3}'); do
        has_id "$f" "$id" || bad="$bad uncovered-$id"
      done
      bad="$bad$(dup_ids "$f")$(frs_without_source "$f")"
      pend=$(open_blocking_pend "$f" | tr '\n' ' ')
      if [ -n "$pend" ]; then state=BLOCKED; info="open-blocking: $pend"; fi ;;
    plan)
      for id in $(ids_of "docs/migration/$u/spec.md" '(FR|TS)-[0-9]{3}'); do
        has_id "$f" "$id" || bad="$bad plan-misses-$id"
      done
      bad="$bad$(dup_ids "$f")$(adr_issues "$u")" ;;
    tasks)
      bad="$bad$(dup_ids "$f")$(task_issues "$f")"
      for id in $(ids_of "docs/migration/$u/spec.md" '(FR|TS)-[0-9]{3}'); do
        has_id "$f" "$id" || bad="$bad uncovered-$id"
      done ;;
  esac
  if [ -n "$bad" ]; then line "$u" "$s" INVALID "$bad"; return; fi
  if [ -n "$stale" ]; then line "$u" "$s" STALE "$stale"; return; fi
  # Dispatch limit: each worker run increments "attempts" in its artifact; past the limit a stage that is not OK
  # stops for the user, so /clear cannot reset the count.
  if [ "$state" != OK ]; then
    at=$(fm "$f" attempts); lim=$(fm "$MIG" limit_dispatch)
    case "$at" in ''|*[!0-9]*) ;; *)
      case "$lim" in ''|*[!0-9]*) ;; *)
        if [ "$at" -gt "$lim" ]; then state=BLOCKED; info="limit_dispatch attempts=$at limit=$lim ${info#-}"; fi ;;
      esac ;;
    esac
  fi
  line "$u" "$s" "$state" "${info:--}"
}

# build_line <unit>: derived from the task statuses
build_line() {
  f="docs/migration/$1/tasks.md"
  [ -f "$f" ] || { line "$1" build MISSING; return; }
  troot=$(fm "$MIG" target_root); troot=${troot:-.}
  # A withdrawn task is closed: it needs no evidence and leaves the denominator.
  res=$(tasks_tsv "$f" | awk -F '\t' -v root="$troot" '
    NF == 0 { next }
    $2 == "withdrawn" { next }
    { n++ }
    $2 == "done" {
      d++
      if ($6 == "") bad = bad " evidence:" $1
      m = split($5, fs, ",")
      for (k = 1; k <= m; k++) {
        p = fs[k]; gsub(/^[ \t]+|[ \t]+$/, "", p)
        if (p != "" && system("test -f \"" root "/" p "\"") != 0) bad = bad " missing:" p
      }
    }
    $2 == "blocked" { b++; blocked = blocked " " $1 }
    $2 == "pending" || $2 == "in_progress" { o++ }
    END {
      if (n == 0) print "DRAFT no-tasks"
      else if (bad != "") print "INVALID" bad
      else if (b > 0) print "BLOCKED" blocked
      else if (o > 0) print "DRAFT done=" d + 0 "/" n
      else print "OK done=" d + 0 "/" n
    }')
  st=${res%% *}; det=${res#* }
  line "$1" build "$st" "$det"
}

# review_line <unit>
review_line() {
  u=$1; f="docs/migration/$u/review.md"
  [ -f "$f" ] || { line "$u" review MISSING; return; }
  st=$(fm "$f" status); rd=$(fm "$f" round); rh=$(fm "$f" scope_hash)
  case "$st" in draft|ok|blocked) ;; *) line "$u" review INVALID "status=${st:-absent}"; return ;; esac
  case "$rd" in ''|*[!0-9]*) line "$u" review INVALID "round=${rd:-absent}"; return ;; esac
  lv=$(fm "$f" evidence_level); vf=$(fm "$f" verify)
  case "$lv" in L0|L1|L2|L3) ;; *) line "$u" review INVALID "evidence_level=${lv:-absent}"; return ;; esac
  case "$vf" in pass|fail|'NOT RUN') ;; *) line "$u" review INVALID "verify=${vf:-absent}"; return ;; esac
  if [ "$st" = ok ] && [ "$vf" != pass ]; then line "$u" review INVALID "verify=$vf with status ok"; return; fi
  case "$lv" in L0|L1) [ "$st" = ok ] && { line "$u" review INVALID "evidence_level=$lv with status ok"; return; } ;; esac
  rv=$(tr -d '\r' < "$f" | awk '/^### RV-/ { rv = 1 } rv && /^status:/ { print $2 }')
  open=$(printf '%s\n' "$rv" | grep -c '^open$')
  blk=$(printf '%s\n' "$rv" | grep -c '^blocked$')
  if [ "$st" = ok ] && { [ "$open" -gt 0 ] || [ "$blk" -gt 0 ]; }; then
    line "$u" review INVALID "open=$open blocked=$blk with status ok"; return
  fi
  if [ "$rh" != "$(scope_hash "$u")" ]; then line "$u" review STALE "scope_hash"; return; fi
  case "$st" in ok) rs=OK ;; draft) rs=DRAFT ;; blocked) rs=BLOCKED ;; esac
  # Round limits live in the artifact (round, fix_round), so they survive /clear.
  fr=$(fm "$f" fix_round); fr=${fr:-0}; lr=$(fm "$MIG" limit_review_rounds); lf=$(fm "$MIG" limit_fix_rounds)
  lim=""
  if [ "$rs" != OK ]; then
    case "$lr" in ''|*[!0-9]*) ;; *) [ "$rd" -gt "$lr" ] && lim="$lim limit_review_rounds=$lr" ;; esac
    case "$fr" in ''|*[!0-9]*) ;; *)
      case "$lf" in ''|*[!0-9]*) ;; *) [ "$fr" -gt "$lf" ] && lim="$lim limit_fix_rounds=$lf" ;; esac ;;
    esac
  fi
  if [ -n "$lim" ]; then line "$u" review BLOCKED "round=$rd open=$open fix_round=$fr$lim"; return; fi
  line "$u" review "$rs" "round=$rd open=$open"
}

# doc_line <unit>: documentation of the unit, with the fonts table
doc_line() {
  u=$1; dr=$(fm "$MIG" doc_root); dr=${dr:-docs}; f="$dr/$u.md"
  [ -f "$f" ] || { line "$u" doc MISSING; return; }
  st=$(fm "$f" status)
  case "$st" in draft|ok) ;; *) line "$u" doc INVALID "status=${st:-absent}"; return ;; esac
  bad=""; stale=""
  for x in extraction spec plan tasks; do
    sf="docs/migration/$u/$x.md"
    [ -f "$sf" ] || continue
    case "$x" in extraction) xa='extraction|extração' ;; tasks) xa='tasks|tarefas' ;; plan) xa='plan|plano' ;; *) xa=$x ;; esac
    row=$(tr -d '\r' < "$f" | grep -E "^\|[[:space:]]*($xa)[[:space:]]*\|" | head -n 1)
    if [ -z "$row" ]; then bad="$bad row:$x-absent"; continue; fi
    rec=$(printf '%s\n' "$row" | awk -F '|' '{ v = $3; gsub(/[[:space:]]/, "", v); print v }')
    up_match "$rec" "$sf" || stale="$stale source:$x"
  done
  for af in "$ADR_DIR"/ADR-*.md; do
    [ -f "$af" ] || continue
    [ "$(fm "$af" unit)" = "$u" ] || continue
    aid=$(fm "$af" id)
    row=$(tr -d '\r' < "$f" | grep -E "^\|[[:space:]]*$aid[[:space:]]*\|" | head -n 1)
    if [ -z "$row" ]; then bad="$bad row:$aid-absent"; continue; fi
    rec=$(printf '%s\n' "$row" | awk -F '|' '{ v = $3; gsub(/[[:space:]]/, "", v); print v }')
    up_match "$rec" "$af" || stale="$stale source:$aid"
  done
  [ "$(fm "$f" scope_hash)" = "$(scope_hash "$u")" ] || stale="$stale scope_hash"
  pl=$(unit_platform "$u"); kd=$(unit_kind "$u")
  in_list "$pl" "$PLATFORMS" || bad="$bad platform-invalid"
  in_list "$kd" "$KINDS" || bad="$bad kind-invalid"
  bad="$bad$(platform_sections_bad "$f" "$pl" "$kd")"
  # A doc documents reviewed code: status ok needs the review OK first.
  if [ "$st" = ok ]; then
    rv=$(review_line "$u" | awk '{ print $3 }')
    [ "$rv" = OK ] || stale="$stale review-not-ok"
  fi
  if [ -n "$bad" ]; then line "$u" doc INVALID "$bad"; return; fi
  if [ -n "$stale" ]; then line "$u" doc STALE "$stale"; return; fi
  case "$st" in ok) rs=OK ;; draft) rs=DRAFT ;; esac
  line "$u" doc "$rs" "-"
}

# unit_report <unit> [pin state]: the seven stage lines, the deps line and the ready line. READY needs the
# four planning stages OK and the pin OK (a unit is never ready against a moved or missing snapshot).
unit_report() {
  u=$1; ps=${2:-$(pin_line | awk '{ print $2 }')}
  o_ex=$(check_artifact "$u" extract "docs/migration/$u/extraction.md")
  o_sp=$(check_artifact "$u" spec "docs/migration/$u/spec.md")
  o_pl=$(check_artifact "$u" plan "docs/migration/$u/plan.md")
  o_tk=$(check_artifact "$u" tasks "docs/migration/$u/tasks.md")
  printf '%s\n%s\n%s\n%s\n' "$o_ex" "$o_sp" "$o_pl" "$o_tk"
  build_line "$u"
  review_line "$u"
  doc_line "$u"
  deps_line "$u"
  ready=YES
  for r in "$o_ex" "$o_sp" "$o_pl" "$o_tk"; do
    printf '%s\n' "$r" | awk '{ exit ($3 == "OK" ? 0 : 1) }' || ready=NO
  done
  [ "$ps" = OK ] || ready=NO
  echo "$u ready $ready platform=$(unit_platform "$u") kind=$(unit_kind "$u")"
}

# toolkit_line: the toolkit version the project was set up with, against this script's version
toolkit_line() {
  pv=$(fm "$MIG" toolkit_version)
  if [ -z "$pv" ]; then echo "toolkit OUTDATED project=absent script=$TOOLKIT_VERSION"
  elif [ "$pv" = "$TOOLKIT_VERSION" ]; then echo "toolkit OK $TOOLKIT_VERSION"
  else echo "toolkit OUTDATED project=$pv script=$TOOLKIT_VERSION"; fi
}

# architecture_line: state of docs/migration/ARCHITECTURE.md. MISSING is normal before "/migrate architecture"
# and when the target keeps the source structure.
architecture_line() {
  f=docs/migration/ARCHITECTURE.md
  [ -f "$f" ] || { echo "architecture MISSING -"; return; }
  st=$(fm "$f" status)
  case "$st" in draft) s=DRAFT ;; ok) s=OK ;; blocked) s=BLOCKED ;; *) echo "architecture INVALID status=${st:-absent}"; return ;; esac
  [ "$(fm "$f" stage)" = architecture ] || { echo "architecture INVALID stage-key"; return; }
  case "$(fm "$f" target_architecture)" in same|new) ;; *) echo "architecture INVALID target_architecture"; return ;; esac
  um=$(fm "$f" upstream_migration)
  if [ -z "$um" ]; then echo "architecture INVALID upstream_migration-absent"; return; fi
  [ "$um" = "$(mhash)" ] || { echo "architecture STALE upstream_migration"; return; }
  echo "architecture $s -"
}

ids_report() {
  u=$1; bad=""
  for x in extraction spec plan tasks review; do
    f="docs/migration/$u/$x.md"
    [ -f "$f" ] && bad="$bad$(dup_ids "$f")"
  done
  ex="docs/migration/$u/extraction.md"; sp="docs/migration/$u/spec.md"; tk="docs/migration/$u/tasks.md"
  for id in $(ids_of "$ex" 'BR-[A-Z0-9-]+-[0-9]{3}'); do
    has_id "$sp" "$id" || bad="$bad no-spec-$id"
  done
  for id in $(ids_of "$sp" '(FR|TS)-[0-9]{3}'); do
    has_id "$tk" "$id" || bad="$bad no-task-$id"
  done
  if [ -n "$bad" ]; then echo "$u ids INVALID$bad"; else echo "$u ids OK -"; fi
}

do_cites() {
  [ -f "$1" ] || { echo "cites MISSING $1"; return; }
  n=$(tr -d '\r' < "$1" | grep -Eo "$CITE_ERE" | sort -u | wc -l | tr -d ' ')
  m=$(tr -d '\r' < "$1" | grep -Eo "$QUOTE_PAIR" | wc -l | tr -d ' ')
  bad=$(cites_bad "$1" | tr '\n' ' ')$(quotes_bad "$1" | tr '\n' ' ')
  if [ -z "$bad" ]; then echo "cites OK $n $1 quotes=$m"; else echo "cites INVALID $n $1 $bad quotes=$m"; fi
}

# do_show <unit> <stage> <id>...: the blocks of one artifact that the ids name, nothing else
do_show() {
  u=$1; s=$2; shift 2
  case "$s" in
    extract) s=extraction ;;
    extraction|spec|plan|tasks|review) ;;
    *) echo "show INVALID stage=$s"; return ;;
  esac
  f="docs/migration/$u/$s.md"
  [ -f "$f" ] || { echo "show MISSING $f"; return; }
  [ $# -ge 1 ] || { echo "show INVALID no-ids"; return; }
  for id in "$@"; do
    tr -d '\r' < "$f" | grep -qE "^### $id(:| |\$)" || echo "show MISSING-ID $id in $f"
  done
  show_blocks "$f" "$@"
}

# symbols_bad <file>: "symbol=<token>:<path>:not-in-cited-files" for each backticked identifier that sits on a
# line with a path:line @sha7 citation and appears in none of the files cited on that line (fixed-string match).
# Literals (true, false, null, none) and names under 3 characters are skipped. Last dotted segment is matched.
symbols_bad() {
  [ -f "$1" ] || return 0
  sroot=$(fm "$MIG" source_root); sroot=${sroot:-.}
  snap=$(fm "$MIG" source_snapshot)
  tr -d '\r' < "$1" | while IFS= read -r ln; do
    cites=$(printf '%s\n' "$ln" | grep -Eo "$CITE_ERE" | awk -F: '{ print $1 }' | sort -u)
    [ -n "$cites" ] || continue
    toks=$(printf '%s\n' "$ln" | grep -Eo '`[A-Za-z_][A-Za-z0-9_.]*(\(\))?`' | tr -d '`' | sed 's/()$//' | sort -u)
    for t in $toks; do
      name=${t##*.}
      [ "${#name}" -ge 3 ] || continue
      case "$name" in true|false|null|none|True|False|None|nil) continue ;; esac
      found=0
      for p in $cites; do
        f="$snap/$sroot/$p"
        if [ -f "$f" ] && grep -qF -- "$name" "$f"; then found=1; break; fi
      done
      [ "$found" -eq 1 ] || printf 'symbol=%s:%s:not-in-cited-files\n' "$t" "$(printf '%s\n' "$cites" | head -1)"
    done
  done | sort -u
}

do_symbols() {
  [ -f "$1" ] || { echo "symbols MISSING $1"; return; }
  bad=$(symbols_bad "$1" | tr '\n' ' ')
  if [ -z "$bad" ]; then echo "symbols OK $1"; else echo "symbols INVALID $1 $bad"; fi
}

# do_env: names of environment variables and configuration keys read by the source, with path:line.
# Heuristic (regex): confirm each name by opening the line before citing it. Values are never printed.
do_env() {
  sroot=$(fm "$MIG" source_root); sroot=${sroot:-.}
  snap=$(fm "$MIG" source_snapshot)
  root="$snap/$sroot"
  [ -d "$root" ] || { echo "env MISSING $root"; return; }
  q="[\"']?[A-Za-z_][A-Za-z0-9_-]*"
  out=$(cd "$root" && {
    grep -rnoEI --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=vendor \
      -e "(getenv|Getenv|GetEnvironmentVariable|System\.getenv|env::var|getProperty)\($q" \
      -e "environ\.get\($q" -e "(environ|ENV)\[$q" -e 'process\.env\.[A-Za-z_][A-Za-z0-9_]*' . \
    | sed -E 's/^\.\/(.*):([0-9]+):.*[(["'"'"'.]([A-Za-z_][A-Za-z0-9_-]*)$/env=\3 \1:\2/'
    grep -rnI --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=vendor --include='.env*' --include='*.env' \
      -E '^[[:space:]]*(export[[:space:]]+)?[A-Z][A-Z0-9_]*=' . \
    | sed -E 's/^\.\/(.*):([0-9]+):[[:space:]]*(export[[:space:]]+)?([A-Z][A-Z0-9_]*)=.*/env=\4 \1:\2/'
  } | sort -u)
  n=$(printf '%s' "$out" | grep -c '^env=')
  echo "env-inventory $n"
  [ -z "$out" ] || printf '%s\n' "$out"
}

# contract: SubagentStop hook of the migration agents. Reads the hook JSON on stdin. When the final message of a
# migration agent breaks the final message contract (migration-conduct section 12), the stop is blocked once with
# the reason; a stop that follows a block (stop_hook_active) is allowed, so the hook never loops.
do_contract() {
  input=$(cat)
  case "$input" in *'"stop_hook_active": true'*|*'"stop_hook_active":true'*) return 0 ;; esac
  agent=$(printf '%s' "$input" | sed -n 's/.*"agent_type" *: *"\([^"]*\)".*/\1/p' | head -n 1)
  case "$agent" in
    behavior-extractor|spec-writer|migration-planner|task-decomposer|implementer|parity-reviewer|doc-writer) ;;
    *) return 0 ;;
  esac
  msg=$(printf '%s' "$input" | sed -n 's/.*"last_assistant_message" *: *"\(.*\)"[,}].*/\1/p' | head -n 1)
  probs=""
  for k in 'Result:' 'Checks:' 'Skills:' 'NEEDS:'; do
    case "$msg" in *"$k"*) ;; *) probs="$probs missing-$k" ;; esac
  done
  # Lines of the JSON-escaped message: one plus the count of literal "\n" sequences (no GNU sed needed).
  nl=$(printf '%s' "$msg" | awk '{ n += gsub(/\\n/, "") } END { print n + 1 }')
  [ "$nl" -gt 12 ] && probs="$probs more-than-12-lines"
  [ -z "$probs" ] && return 0
  printf '{"decision": "block", "reason": "Final message breaks the migration-conduct contract:%s. Rewrite it in at most 12 lines, in order: Result, Written, Checks, Skills, Open (optional), Deviation (optional), NEEDS. Keys stay in English; no preamble, no recap."}\n' "$probs"
}

# preflight: the runtimes and images a unit needs on this machine, one line per item. Versions are read from
# files of the source snapshot and from MIGRATION.md; nothing is installed or run. A failing item that the
# user waived in MIGRATION.md ("- waived: <item> by user <date>") prints WAIVED instead.
waived() { tr -d '\r' < "$MIG" | grep -qE "^- waived: $1( |\$)"; }

# pf <item> <OK|MISSING|UNKNOWN> <detail>
pf() {
  if [ "$2" != OK ] && waived "$1"; then echo "preflight $1 WAIVED $3"; else echo "preflight $1 $2 $3"; fi
}

docker_ok() { command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; }

# image_check <image>: the image is in the local docker cache
image_check() {
  if docker_ok && docker image inspect "$1" >/dev/null 2>&1; then pf "image:$1" OK "in local cache"
  else pf "image:$1" MISSING "not in local cache, or docker unavailable"; fi
}

# first_line <file>: first line, CR removed, empty when the file is absent
first_line() { [ -f "$1" ] && tr -d '\r' < "$1" | head -n 1; }

do_preflight() {
  sroot=$(fm "$MIG" source_root); sroot=${sroot:-.}
  snap=$(fm "$MIG" source_snapshot)
  root="$snap/$sroot"
  if [ -z "$snap" ] || [ ! -d "$root" ]; then pf source-root MISSING "$root"; return; fi

  sv=$(source_runtime "$root")
  if [ -n "$sv" ]; then pf source-runtime OK "$sv"
  else pf source-runtime UNKNOWN "no runtime manifest with a version under $root (see the language skill, or generic-language)"; fi

  if docker_ok; then pf docker OK "daemon answers"; else pf docker MISSING "docker CLI or daemon not reachable"; fi

  for df in "$root"/Dockerfile "$root"/*.Dockerfile; do
    [ -f "$df" ] || continue
    # Every FROM, skipping flags such as --platform=... and build-stage names.
    tr -d '\r' < "$df" | awk '
      toupper($1) == "FROM" {
        for (i = 2; i <= NF; i++) if ($i !~ /^--/) { img = $i; break }
        if (img != "" && img != "scratch" && !(img in stage)) print img
        if (toupper($(i + 1)) == "AS") stage[$(i + 2)] = 1
        img = ""
      }' | sort -u | while IFS= read -r img; do image_check "$img"; done
  done
  for cf in "$root"/docker-compose*.yml "$root"/docker-compose*.yaml "$root"/compose*.yml "$root"/compose*.yaml; do
    [ -f "$cf" ] || continue
    tr -d '\r' < "$cf" | awk '/^[ \t]*image:[ \t]*/ { sub(/^[ \t]*image:[ \t]*/, ""); sub(/[ \t#].*$/, ""); gsub(/["\047]/, ""); if ($0 != "") print }' \
      | sort -u | while IFS= read -r img; do image_check "$img"; done
  done

  tl=$(fm "$MIG" target_language); tv=$(fm "$MIG" target_version)
  case "$tl" in
    python|py) tc="python$tv python3 python" ;;
    nodejs|node|typescript|ts|javascript|js) tc="node" ;;
    golang|go) tc="go" ;;
    java|kotlin) tc="java" ;;
    dotnet|csharp|c#|.net) tc="dotnet" ;;
    rust) tc="rustc" ;;
    flutter|dart) tc="dart flutter" ;;
    swift) tc="swift" ;;
    php) tc="php" ;;
    ruby) tc="ruby" ;;
    elixir) tc="elixir" ;;
    *) tc="" ;;
  esac
  if [ -z "$tc" ]; then pf target-runtime UNKNOWN "target_language=${tl:-absent} has no version probe"
  elif [ -z "$tv" ]; then pf target-runtime UNKNOWN "target_version absent in MIGRATION.md"
  else
    found=""
    for c in $tc; do
      command -v "$c" >/dev/null 2>&1 || continue
      case "$c" in
        go) out=$(go version 2>&1) ;;
        java) out=$(java -version 2>&1 | head -n 1) ;;
        elixir) out=$(elixir --version 2>&1 | tail -n 1) ;;
        *) out=$("$c" --version 2>&1 | head -n 1) ;;
      esac
      version_in "$tv" "$out" && { found="$c: $out"; break; }
    done
    if [ -n "$found" ]; then pf target-runtime OK "$found"
    else pf target-runtime MISSING "target_version $tv not found (tried: $tc)"; fi
  fi
}

# version_in <version> <text>: the text holds the version as a whole dotted prefix ("3.12" matches "3.12.4" but
# not "13.12" or "3.120").
version_in() {
  printf '%s\n' "$2" | awk -v v="$1" '
    {
      s = $0
      while ((i = index(s, v)) > 0) {
        before = (i == 1) ? "" : substr(s, i - 1, 1)
        after = substr(s, i + length(v), 1)
        if (before !~ /[0-9.]/ && (after == "" || after !~ /[0-9]/)) { f = 1; exit }
        s = substr(s, i + 1)
      }
    }
    END { exit !f }'
}

# source_runtime <root>: "<language> <version> <file>" read from the first runtime manifest that pins a version
source_runtime() {
  r=$1
  if [ -f "$r/go.mod" ]; then
    v=$(tr -d '\r' < "$r/go.mod" | awk '/^go [0-9]/ { print $2; exit }'); [ -n "$v" ] && { echo "go $v go.mod"; return; }
  fi
  v=$(first_line "$r/.python-version"); [ -n "$v" ] && { echo "python $v .python-version"; return; }
  if [ -f "$r/pyproject.toml" ]; then
    v=$(tr -d '\r' < "$r/pyproject.toml" | awk -F '"' '/^requires-python *=/ { s = $2; gsub(/[^0-9.]/, " ", s); split(s, a, " "); print a[1]; exit }')
    [ -n "$v" ] && { echo "python $v pyproject.toml"; return; }
  fi
  v=$(first_line "$r/.nvmrc"); [ -n "$v" ] && { echo "nodejs $v .nvmrc"; return; }
  v=$(first_line "$r/.node-version"); [ -n "$v" ] && { echo "nodejs $v .node-version"; return; }
  if [ -f "$r/pom.xml" ]; then
    v=$(tr -d '\r' < "$r/pom.xml" | awk '
      match($0, /<(maven\.compiler\.release|maven\.compiler\.source|java\.version|release)>[^<]+</) {
        s = substr($0, RSTART, RLENGTH); sub(/^<[^>]+>/, "", s); sub(/<$/, "", s); print s; exit }')
    [ -n "$v" ] && { echo "java $v pom.xml"; return; }
  fi
  for g in "$r/build.gradle" "$r/build.gradle.kts"; do
    [ -f "$g" ] || continue
    v=$(tr -d '\r' < "$g" | awk '
      /languageVersion/ && match($0, /[0-9]+/) { print substr($0, RSTART, RLENGTH); exit }
      /sourceCompatibility/ && match($0, /[0-9]+(\.[0-9]+)?/) { print substr($0, RSTART, RLENGTH); exit }')
    [ -n "$v" ] && { echo "java $v $(basename "$g")"; return; }
  done
  if [ -f "$r/global.json" ]; then
    v=$(tr -d '\r' < "$r/global.json" | awk -F '"' '/"version"/ { print $4; exit }')
    [ -n "$v" ] && { echo "dotnet $v global.json"; return; }
  fi
  for c in "$r"/*.csproj; do
    [ -f "$c" ] || continue
    v=$(tr -d '\r' < "$c" | awk 'match($0, /<TargetFrameworks?>[^<]+</) { s = substr($0, RSTART, RLENGTH); sub(/^<[^>]+>/, "", s); sub(/<$/, "", s); print s; exit }')
    [ -n "$v" ] && { echo "dotnet $v $(basename "$c")"; return; }
  done
  for f in "$r/rust-toolchain.toml" "$r/rust-toolchain"; do
    [ -f "$f" ] || continue
    v=$(tr -d '\r' < "$f" | awk -F '"' '/channel/ { print $2; exit } NF == 1 && !/=/ && $0 != "" { print $0; exit }')
    [ -n "$v" ] && { echo "rust $v $(basename "$f")"; return; }
  done
  if [ -f "$r/Cargo.toml" ]; then
    v=$(tr -d '\r' < "$r/Cargo.toml" | awk -F '"' '/^rust-version *=/ { print $2; exit }')
    [ -n "$v" ] && { echo "rust $v Cargo.toml"; return; }
  fi
  if [ -f "$r/pubspec.yaml" ]; then
    v=$(tr -d '\r' < "$r/pubspec.yaml" | awk '/^[ \t]+(sdk|flutter):/ { s = $0; sub(/^[^:]*:[ \t]*/, "", s); gsub(/["\047^>=< ]/, " ", s); split(s, a, " "); if (a[1] ~ /^[0-9]/) { print a[1]; exit } }')
    [ -n "$v" ] && { echo "dart $v pubspec.yaml"; return; }
  fi
  if [ -f "$r/composer.json" ]; then
    v=$(tr -d '\r' < "$r/composer.json" | awk -F '"' '$2 == "php" { s = $4; gsub(/[^0-9.]/, " ", s); split(s, a, " "); print a[1]; exit }')
    [ -n "$v" ] && { echo "php $v composer.json"; return; }
  fi
  v=$(first_line "$r/.ruby-version"); [ -n "$v" ] && { echo "ruby $v .ruby-version"; return; }
  if [ -f "$r/Gemfile" ]; then
    v=$(tr -d '\r' < "$r/Gemfile" | awk -F "[\"']" '/^ruby / { print $2; exit }')
    [ -n "$v" ] && { echo "ruby $v Gemfile"; return; }
  fi
  if [ -f "$r/mix.exs" ]; then
    v=$(tr -d '\r' < "$r/mix.exs" | awk -F '"' '/elixir:/ { s = $2; gsub(/[^0-9.]/, " ", s); split(s, a, " "); print a[1]; exit }')
    [ -n "$v" ] && { echo "elixir $v mix.exs"; return; }
  fi
  if [ -f "$r/Package.swift" ]; then
    v=$(tr -d '\r' < "$r/Package.swift" | awk 'match($0, /swift-tools-version:[ ]*[0-9.]+/) { s = substr($0, RSTART, RLENGTH); sub(/.*:[ ]*/, "", s); print s; exit }')
    [ -n "$v" ] && { echo "swift $v Package.swift"; return; }
  fi
  if [ -f "$r/.tool-versions" ]; then
    v=$(tr -d '\r' < "$r/.tool-versions" | awk 'NF >= 2 && $1 !~ /^#/ { print $1 " " $2 " .tool-versions"; exit }')
    [ -n "$v" ] && { echo "$v"; return; }
  fi
  return 0
}

# tsv_counts <unit>: tasks_done, tasks_withdrawn, tasks_open, tasks_total (withdrawn excluded), round,
# open_findings, fr, ts, br, tab separated
tsv_counts() {
  u=$1; d="docs/migration/$u"
  tc=$(tasks_tsv "$d/tasks.md" | awk -F '\t' '
    NF == 0 { next }
    $2 == "withdrawn" { w++; next }
    { n++ }
    $2 == "done" { dn++ }
    $2 != "done" { o++ }
    END { printf "%d\t%d\t%d\t%d", dn, w, o, n }')
  [ -n "$tc" ] || tc=$(printf '0\t0\t0\t0')
  rd=-; of=0
  if [ -f "$d/review.md" ]; then
    rd=$(fm "$d/review.md" round); rd=${rd:--}
    of=$(tr -d '\r' < "$d/review.md" | awk '/^### RV-/ { rv = 1 } rv && /^status:/ && $2 == "open" { n++ } END { print n + 0 }')
  fi
  fr=$(ids_of "$d/spec.md" 'FR-[0-9]{3}' | sort -u | wc -l | tr -d ' ')
  ts=$(ids_of "$d/spec.md" 'TS-[0-9]{3}' | sort -u | wc -l | tr -d ' ')
  br=$(ids_of "$d/extraction.md" 'BR-[A-Z0-9-]+-[0-9]{3}' | sort -u | wc -l | tr -d ' ')
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$tc" "$rd" "$of" "$fr" "$ts" "$br"
}

# do_dashboard: versioned, tab-separated summary for the migrate-dashboard mod. Values are machine keys (English).
#   dashboard <format>
#   project pin=... sha7=... deadline=... days=... overdue=0|1 toolkit=... architecture=...
#   unit <id> name=... method=... platform=... kind=... E= S= P= T= B= R= D= tasks_done= tasks_withdrawn= tasks_open=
#        tasks_total= round= open_findings= fr= ts= br= deps= ready= health=ready|progress|blocked|attention
#   end units=<n>
do_dashboard() {
  printf 'dashboard\t%s\t%s\n' "$DASHBOARD_FORMAT" "$TOOLKIT_VERSION"
  if [ ! -f "$MIG" ]; then printf 'project\tMISSING\n'; printf 'end\tunits=0\n'; return; fi
  pl=$(pin_line); ps=$(printf '%s' "$pl" | awk '{ print $2 }')
  s7=-; [ "$ps" = OK ] && s7=$(printf '%s' "$pl" | awk '{ print $3 }')
  [ "$ps" = INVALID ] && s7=$(sha7 "$(fm "$MIG" source_sha)")
  dl=$(deadline_line); dd=$(printf '%s' "$dl" | awk '{ print $2 }')
  dy=$(printf '%s' "$dl" | awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^days=/) { sub(/^days=/, "", $i); print $i } }')
  od=0; case "$dl" in *OVERDUE*) od=1 ;; esac
  [ "$dd" = INVALID ] && { dd=INVALID; dy=-; }
  ar=$(architecture_line | awk '{ print $2 }')
  tv=$(fm "$MIG" toolkit_version)
  printf 'project\tpin=%s\tsha7=%s\tdeadline=%s\tdays=%s\toverdue=%s\ttoolkit=%s\tarchitecture=%s\n' \
    "$ps" "$s7" "$dd" "${dy:--}" "$od" "${tv:-absent}" "$ar"
  n=0
  for u in $(units); do
    n=$((n + 1))
    rep=$(unit_report "$u" "$ps")
    st() { printf '%s\n' "$rep" | awk -v s="$1" '$2 == s { print $3; exit }'; }
    E=$(st extract); S=$(st spec); P=$(st plan); T=$(st tasks); B=$(st build); R=$(st review); D=$(st doc)
    dp=$(printf '%s\n' "$rep" | awk '$2 == "deps" { print $3; exit }')
    rdy=$(printf '%s\n' "$rep" | awk '$2 == "ready" { print $3; exit }')
    m=-; nm=$u
    case "$u" in
      get-*|post-*|put-*|patch-*|delete-*|head-*|options-*)
        if [ "$(unit_platform "$u")" = backend ]; then
          m=$(printf '%s' "${u%%-*}" | tr 'a-z' 'A-Z'); nm=${u#*-}
        fi ;;
    esac
    all="$E $S $P $T $B $R $D"
    if [ "$all" = "OK OK OK OK OK OK OK" ]; then h=ready
    else
      case " $all " in
        *" BLOCKED "*) h=blocked ;;
        *" INVALID "*|*" STALE "*) h=attention ;;
        *) h=progress ;;
      esac
      [ "$dp" = CYCLE ] && h=blocked
      [ "$h" = progress ] && [ "$od" = 1 ] && h=attention
    fi
    printf 'unit\t%s\tname=%s\tmethod=%s\tplatform=%s\tkind=%s\tE=%s\tS=%s\tP=%s\tT=%s\tB=%s\tR=%s\tD=%s\t' \
      "$u" "$nm" "$m" "$(unit_platform "$u")" "$(unit_kind "$u")" "$E" "$S" "$P" "$T" "$B" "$R" "$D"
    tsv_counts "$u" | awk -F '\t' -v dp="$dp" -v rdy="$rdy" -v h="$h" '{
      printf "tasks_done=%s\ttasks_withdrawn=%s\ttasks_open=%s\ttasks_total=%s\tround=%s\topen_findings=%s\tfr=%s\tts=%s\tbr=%s\tdeps=%s\tready=%s\thealth=%s\n",
        $1, $2, $3, $4, $5, $6, $7, $8, $9, dp, rdy, h }'
  done
  printf 'end\tunits=%s\n' "$n"
}

# do_upgrade: after a toolkit upgrade, what each unit must redo under the current rules. One line per finding:
#   upgrade <unit|project> <stage> <dispatch|edit|none> <reason>
# and a last line "upgrade DONE <n> items" (n = 0 when nothing is left). Read-only: it changes no file.
do_upgrade() {
  if [ ! -f "$MIG" ]; then echo "project MISSING $MIG"; return; fi
  n=0
  emit() { n=$((n + 1)); echo "upgrade $1 $2 $3 $4"; }
  tl=$(toolkit_line)
  case "$tl" in *OUTDATED*) emit project migration edit "set toolkit_version: $TOOLKIT_VERSION in MIGRATION.md after the items below are done" ;; esac
  [ -n "$(fm "$MIG" limit_dispatch)" ] || emit project migration edit "add limit_dispatch to MIGRATION.md"
  pl=$(fm "$MIG" unit_platform)
  [ -z "$pl" ] || in_list "$pl" "$PLATFORMS" || emit project migration edit "unit_platform=$pl is not one of: $PLATFORMS"
  if [ -f docs/migration/ARCHITECTURE.md ]; then
    case "$(architecture_line)" in
      *STALE*) emit project architecture dispatch "upstream_migration now uses check.sh hash-migration: re-stamp with migration-planner (architecture mode)" ;;
    esac
  fi
  ps=$(pin_line | awk '{ print $2 }')
  for u in $(units); do
    rep=$(unit_report "$u" "$ps")
    printf '%s\n' "$rep" | while IFS= read -r ln; do
      set -- $ln
      [ "$#" -ge 3 ] || continue
      stg=$2; sta=$3; shift 3; det="$*"
      case "$stg:$sta" in
        deps:CYCLE) echo "upgrade $u deps edit break the dependency cycle in the Backlog: $det" ;;
        deps:UNKNOWN) echo "upgrade $u deps edit add the missing units to the Backlog or fix depends: $det" ;;
        review:INVALID) echo "upgrade $u review dispatch parity-reviewer: $det" ;;
        doc:INVALID) echo "upgrade $u doc dispatch doc-writer: $det" ;;
        doc:STALE|review:STALE) echo "upgrade $u $stg dispatch re-run after the code changed: $det" ;;
        extract:INVALID|spec:INVALID|plan:INVALID|tasks:INVALID)
          echo "upgrade $u $stg dispatch $(stage_owner "$stg"): $det" ;;
        extract:STALE|spec:STALE|plan:STALE|tasks:STALE)
          echo "upgrade $u $stg dispatch $(stage_owner "$stg") (re-stamp the upstream hash): $det" ;;
      esac
    done
    in_list "$(unit_platform "$u")" "$PLATFORMS" || echo "upgrade $u backlog edit platform $(unit_platform "$u") is not one of: $PLATFORMS"
    in_list "$(unit_kind "$u")" "$KINDS" || echo "upgrade $u backlog edit kind $(unit_kind "$u") is not one of: $KINDS"
  done > "${TMPDIR:-/tmp}/check-upgrade.$$"
  m=$(wc -l < "${TMPDIR:-/tmp}/check-upgrade.$$" | tr -d ' ')
  cat "${TMPDIR:-/tmp}/check-upgrade.$$"; rm -f "${TMPDIR:-/tmp}/check-upgrade.$$"
  echo "upgrade DONE $((n + m)) items"
}

stage_owner() {
  case "$1" in
    extract) echo behavior-extractor ;; spec) echo spec-writer ;; plan) echo migration-planner ;;
    tasks) echo task-decomposer ;; build) echo implementer ;; review) echo parity-reviewer ;; doc) echo doc-writer ;;
  esac
}

USAGE='usage: sh check.sh status [unit] | dashboard | upgrade | pin | deadline | preflight | probes <unit> | cites <file> | symbols <file> | env | ids [unit] | adr [unit] | hash <file> | hash-full <file> | hash-migration | show <unit> <stage> <id>... | scope <unit> | contract | version'

usage() {
  echo "$USAGE" >&2
  exit 2
}

[ $# -ge 1 ] || usage
cmd=$1; shift
case "$cmd" in
  help|-h|--help)
    echo "$USAGE"
    exit 0 ;;
  version|--version) echo "check.sh $TOOLKIT_VERSION dashboard=$DASHBOARD_FORMAT" ;;
  status)
    if [ ! -f "$MIG" ]; then echo "project MISSING $MIG"; exit 0; fi
    toolkit_line
    pl=$(pin_line); echo "$pl"; ps=$(printf '%s' "$pl" | awk '{ print $2 }')
    deadline_line
    architecture_line
    if [ $# -ge 1 ]; then
      valid_unit "$1" || { echo "unit INVALID $1"; exit 0; }
      unit_report "$1" "$ps"
    else
      us=$(units)
      [ -n "$us" ] || { echo "units NONE"; exit 0; }
      for u in $us; do unit_report "$u" "$ps"; done
    fi ;;
  dashboard) do_dashboard ;;
  upgrade) do_upgrade ;;
  hash-migration) if [ -f "$MIG" ]; then mhash; else echo "hash MISSING $MIG" >&2; exit 1; fi ;;
  pin) pin_line ;;
  deadline) deadline_line ;;
  cites) [ $# -eq 1 ] || usage; do_cites "$1" ;;
  symbols) [ $# -eq 1 ] || usage; do_symbols "$1" ;;
  env) do_env ;;
  ids)
    if [ $# -ge 1 ]; then
      valid_unit "$1" || { echo "unit INVALID $1"; exit 0; }
      ids_report "$1"
    else
      for u in $(units); do ids_report "$u"; done
    fi ;;
  adr) adr_cmd "$@" ;;
  hash) [ $# -eq 1 ] || usage; if [ -f "$1" ]; then chash "$1"; else echo "hash MISSING $1" >&2; exit 1; fi ;;
  hash-full) [ $# -eq 1 ] || usage; if [ -f "$1" ]; then bhash "$1"; else echo "hash MISSING $1" >&2; exit 1; fi ;;
  show)
    [ $# -ge 3 ] || usage
    valid_unit "$1" || { echo "unit INVALID $1"; exit 0; }
    do_show "$@" ;;
  preflight) do_preflight ;;
  contract) do_contract ;;
  probes)
    [ $# -eq 1 ] || usage
    valid_unit "$1" || { echo "unit INVALID $1"; exit 0; }
    do_probes "$1" ;;
  scope)
    [ $# -eq 1 ] || usage
    valid_unit "$1" || { echo "unit INVALID $1"; exit 0; }
    scope_hash "$1" ;;
  *) usage ;;
esac
exit 0
