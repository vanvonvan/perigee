class_name Audio
extends Node
## Plays the sounds that go with what happened in a Sim.

var _s := {}
var _flat: Array[AudioStreamPlayer] = []
var _space: Array[AudioStreamPlayer3D] = []
var _engine := AudioStreamPlayer.new()
var _rush := AudioStreamPlayer.new()
var _music := AudioStreamPlayer.new()
var _layers := AudioStreamSynchronized.new()      # calm, and what danger adds
var _drive := 0.0
var _well := AudioStreamPlayer.new()      # a dead star close by
var _alarm_in := 0.0
var _shots := 0
var _echo := AudioEffectReverb.new()
var _rib := 0
var _entry := 0.0            # seconds left of diving into a planet's air

func _ready() -> void:
	for f in ["shot1", "shot2", "shot3", "boom_small1", "boom_small2", "boom_mid1", "boom_mid2", "boom_big", "boom_fuel", "whoosh1", "whoosh2", "hit", "chip", "clang", "crash", "enemy_shot", "flyby", "well", "swing", "engine", "rush", "alarm", "powerdown", "fuel", "repair", "win", "lose", "music_calm", "music_drive"]:
		_s[f] = load("res://assets/sounds/%s.wav" % f)
	for f in ["engine", "rush", "music_calm", "music_drive", "well"]:
		var w: AudioStreamWAV = _s[f]
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	# Sounds of the world go through their own bus, which echoes in the station.
	AudioServer.add_bus()
	AudioServer.set_bus_name(1, "Sound")
	AudioServer.add_bus()
	AudioServer.set_bus_name(2, "World")
	AudioServer.set_bus_send(2, &"Sound")
	AudioServer.add_bus()
	AudioServer.set_bus_name(3, "Music")
	_echo.room_size = 0.75
	_echo.damping = 0.35
	_echo.wet = 0.0
	AudioServer.add_bus_effect(2, _echo)
	var lim := AudioEffectHardLimiter.new()
	AudioServer.add_bus_effect(0, lim)
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.bus = &"World"
		add_child(p)
		_flat.append(p)
	for i in 18:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"World"
		p.unit_size = 70.0
		p.attenuation_filter_cutoff_hz = 9000.0
		p.attenuation_filter_db = -14.0
		p.panning_strength = 1.6
		add_child(p)
		_space.append(p)
	_layers.stream_count = 2
	_layers.set_sync_stream(0, _s.music_calm)
	_layers.set_sync_stream(1, _s.music_drive)
	_s.music = _layers
	for k: Array in [[_engine, "engine"], [_rush, "rush"], [_music, "music"], [_well, "well"]]:
		k[0].stream = _s[k[1]]
		k[0].bus = &"Music" if k[1] == "music" else &"Sound"
		k[0].volume_linear = 0.0
		add_child(k[0])
		k[0].play()

## The player's two volumes, 0..1. Squared: that is how loudness feels.
func mix(sound: float, music: float) -> void:
	AudioServer.set_bus_volume_linear(1, sound * sound * 1.55)
	AudioServer.set_bus_volume_linear(3, music * music * 2.0)

func play(what: String, volume := 1.0, pitch := 1.0) -> void:
	for p in _flat:
		if not p.playing:
			p.stream = _s[what]
			p.volume_linear = volume
			p.pitch_scale = pitch
			p.play()
			return

func play_at(what: String, at: Vector3, volume := 1.0, pitch := 1.0) -> void:
	for p in _space:
		if not p.playing:
			p.stream = _s[what]
			p.position = at
			p.volume_linear = volume
			p.pitch_scale = pitch
			p.play()
			return

