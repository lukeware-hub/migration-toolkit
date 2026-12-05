#!/bin/sh
# install.sh: installs the Migration-Toolkit into a project and, optionally, the migrate-dashboard mod.
#
#   sh install.sh [--target <dir>] [--with-dashboard | --dashboard-only] [--ref <tag|branch>] [--dry-run] [--force]
#
# Run it from a clone of https://github.com/lukeware-hub/mod-migration-toolkit, or straight from GitHub:
#
#   curl -fsSL https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.sh | sh -s -- --target .
#
# What it does in <dir> (the project that will receive the migrated code; default: the current folder):
#   - copies .claude/agents, .claude/skills and .claude/docs of the toolkit (toolkit files are replaced; other
#     files in those folders are left alone);
#   - writes the toolkit instructions to .claude/migration-toolkit.md and makes .claude/CLAUDE.md import them
#     (an existing CLAUDE.md is kept: one "@migration-toolkit.md" line is added);
#   - creates .claude/settings.json with the toolkit hooks, or merges them into an existing one (with python3 or
#     node; without either it prints the block to paste, unless --force replaces the file);
#   - adds .claude/memory/ and .claude/settings.local.json to .gitignore;
#   - records the version in .claude/migration-toolkit.version.
# With --with-dashboard (or --dashboard-only) it also runs:
#   claude plugin marketplace add lukeware-hub/mod-migration-toolkit
#   claude plugin install mod-migrate-dashboard@mod-migration-toolkit
#
# Exit status: 0 installed (or dry run), 1 a step failed, 2 misuse or a missing requirement.

set -u

REPO_URL=https://github.com/lukeware-hub/mod-migration-toolkit.git
MARKETPLACE=lukeware-hub/mod-migration-toolkit
TARGET=.
REF=
DRY=0
FORCE=0
TOOLKIT=1
DASH=0

say() { printf '%s\n' "$*"; }
die() { printf 'install: %s\n' "$*" >&2; exit "${2:-1}"; }
run() { if [ "$DRY" = 1 ]; then say "dry-run: $*"; else "$@"; fi; }

usage() {
  sed -n '2,24p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target) [ $# -ge 2 ] || usage; TARGET=$2; shift 2 ;;
    --target=*) TARGET=${1#*=}; shift ;;
    --ref) [ $# -ge 2 ] || usage; REF=$2; shift 2 ;;
    --ref=*) REF=${1#*=}; shift ;;
    --with-dashboard) DASH=1; shift ;;
    --dashboard-only) DASH=1; TOOLKIT=0; shift ;;
    --dry-run) DRY=1; shift ;;
    --force) FORCE=1; shift ;;
    -h|--help) usage ;;
    *) printf 'install: unknown option %s\n' "$1" >&2; usage ;;
  esac
done

command -v git >/dev/null 2>&1 || die "git is required (on Windows, install Git for Windows: it brings Git Bash)" 2

# --- dashboard ---------------------------------------------------------------------------------------------------
install_dashboard() {
  if ! command -v claude >/dev/null 2>&1; then
    say "migrate-dashboard: the claude CLI is not on the PATH. In a Claude Code session, type:"
    say "  /plugin install mod-migrate-dashboard --marketplace $MARKETPLACE"
    return 0
  fi
  if claude plugin list 2>/dev/null | grep -q 'mod-migrate-dashboard'; then
    say "migrate-dashboard: already installed; updating"
    run claude plugin marketplace update mod-migration-toolkit || true
    run claude plugin update mod-migrate-dashboard@mod-migration-toolkit || return 1
  else
    run claude plugin marketplace add "$MARKETPLACE" || return 1
    run claude plugin install mod-migrate-dashboard@mod-migration-toolkit || return 1
  fi
  say "migrate-dashboard: installed. Start a new Claude Code session in the project to see the pane."
}

if [ "$TOOLKIT" = 0 ]; then
  install_dashboard || die "migrate-dashboard install failed"
  exit 0
fi

[ -d "$TARGET" ] || die "target folder not found: $TARGET" 2
TARGET=$(cd "$TARGET" && pwd)

# --- source: this clone, or a fresh shallow clone ----------------------------------------------------------------
HERE=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
CLEAN=
if [ -n "$HERE" ] && [ -f "$HERE/.claude/skills/migrate/scripts/check.sh" ] && [ -z "$REF" ]; then
  SRC=$HERE
else
  CLEAN=$(mktemp -d) || die "mktemp failed"
  trap 'rm -rf "$CLEAN"' EXIT INT TERM
  say "Downloading the toolkit ($REPO_URL${REF:+ at $REF})"
  if [ -n "$REF" ]; then
    git -c core.autocrlf=false clone -q --depth 1 --branch "$REF" "$REPO_URL" "$CLEAN/src" || die "git clone failed"
  else
    git -c core.autocrlf=false clone -q --depth 1 "$REPO_URL" "$CLEAN/src" || die "git clone failed"
  fi
  SRC=$CLEAN/src
fi
[ "$SRC" = "$TARGET" ] && die "the target is the toolkit repository itself; pass --target <your project>" 2

VERSION=$(awk -F= '/^TOOLKIT_VERSION=/ { print $2; exit }' "$SRC/.claude/skills/migrate/scripts/check.sh")
say "Migration-Toolkit $VERSION -> $TARGET"

