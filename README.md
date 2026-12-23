<p align="center">
  <img src="assets/pictures/banner.jpg" alt="Perigee: a spaceship flies between a black hole and a violet planet" width="100%">
</p>

<p align="center">
  <b>Fly a spaceship that can't stop.</b><br>
  Seven planets, each with a danger of its own: steel that nothing breaks, a station to race through,
  raiders, turning machines, and black holes that pull you in or fling you on.
</p>

<p align="center">
  <img alt="Godot 4.8" src="https://img.shields.io/badge/Godot-4.8-478cbf">
  <img alt="macOS and Linux" src="https://img.shields.io/badge/macOS%20%7C%20Linux-ready%20to%20run-3f8f5a">
  <img alt="Everything is made by code" src="https://img.shields.io/badge/Models%20%26%20sounds-made%20by%20code-101820">
  <img alt="License GPL-2.0-or-later" src="https://img.shields.io/badge/License-GPL--2.0--or--later-blue">
</p>

---

<p align="center">
  <img src="assets/pictures/star.jpg" alt="A black hole inside a turning ring of steel spheres, near the green planet Viridian" width="100%">
</p>
<p align="center">
  <img src="assets/pictures/tunnel.jpg" alt="Inside the station's blue tunnel, with an orange gate ahead" width="49%">
  <img src="assets/pictures/blast.jpg" alt="A fuel can blows up fifteen rocks at once in front of an icy planet" width="49%">
  <img src="assets/pictures/machine.jpg" alt="A blast flies through a machine of steel spheres, over a planet of lava" width="49%">
  <img src="assets/pictures/guards.jpg" alt="Shooting a raider that guards the station" width="49%">
  <img src="assets/pictures/arrival.jpg" alt="Gliding over the desert planet Ochre at sunrise" width="49%">
  <img src="assets/pictures/map.jpg" alt="The results, with a map of the way flown" width="49%">
</p>
<p align="center">
  <sub>Pictures of the real game, flown by its test pilot: <code>make pictures</code>.</sub>
</p>

## Features

- 🚀 **You can't stop.** Fly in any direction, boost or slow down, but always on. Rocks come at you: dodge them or shoot them.
- 🪐 **Seven planets.** Each brings something new, and the last one throws everything at you together.
- 🕳️ **Black holes that bend light, shots and your way.** Too close and you're gone. Close enough, and they fling
  you on at double speed for no fuel.
- 💥 **Fuel is the best weapon.** A can fills your tank, or shoot it: the blast takes the rocks with it and
  throws steel spheres about.
- ⚙️ **Steel can't be shot.** Walls with one hole, spinning wheels, long arms: find the gap.
- ♾️ **The endless flight.** From planet to planet, harder every time and with less fuel in each can. How many miles do you last?
- 🗺️ **A map of every flight**, drawn at the end: where you swung, what you blew up, where it went wrong.
- 🎛️ **Your keys.** Every key and button can be changed. Mouse, keyboard or gamepad.
- 🔊 **Music that knows.** A second layer comes in with speed and trouble.

## Download

Get the file for your computer from the [latest release](https://github.com/vanvonvan/perigee/releases/latest).
There is nothing else to install.

| Computer | File |
|---|---|
| Mac, Apple Silicon or Intel, macOS 11 or newer | `Perigee-…-macos.zip` |
| Linux, most PCs | `Perigee-…-linux-x86_64.tar.gz` |
| Linux on ARM | `Perigee-…-linux-arm64.tar.gz` |

**On a Mac**

1. Open the zip, and drag **Perigee** into your Applications folder.
2. Open it. The first time, macOS says it can't check the app, because it isn't registered with Apple. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to Perigee.
   You only do this once.

**On Linux**

```sh
tar xzf Perigee-*-linux-*.tar.gz
cd Perigee-*/
./perigee               # just play
./install.sh            # or add it to your menu; "./install.sh uninstall" removes it
```

It wants a graphics card with Vulkan. Without one it switches to OpenGL by itself, with a slightly plainer picture.

## How to play

Follow the violet mark to the planet before the fuel runs out. The first flight teaches the rest.

| | Mouse and keys | Gamepad |
|---|---|---|
| Steer and aim | mouse, or W A S D | left stick |
| Shoot | left button, or J | right trigger or A |
| Boost (burns more fuel) | right button, or Shift | left trigger |
| Slow down | Space | B |
| Pause and settings | Esc | Start |
| Sound on or off, full screen | M, F | |

All of them can be changed under **Settings → Choose keys**. There you can also turn down the shaking and the flashes.

A few things worth knowing:

- Gold cans are fuel, green ones mend the ship. Fly near one and it comes to you.
- Destroy things and pass close by them to build the multiplier, up to five times. A hit empties it.
- Only the miles that bring you closer to the planet count.
- In the station, touching a gate ends the flight. The tunnel is faster and burns no fuel.

## Build it yourself

You need [Godot 4.8](https://godotengine.org) (`brew install --cask godot`), and its export templates for
`make install` and `make builds`: in Godot, *Editor → Manage Export Templates*.

```sh
git clone https://github.com/vanvonvan/perigee
cd perigee
make run            # play
make install        # Mac: build it and put it into ~/Applications
make uninstall      # Mac: move it to the Trash; your scores stay
make test           # every test, without a window: about two minutes
```

`make` alone lists everything else.

## How it works

The rules know nothing about the picture: `Sim` moves the flight on in small steps and reports events, which the view,
the sound and the display turn into something to see and hear. So the tests can fly thousands of miles without
a window. Pilots of three skills fly every planet ten times: the sharp one must nearly always arrive, the clumsy one
mustn't, and one who only shoots and never dodges must lose.

All shapes, textures and sounds are made by code. The black hole bends the picture behind it in a shader, and
its pull bends your shots.

| | |
|---|---|
| `src/sim.gd`, `station.gd` | the rules |
| `src/view.gd`, `shapes.gd`, `worlds.gd`, `far.gd`, `blast.gd` | the picture |
| `src/hud.gd`, `menu.gd`, `keys.gd` | display, menus and keys |
| `src/audio.gd`, `tools/make_sounds.py` | playing sounds, and making them |
| `src/bot.gd`, `tests/` | the test pilots and the tests |
| `shaders/` | planets, sky, steel, fire, black holes |
| `tools/`, `packaging/` | pictures, icon and release files |

Scores and settings are kept in `~/Library/Application Support/Perigee` on a Mac and `~/.local/share/Perigee` on Linux.

## License

[GPL-2.0-or-later](LICENSE). The font is [Chakra Petch](https://github.com/cadsondemak/Chakra-Petch), under the
[Open Font License](assets/fonts/ChakraPetch-OFL.txt).
