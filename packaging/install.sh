#!/bin/sh
# Installs Perigee for you alone, into ~/.local. No administrator needed.
#   ./install.sh             install
#   ./install.sh uninstall   remove it again (your scores stay)
set -e
here=$(cd "$(dirname "$0")" && pwd)
base=${XDG_DATA_HOME:-$HOME/.local/share}
bin=$HOME/.local/bin
if [ "${1:-}" = uninstall ]; then
	rm -f "$bin/perigee" "$base/applications/perigee.desktop" "$base/icons/hicolor/512x512/apps/perigee.png"
	echo "Perigee is removed. Your scores are still in $base/Perigee."
	exit 0
fi
mkdir -p "$bin" "$base/applications" "$base/icons/hicolor/512x512/apps"
cp "$here/perigee" "$bin/perigee"
chmod +x "$bin/perigee"
cp "$here/perigee.png" "$base/icons/hicolor/512x512/apps/perigee.png"
sed "s|^Exec=.*|Exec=\"$bin/perigee\"|" "$here/perigee.desktop" >"$base/applications/perigee.desktop"
echo "Perigee is installed. Find it among your games, or run: $bin/perigee"
