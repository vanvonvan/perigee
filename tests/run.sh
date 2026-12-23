#!/bin/sh
# Runs the tests in parallel, each in its own Godot without a window. Fails if
# any part fails, or if Godot reports a script error (which doesn't change its
# exit code).
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
godot --headless --path . --import >"$out/import.log" 2>&1
pids=""
part() { name=$1; shift; godot --headless --path . --script res://tests/run.gd -- "$@" >"$out/$name.log" 2>&1 & pids="$pids $!"; }
part rules rules
godot --headless --path . --script res://tests/play.gd >"$out/play.log" 2>&1 & pids="$pids $!"
for level in 1 2 3 4 5 6; do for skill in 0.0 0.5 1.0; do part "bot-$level-$skill" bots $skill $level; done; done
for level in 1 2 3; do for with in steel nosteel; do part "straight-$level-$with" straight $level $with; done; done
part straight-4-steel straight 4 steel
part straight-5-steel straight 5 steel
part straight-6-steel straight 6 steel
bad=0
for p in $pids; do wait "$p" || bad=1; done
grep -hE "^(Results|FAIL|planet|no input)" "$out"/*.log
if grep -hE "SCRIPT ERROR|SHADER ERROR|Parse Error" -A3 "$out"/*.log; then bad=1; fi
[ "$(grep -lE '^Results: [1-9][0-9]* passed, 0 failed' "$out"/*.log | wc -l)" -eq 29 ] || bad=1
[ $bad = 0 ] && echo "All tests passed." || echo "TESTS FAILED (logs in $out)"
exit $bad
