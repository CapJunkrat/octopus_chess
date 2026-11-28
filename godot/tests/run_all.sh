#!/usr/bin/env bash
# Runs every headless test. Exits non-zero if any fails.
#   tests/run_all.sh
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

"$GODOT" --headless --import >/dev/null 2>&1 || true
status=0
if python3 tools/version.py check >/tmp/octo_test_version.log 2>&1; then
  echo "PASS  version  ($(cat /tmp/octo_test_version.log))"
else
  echo "FAIL  version"; cat /tmp/octo_test_version.log; status=1
fi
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
run art   --script res://tests/test_art.gd
run flow  res://tests/test_flow.tscn
# quitting while the AI is thinking must not leave its worker thread running
leak=0
for n in 3 5 8 12; do
  if "$GODOT" --headless --quit-after $n -- --autoplay 2>&1 | grep -q "Thread object is being destroyed"; then leak=1; fi
done
if [ $leak = 0 ]; then echo "PASS  quit-while-thinking"; else echo "FAIL  quit-while-thinking (AI thread destroyed mid-search)"; status=1; fi
exit $status
