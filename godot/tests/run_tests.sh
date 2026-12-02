#!/usr/bin/env bash
# Runs headless tests. Exits non-zero if any fails.
#   tests/run_tests.sh              quick set (~6 s): everything except the slow ai and chains
#   tests/run_tests.sh changed      only the tests related to files changed since the last commit
#   tests/run_tests.sh all          everything (~20 s): before committing to main or releasing
#   tests/run_tests.sh rules flow   just the named tests
# Tests: version rules ai i18n art flow ladder puzzles chains gate quit
#   slow: ai (AI strength, ~8 s; run when scripts/core/game_rules.gd changes)
#         chains (200-wave chain pacing, ~5 s; run when match_controller / board / waves change)
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
LOGS="${TMPDIR:-/tmp}/octo_tests"
mkdir -p "$LOGS"

QUICK=(version rules i18n art flow ladder puzzles gate quit)
ALL=(version rules ai i18n art flow ladder puzzles chains gate quit)

# Files changed since HEAD (staged, unstaged and untracked), relative to godot/.
changed_files() {
  git -C .. status --porcelain --untracked-files=all | cut -c4- | sed 's/.* -> //' \
    | sed -n 's#^godot/##p'
  git -C .. status --porcelain --untracked-files=all | cut -c4- | sed 's/.* -> //' \
    | grep -v '^godot/' | sed 's#^#../#'
}

# Tests that cover one changed file (relative to godot/). Unknown game files get the quick set.
tests_for() {
  case "$1" in
    scripts/core/game_rules.gd) echo rules ai flow ladder puzzles chains i18n ;;
    scripts/core/puzzle_*.gd | scripts/game/puzzle_mode.gd | scripts/ui/puzzle_card.gd | scenes/ui/puzzle_card.tscn \
      | scripts/ui/tut_pictogram.gd | scripts/ui/step_dots.gd) echo puzzles flow i18n ;;
    scripts/core/unlocks.gd | scripts/core/tutor_hints.gd | scripts/game/unlock_gate.gd | scripts/autoload/settings.gd \
      | scripts/ui/confirm_dialog.gd | scenes/ui/confirm_dialog.tscn | scripts/ui/settings_panel.gd) echo ladder flow i18n ;;
    scripts/core/*) echo rules flow i18n ;;
    scripts/game/match_controller.gd | scripts/board/board.gd | scripts/board/board_fx.gd) echo flow chains i18n ;;
    scripts/board/*art*.gd | scripts/board/octo_baker.gd | assets/art/* | tools/process_art.gd) echo art flow ;;
    scripts/game/store_gate.gd | scripts/ui/gate_screen.gd | scripts/ui/native_consent_dialog.gd \
      | scripts/ui/debug_log_panel.gd | scenes/ui/gate_screen.tscn) echo gate i18n ;;
    addons/taptap_gate/*) echo gate ;;
    scripts/main.gd | scenes/main.tscn) echo flow gate quit i18n ;;
    scripts/* | scenes/*) echo flow i18n ;;
    i18n/*) echo i18n ;;
    ../VERSION | tools/version.py | export_presets.cfg) echo version ;;
    project.godot) echo "${QUICK[@]}" ;;
    tests/flow_harness.gd) echo flow ladder puzzles chains ;;
    tests/test_*.gd | tests/test_*.tscn) basename "$1" | sed -E 's/^test_//; s/\.(gd|tscn)$//' ;;
    tests/run_tests.sh | tests/run_all.sh) echo "${QUICK[@]}" ;;
    *.uid | *.import | ../* | build_apk.sh | tools/* | tests/ui_preview* | tests/perf_probe*) ;;  # no game logic
    *) echo "${QUICK[@]}" ;;
  esac
}

case "${1:-quick}" in
  quick) TESTS=("${QUICK[@]}") ;;
  all) TESTS=("${ALL[@]}") ;;
  changed)
    picked=" "
    while IFS= read -r f; do
      [[ -z "$f" ]] && continue
      for t in $(tests_for "$f"); do [[ "$picked" == *" $t "* ]] || picked="$picked$t "; done
    done < <(changed_files)
    TESTS=()
    for t in "${ALL[@]}"; do [[ "$picked" == *" $t "* ]] && TESTS+=("$t"); done
    if [[ ${#TESTS[@]} -eq 0 ]]; then echo "no test-relevant changes"; exit 0; fi
    echo "changed files -> ${TESTS[*]}" ;;
  *) TESTS=("$@") ;;
esac

status=0
imported=0
import_once() {
  [[ $imported = 1 ]] && return
  "$GODOT" --headless --import >/dev/null 2>&1 || true
  imported=1
}

godot_test() {  # <name> <godot args...>
  local name="$1"; shift
  import_once
  local log="$LOGS/$name.log" t0=$SECONDS
  # a script that fails to parse never reaches its quit(), so each test gets 5 minutes at most
  "$GODOT" --headless "$@" > "$log" 2>&1 &
  local pid=$!
  # The watchdog polls once a second and leaves as soon as the test ends. Its output goes to
  # /dev/null: a long `sleep` holding our stdout made a piped run (`| tail`, build logs) wait
  # the full 5 minutes after the tests had finished.
  ( for _ in $(seq 300); do sleep 1; kill -0 "$pid" 2>/dev/null || exit 0; done
    kill "$pid" 2>/dev/null && echo "TIMEOUT" >> "$log" ) >/dev/null 2>&1 &
  wait "$pid"; local rc=$?
  if [ $rc = 0 ]; then
    echo "PASS  $name  ($(grep -E '^FAILURES' "$log" || true), $((SECONDS - t0))s)"
  else
    echo "FAIL  $name  (log: $log)"
    grep -E "FAIL|SCRIPT ERROR|TIMEOUT" "$log" | head -20
    status=1
  fi
}

for t in "${TESTS[@]}"; do
  case "$t" in
    version)
      if python3 tools/version.py check > "$LOGS/version.log" 2>&1; then
        echo "PASS  version  ($(cat "$LOGS/version.log"))"
      else
        echo "FAIL  version"; cat "$LOGS/version.log"; status=1
      fi ;;
    rules|ai|i18n|art) godot_test "$t" --script "res://tests/test_$t.gd" ;;
    flow|ladder|puzzles|chains|gate) godot_test "$t" "res://tests/test_$t.tscn" ;;
    quit)
      # quitting while the AI is thinking must not leave its worker thread running
      import_once
      leak=0
      for n in 3 5 8 12; do
        if "$GODOT" --headless --quit-after $n -- --autoplay 2>&1 | grep -q "Thread object is being destroyed"; then leak=1; fi
      done
      if [ $leak = 0 ]; then echo "PASS  quit-while-thinking"; else echo "FAIL  quit-while-thinking (AI thread destroyed mid-search)"; status=1; fi ;;
    *) echo "unknown test: $t (use: ${ALL[*]}, quick, changed, all)" >&2; status=2 ;;
  esac
done
exit $status
