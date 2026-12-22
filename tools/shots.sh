#!/bin/sh
# Takes pictures of the real game, played by a bot: tools/shots.sh OUTDIR
# Several games run at once. The display must be awake.
cd "$(dirname "$0")/.." || exit 1
out=${1:?folder for the pictures}; size=${2:-1600x900}
mkdir -p "$out/a" "$out/b" "$out/c" "$out/t" "$out/w" "$out/d" "$out/r" "$out/f"
g() { d=$1; shift; godot --path . -- --shots="$out/$d" --size="$size" "$@" >"$out/$d.log" 2>&1 & pids="$pids $!"; }
g a --seed=1 --bot=0.8 --at=2,5,8,11
g b --seed=3 --bot=0.2 --at=3,6,10,12
g c --seed=2 --bot=-1 --at=4,7,9,12,15
g t --title --at=1
g w --stage=wreck --seed=5 --at=3,4,5,6,7,8,9,10,11
g d --stage=drift --bot=0.5 --seed=4 --at=2,5
g r --stage=arrive --bot=0.8 --at=2,4,5,8,10
g f --boost --bot=0.8 --seed=6 --at=3,5,7
bad=0; for p in $pids; do wait "$p" || bad=1; done
if grep -hE "SCRIPT ERROR|SHADER ERROR|^ERROR" -A4 "$out"/*.log | grep -v "still in use" | head -20 | grep .; then bad=1; fi
exit $bad
