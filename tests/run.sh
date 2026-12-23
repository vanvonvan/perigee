#!/bin/sh
# Runs the tests in parallel, each in its own Godot without a window. Fails if
# any part fails, or if Godot reports a script error (which doesn't change its
# exit code).
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
godot --headless --path . --import >"$out/import.log" 2>&1
# One line for each part: its name, the script and what to run. As many at once as
# there are processors: more only gets in its own way. The slowest go first.
parts() {
	for skill in 1.0 0.5 0.0; do for first in 0 5; do echo "endless-$skill-$first run endless $skill $first"; done; done
	for level in 7 6 5 4 3 2 1; do for skill in 0.5 1.0 0.0; do echo "bot-$level-$skill run bots $skill $level"; done; done
	echo "play play"
	echo "rules run rules"
	for level in 1 2 3; do for with in steel nosteel; do echo "straight-$level-$with run straight $level $with"; done; done
	for level in 4 5 6 7; do echo "straight-$level-steel run straight $level steel"; done
}
export out
bad=0
parts | xargs -P "$(getconf _NPROCESSORS_ONLN)" -L 1 sh -c 'name=$1; script=$2; shift 2
	godot --headless --path . --script "res://tests/$script.gd" -- "$@" >"$out/$name.log" 2>&1' part || bad=1
grep -hE "^(Results|FAIL|planet|no input)" "$out"/*.log
if grep -hE "SCRIPT ERROR|SHADER ERROR|Parse Error" -A3 "$out"/*.log; then bad=1; fi
[ "$(grep -lE '^Results: [1-9][0-9]* passed, 0 failed' "$out"/*.log | wc -l)" -eq 39 ] || bad=1
[ $bad = 0 ] && echo "All tests passed." || echo "TESTS FAILED (logs in $out)"
exit $bad