func show_events(s: Sim) -> void:
	for e in s.events:
		match e.t:
			"shot":
				_shots += 1
				play("shot%d" % (1 + _shots % 3), 0.34, randf_range(0.94, 1.06))
			"chip":
				play_at("chip", e.pos, 0.8, randf_range(0.8, 1.2))
			"enemy_shot":
				play_at("enemy_shot", e.pos, 1.5, randf_range(0.92, 1.08))
			"flyby":
				play_at("flyby", s.pos + s.basis().x * signf(e.side) * 24.0, 1.4, randf_range(0.92, 1.08))
			"jump":
				play("swing", 1.0, 0.8)
			"swing":
				play("swing", 0.9 + 0.1 * e.close)
			"raider_down":
				play_at("boom_big", e.pos, 1.9, randf_range(1.05, 1.2))
			"spark":
				play_at("clang", e.pos, 0.55, randf_range(0.85, 1.25))
			"boom":
				var pick := "boom_big" if e.r > 10.0 else ("boom_mid%d" % (randi() % 2 + 1) if e.r > 5.0 else "boom_small%d" % (randi() % 2 + 1))
				play_at(pick, e.pos, 1.5, randf_range(0.88, 1.1))
			"fuel_boom":
				play("boom_fuel", clampf(260.0 / maxf(80.0, e.pos.distance_to(s.pos)), 0.45, 1.0), randf_range(0.94, 1.04))
			"shoved":
				play("boom_mid1", 0.25 + e.force * 0.6, 0.5)
				play("whoosh1", 0.3 + e.force * 0.5, 0.55)
			"scrape":
				play("chip", 0.35, randf_range(0.5, 0.8))
			"hoop":
				play("repair", 0.5, 1.0 + 0.06 * s.station.hoops.filter(func(h): return h.taken).size())
			"door":
				play("boom_mid2", 0.9, 0.8)
				play("powerdown", 0.6, 1.8)
			"gate":
				play("whoosh1", 0.8, 0.75)
			"enter":
				play("whoosh2", 1.0, 0.4)
			"through":
				play("boom_mid1", 0.6, 0.6)
				play("win", 0.5, 1.5)
			"near":
				play_at("whoosh%d" % (randi() % 2 + 1), s.pos + s.basis().x * signf(e.side) * 26.0, 1.3, clampf(1.45 - e.r * 0.05, 0.6, 1.4) * randf_range(0.93, 1.07))
			"hit":
				if e.get("steel", false):
					play("crash", 0.5 if e.graze else 0.95, randf_range(0.95, 1.05))
				play("hit", 0.6 if e.graze else 1.0, randf_range(0.92, 1.05))
			"pickup":
				play("fuel" if e.kind == Sim.FUEL else "repair", 0.65)
			"low_fuel":
				_alarm_in = 0.0
			"drift":
				play("powerdown", 0.9)
			"arrived":
				_entry = 2.6
				play("win", 0.8)
			"lost":
				play("lose", 0.8)
				if s.hull <= 0.0:
					play("boom_big", 1.0, 0.75)

## `active` is false on the title and when paused.
func step(s: Sim, dt: float, active: bool) -> void:
	var flying := active and not s.over()
	var dry := s.state == Sim.DRIFTING
	if flying:
		ribs(s)
	var rush := clampf((s.speed - Sim.CRUISE) / (Sim.BOOST - Sim.CRUISE), 0.0, 1.0)
	_ease(_engine, 0.26 if flying and not dry else 0.0, dt)
	_engine.pitch_scale = clampf(s.speed / Sim.CRUISE, 0.5, 1.9)
	_entry = maxf(0.0, _entry - dt)
	_ease(_rush, (0.10 + 0.42 * rush) if flying else (0.75 if _entry > 0.0 else 0.0), dt)
	_rush.pitch_scale = 0.9 + 0.35 * rush
	_ease(_well, 0.75 * s.near_star if flying else 0.0, dt)
	_well.pitch_scale = 0.8 + 0.5 * s.near_star
	_ease(_music, 0.55 if flying or not active else 0.4, dt * 0.6)
	_drive = lerpf(_drive, danger(s) if flying and not dry else 0.0, 1.0 - exp(-dt * (0.9 if flying else 2.5)))
	_layers.set_sync_stream_volume(1, linear_to_db(maxf(0.0001, _drive)))
	if flying and (s.fuel < 25.0 or dry):
		_alarm_in -= dt
		if _alarm_in <= 0.0:
			_alarm_in = 0.55 if dry else lerpf(0.7, 1.5, s.fuel / 25.0)
			play("alarm", 0.26)

## How hard the music drives, 0..1: how far the flight has come, speed, and trouble.
static func danger(s: Sim) -> float:
	var fast := clampf((s.speed - Sim.CRUISE) / (Sim.SURGE - Sim.CRUISE), 0.0, 1.0)
	var d := 0.45 + 0.25 * s.hardness() + 0.25 * fast + (0.2 if s.inside else 0.0)
	return clampf(d + 0.25 * minf(1.0, s.raiders.size()) + 0.2 * s.near_star, 0.0, 1.0)

## The ribs of the tunnel rush past with a beat of their own.
func ribs(s: Sim) -> void:
	_echo.wet = lerpf(_echo.wet, 0.28 if s.inside else 0.0, 0.08)
	if not s.inside:
		return
	var n := int(s.station.along(s.pos) / 180.0)
	if n != _rib:
		_rib = n
		play("whoosh2", 0.32, 1.5)

func _ease(p: AudioStreamPlayer, to: float, dt: float) -> void:
	p.volume_linear = lerpf(p.volume_linear, to, 1.0 - exp(-dt * 6.0))