# --- copy the toolkit folders ------------------------------------------------------------------------------------
copy_dir() { # <relative dir>
  [ -d "$SRC/$1" ] || return 0
  run mkdir -p "$TARGET/$1"
  if [ "$DRY" = 1 ]; then say "dry-run: copy $1/"; return 0; fi
  (cd "$SRC/$1" && tar -cf - .) | (cd "$TARGET/$1" && tar -xf -) || die "copy of $1 failed"
}
copy_dir .claude/agents
copy_dir .claude/skills
copy_dir .claude/docs

# --- instructions: .claude/migration-toolkit.md imported by .claude/CLAUDE.md -----------------------------------
run cp "$SRC/.claude/CLAUDE.md" "$TARGET/.claude/migration-toolkit.md"
CM="$TARGET/.claude/CLAUDE.md"
if [ ! -f "$CM" ]; then
  if [ "$DRY" = 1 ]; then say "dry-run: create .claude/CLAUDE.md importing migration-toolkit.md"
  else printf '# Project instructions\n\n@migration-toolkit.md\n' > "$CM"; fi
elif ! grep -qx '@migration-toolkit.md' "$CM"; then
  if [ "$DRY" = 1 ]; then say "dry-run: add @migration-toolkit.md to .claude/CLAUDE.md"
  else printf '\n@migration-toolkit.md\n' >> "$CM"; fi
fi

# --- settings.json: hooks and permissions -----------------------------------------------------------------------
SS="$SRC/.claude/settings.json"
TS="$TARGET/.claude/settings.json"
if [ ! -f "$TS" ] || [ "$FORCE" = 1 ]; then
  run cp "$SS" "$TS"
else
  MERGE='
import json, sys
src, dst = sys.argv[1], sys.argv[2]
a = json.load(open(src, encoding="utf-8")); b = json.load(open(dst, encoding="utf-8"))
for ev, groups in a.get("hooks", {}).items():
    cur = b.setdefault("hooks", {}).setdefault(ev, [])
    cmds = {h.get("command") for g in cur for h in g.get("hooks", [])}
    for g in groups:
        if not any(h.get("command") in cmds for h in g.get("hooks", [])):
            cur.append(g)
allow = b.setdefault("permissions", {}).setdefault("allow", [])
for p in a.get("permissions", {}).get("allow", []):
    if p not in allow:
        allow.append(p)
json.dump(b, open(dst, "w", encoding="utf-8"), indent=2)
open(dst, "a", encoding="utf-8").write("\n")
'
  NODE_MERGE='
const fs = require("fs"); const [src, dst] = process.argv.slice(1);
const a = JSON.parse(fs.readFileSync(src, "utf8")), b = JSON.parse(fs.readFileSync(dst, "utf8"));
b.hooks = b.hooks || {};
for (const [ev, groups] of Object.entries(a.hooks || {})) {
  const cur = (b.hooks[ev] = b.hooks[ev] || []);
  const cmds = new Set(cur.flatMap(g => (g.hooks || []).map(h => h.command)));
  for (const g of groups) if (!(g.hooks || []).some(h => cmds.has(h.command))) cur.push(g);
}
b.permissions = b.permissions || {}; const allow = (b.permissions.allow = b.permissions.allow || []);
for (const p of (a.permissions || {}).allow || []) if (!allow.includes(p)) allow.push(p);
fs.writeFileSync(dst, JSON.stringify(b, null, 2) + "\n");
'
  PY=
  for c in python3 python; do
    if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import json' >/dev/null 2>&1; then PY=$c; break; fi
  done
  if [ "$DRY" = 1 ] && { [ -n "$PY" ] || command -v node >/dev/null 2>&1; }; then
    say "dry-run: merge the toolkit hooks and permissions into .claude/settings.json"
  elif [ -n "$PY" ]; then "$PY" -c "$MERGE" "$SS" "$TS" || die "settings.json merge failed (python)"
  elif command -v node >/dev/null 2>&1; then node -e "$NODE_MERGE" "$SS" "$TS" || die "settings.json merge failed (node)"
  else
    say "settings.json exists and neither python3 nor node is available to merge it."
    say "Add the hooks and permissions of this block to $TS (or rerun with --force to replace the file):"
    cat "$SS"
  fi
fi

# --- .gitignore -----------------------------------------------------------------------------------------------------
GI="$TARGET/.gitignore"
for line in '.claude/memory/' '.claude/settings.local.json'; do
  if [ ! -f "$GI" ] || ! grep -qxF "$line" "$GI"; then
    if [ "$DRY" = 1 ]; then say "dry-run: add $line to .gitignore"; else printf '%s\n' "$line" >> "$GI"; fi
  fi
done

if [ "$DRY" = 1 ]; then say "dry-run: write .claude/migration-toolkit.version ($VERSION)"
else printf '%s\n' "$VERSION" > "$TARGET/.claude/migration-toolkit.version"; fi

# --- check ----------------------------------------------------------------------------------------------------------
if [ "$DRY" = 0 ]; then
  (cd "$TARGET" && sh .claude/skills/migrate/scripts/check.sh version) || die "check.sh does not run in $TARGET"
fi

if [ "$DASH" = 1 ]; then install_dashboard || die "migrate-dashboard install failed"; fi

say ""
say "Done. Next steps:"
say "  1. Open the project in Claude Code: cd \"$TARGET\" && claude"
say "  2. Type /migrate init and answer what it asks (source repository, tag, units)."
say "  3. Type /migrate status, or /migrate-dashboard when the mod is installed."
if [ -f "$TARGET/docs/migration/MIGRATION.md" ]; then
  say "  This project already has a migration: run /migrate upgrade to bring it to the rules of $VERSION."
fi
exit 0
