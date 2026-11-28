#!/usr/bin/env bash
# Runs every headless test. Exits non-zero if any fails.
#   tests/run_all.sh
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

"$GODOT" --headless --import >/dev/null 2>&1 || true
status=0
run() {
  local name="$1"; shift
  if "$GODOT" --headless "$@" > "/tmp/octo_test_$name.log" 2>&1; then
    echo "PASS  $name  ($(grep -E '^FAILURES' "/tmp/octo_test_$name.log" || true))"
  else
    echo "FAIL  $name  (log: /tmp/octo_test_$name.log)"
    grep -E "FAIL|SCRIPT ERROR" "/tmp/octo_test_$name.log" | head -20
    status=1
  fi
}
run rules --script res://tests/test_rules.gd
run i18n  --script res://tests/test_i18n.gd
run flow  res://tests/test_flow.tscn
exit $status
