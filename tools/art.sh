#!/bin/sh
# Makes the icon, the banner and the README's pictures from the real game, which
# a bot flies. On a Mac; the display must be awake.
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
take() { d=$1; size=$2; shift 2; mkdir -p "$tmp/$d"; godot --path . -- --shots="$tmp/$d" --size="$size" "$@" >"$tmp/$d.log" 2>&1; }
jpg() { sips -s format jpeg -s formatOptions 88 "$1" --out "assets/pictures/$2.jpg" >/dev/null; }
(
	take icon 1024x1024 --bare --flight=3 --stage=star --s=0 --bot=-1 --at=1.2 --zoom=0.6
	take banner 1800x600 --bare=name --flight=6 --stage=star --s=-190 --bot=-1 --at=2.7
	take title 1600x900 --title --flight=3 --at=1
	take machine 1600x900 --flight=5 --stage=machine --s=1 --boom --bot=-1 --at=0.55
) &
(
	take star 1600x900 --flight=7 --stage=star --s=150 --bot=-1 --at=1.9
	take tunnel 1600x900 --flight=2 --stage=tunnel --bot=1 --at=2.6
	take guards 1600x900 --flight=7 --stage=guards --s=1 --bot=1 --at=2.2
	take blast 1600x900 --flight=4 --seed=1 --stage=blast --at=1.45
	take keys 1600x900 --flight=4 --title --menu=keys --at=1
) &
(
	take arrival 1600x900 --flight=2 --stage=arrive --s=60 --bot=1 --at=7.6
	take map 1600x900 --flight=6 --seed=5 --bot=1 --at=80
) &
wait
godot --headless --path . --script res://tools/icon.gd -- "$tmp/icon/1.2.png" "$PWD/assets/icon.png" >/dev/null
jpg "$tmp/banner/2.7.png" banner
for d in title machine star tunnel guards blast keys arrival map; do jpg "$(ls "$tmp/$d"/*.png | head -1)" $d; done
grep -hE "SCRIPT ERROR|SHADER ERROR" -A3 "$tmp"/*.log
ls -la assets/pictures assets/icon.png
