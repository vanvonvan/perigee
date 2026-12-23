# Perigee. `make` lists what you can do. Needs Godot 4.8 (brew install --cask
# godot); builds also need its export templates (Editor > Manage Export Templates).
VERSION := $(shell sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
APPS ?= $(HOME)/Applications
.PHONY: help run test sounds pictures builds dist install uninstall
help:
	@echo "make run        play Perigee"
	@echo "make test       run every test, without a window (about two minutes)"
	@echo "make install    build it and put it into ~/Applications (Mac)"
	@echo "make uninstall  move it from there to the Trash"
	@echo "make builds     make the Mac app and the Linux programs in build/"
	@echo "make dist       pack them for a release in dist/"
	@echo "make sounds     make all the sounds again"
	@echo "make pictures   make the icon and the README's pictures again (Mac)"
run:
	@godot --headless --path . --import >/dev/null 2>&1
	godot --path .
test:
	tests/run.sh
sounds:
	python3 tools/make_sounds.py
pictures:
	tools/art.sh
builds:
	@mkdir -p build
	godot --headless --path . --import >/dev/null 2>&1
	godot --headless --path . --export-release "macOS" build/Perigee.app
	godot --headless --path . --export-release "Linux x86_64" build/perigee-linux-x86_64
	godot --headless --path . --export-release "Linux arm64" build/perigee-linux-arm64
dist: builds
	tools/dist.sh $(VERSION)
install:
	@mkdir -p build "$(APPS)"
	godot --headless --path . --import >/dev/null 2>&1
	godot --headless --path . --export-release "macOS" build/Perigee.app
	@if [ -e "$(APPS)/Perigee.app" ]; then $(MAKE) uninstall; fi
	ditto build/Perigee.app "$(APPS)/Perigee.app"
	@echo "Perigee is in $(APPS)."
uninstall:
	@if [ -e "$(APPS)/Perigee.app" ]; then mv "$(APPS)/Perigee.app" "$(HOME)/.Trash/Perigee-$$(date +%s).app"; echo "Moved to the Trash. Your scores stay."; else echo "It isn't in $(APPS)."; fi
