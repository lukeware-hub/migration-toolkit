#!/bin/sh
# Runs the format gate, the vocabulary linter, the consistency and rules checks, and the check.sh suites. Usage: sh .claude/tests/run-tests.sh
# Every shell suite asserts its own results and sets the exit status. Needs: sh, git, awk, cksum, and
# Python 3 with PyYAML for the gates (python3 or python on the PATH).
HERE=$(cd "$(dirname "$0")" && pwd)
CLAUDE_DIR="$HERE/.."
CHK="$CLAUDE_DIR/skills/migrate/scripts/check.sh"
TMP=$(mktemp -d)
rc=0
PY=$(command -v python3 || command -v python) || { echo "run-tests: python3 not found" >&2; exit 2; }
# The Windows Store alias "python3" prints a hint and fails; fall back to python.
"$PY" -c 'import sys' >/dev/null 2>&1 || PY=$(command -v python)
"$PY" -I "$HERE/gate_format.py" "$CLAUDE_DIR" || rc=1
"$PY" -I "$HERE/lint_vocab.py" "$CLAUDE_DIR" || rc=1
"$PY" -I "$HERE/check_consistency.py" "$CLAUDE_DIR" || rc=1
"$PY" -I "$HERE/check_rules.py" "$CLAUDE_DIR" || rc=1
sh "$HERE/test-adr.sh" "$TMP" "$CHK" || rc=1
sh "$HERE/test-deadline.sh" "$TMP" "$CHK" || rc=1
sh "$HERE/test-symbols.sh" "$TMP" "$CHK" || rc=1
sh "$HERE/test-contract.sh" "$TMP" "$CHK" || rc=1
sh "$HERE/test-check.sh" "$TMP" "$CHK" || rc=1
sh "$HERE/test-rules.sh" "$TMP" "$CHK" || rc=1
echo "run-tests exit=$rc outputs=$TMP"
exit $rc
