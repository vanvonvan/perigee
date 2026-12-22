# Perigee. `make` lists what you can do. Needs Godot 4.8 (brew install godot).
.PHONY: help run test sounds shots builds
help:
	@echo "make run      play Perigee"
	@echo "make test     run every test, without a window"
	@echo "make builds   make the Mac app and the Linux programs in build/"
	@echo "make sounds   make all the sounds again"
	@echo "make shots    take pictures into shots/ (the display must be awake)"
run:
	@godot --headless --path . --import >/dev/null 2>&1
	godot --path .
test:
	tests/run.sh
sounds:
	python3 tools/make_sounds.py
shots:
	tools/shots.sh shots
builds:
	@mkdir -p build
	godot --headless --path . --export-release "macOS" build/Perigee.app
	godot --headless --path . --export-release "Linux x86_64" build/perigee-linux-x86_64
	godot --headless --path . --export-release "Linux arm64" build/perigee-linux-arm64
