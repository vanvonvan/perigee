#!/bin/sh
# Packs what is in build/ for a release: tools/dist.sh VERSION
set -e
cd "$(dirname "$0")/.."
v=${1:?version}
mkdir -p dist
tmp=$(mktemp -d)
rm -f dist/*.zip dist/*.tar.gz dist/SHA256SUMS
ditto -c -k --keepParent build/Perigee.app "dist/Perigee-$v-macos.zip"
sips -Z 512 assets/icon.png --out "$tmp/perigee.png" >/dev/null
for cpu in x86_64 arm64; do
	d=$tmp/Perigee-$v-linux-$cpu
	mkdir -p "$d"
	cp "build/perigee-linux-$cpu" "$d/perigee"
	chmod +x "$d/perigee"
	cp packaging/perigee.desktop packaging/install.sh "$tmp/perigee.png" LICENSE "$d/"
	COPYFILE_DISABLE=1 tar --no-xattrs -czf "dist/Perigee-$v-linux-$cpu.tar.gz" -C "$tmp" "Perigee-$v-linux-$cpu"
done
cd dist && shasum -a 256 *.zip *.tar.gz >SHA256SUMS && ls -la
