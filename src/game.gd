extends Node3D
## Ties it together: the rules, the picture, the sound, the player's hands.

const PIXELS := 3.0e6        # draw the 3D picture with at most this many, then scale it up
const PIXELS_STATION := 2.6e6  # the tunnel's walls fill the screen and cost more
const STEER_R := 0.40        # of the screen's height: the cursor this far out turns hardest

var save_path := "user://settings.cfg"
var sim: Sim
var bot: Bot
var view := View.new()
var hud := Hud.new()
var audio := Audio.new()
var post := ColorRect.new()
var screen := "title"
var cursor := Vector2.ZERO
var freeze := 0.0
var hurt := 0.0
var hurt_side := 0.0
var end_age := 0.0
var best := {1: 0, 2: 0, 3: 0, 4: 0, 5: 0, 6: 0, 7: 0, 8: 0}
var flight := 1
var reached := {}            # the planets the player has been to
var muted := false
var keys := Keys.new()
var menu := Menu.new()
var trail: Array[Dictionary] = []    # the way flown, for the map at the end: at, speed, mark
var _trail_in := 0.0
var _trail_from := Vector3.ZERO
var lesson := 0
var lesson_age := 0.0
var steel_told := 0.0        # seconds the warning about steel has been shown
var steered := 0.0
var _keys_steer := false
var _stick := Vector2.ZERO
var _hands_off := false
var _fire_held := false      # a click that started the flight doesn't fire

# For pictures and timing: -- --shots=DIR --at=2,5,9 --bot=0.8 --seed=3 --perf
var _args := {}
var _shot_times: Array[float] = []
var _frames: Array[float] = []
var _gpu: Array[float] = []
var _cpu: Array[float] = []

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		_args[kv[0]] = kv[1] if kv.size() > 1 else ""
	add_child(view)
	add_child(audio)
	var layer := CanvasLayer.new()
	add_child(layer)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/post.gdshader")
	post.material = m
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(post)
	layer.add_child(hud)
	layer.add_child(menu)
	menu.keys = keys
	menu.chosen.connect(_chosen)
	menu.changed.connect(_settings_changed)
	hud.keys = keys
	hud.camera = view.camera
	get_window().min_size = Vector2i(800, 500)
	_load()
	_fit_window()
	get_window().size_changed.connect(_fit_pixels)
	_fit_pixels()
	if _args.has("shots") or _args.has("perf"):
		for t in str(_args.get("at", "")).split(",", false):
			_shot_times.append(float(t))
		seed(int(_args.get("seed", "1")))
		_start(true)
		if _args.has("title"):
			_to_title()
		if _args.has("hull"):
			sim.hull = float(_args.hull)
		view.orbit = deg_to_rad(float(_args.get("orbit", "0")))
		view.zoom = float(_args.get("zoom", "1"))
		_stage(str(_args.get("stage", "")))
		hud.bare = str(_args.get("bare", "no"))
		if _args.has("menu"):
			screen = "paused" if not _args.has("title") else "title"
			menu.open(str(_args.menu))
		if _args.has("planet"):
			view._wear(Worlds.of(int(_args.planet)))
			view.world.turn = float(_args.get("turn", str(view.world.turn)))
			view.world.tip = float(_args.get("tip", str(view.world.tip)))
		if _args.has("perf"):
			RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	else:
		_to_title()

## Jumps to a moment worth a picture.
func _stage(what: String) -> void:
	match what:
		"arrive":
			sim.pos = sim.planet_pos * (1.0 - (sim.planet_r + 320.0 + float(_args.get("s", "900"))) / sim.planet_pos.length())
			sim.best_gap = sim.gap()
			sim.yaw = -atan2(sim.planet_pos.x, -sim.planet_pos.z)
			sim.fuel = 60.0
			_begin()
		"blast", "shower":
			bot = null
			lesson = 99
			_hands_off = true
			if what == "shower":
				sim._cross(8)
			else:
				sim._add_pickup(sim.pos + sim.forward() * 400.0, Sim.FUEL)
				for i in 14:
					sim._add_rock(sim.pickups[0].pos + sim._in_ball(80.0), Vector3.ZERO, sim._size())
				get_tree().create_timer(1.0).timeout.connect(func(): sim._blow_up(sim.pickups[0]))
		"outside":
			bot = null
			lesson = 99
			_hands_off = true
			sim.pos = sim.station.place * Vector3(620.0, 260.0, 500.0)
			sim._face((sim.station.place * Vector3(0, 0, -900.0) - sim.pos).normalized())
			sim.rocks.clear()
			_begin()
		"station", "tunnel", "exit":
			var at: float = {"station": -1500.0, "tunnel": 200.0, "exit": 2300.0}[what]
			sim.pos = sim.station.spot(at + float(_args.get("s", "0")), Vector2(0, 0))
			sim.best_gap = sim.gap()
			sim.inside = at > 0.0
			sim._face(-sim.station.place.basis.z)
			sim.rocks = sim.rocks.filter(func(r): return r.pos.distance_to(sim.pos) > 80.0)
			_begin()
		"sun", "wreckage", "moon":
			# Looks at the sun, the freighter or the first moon.
			bot = null
			lesson = 99
			_hands_off = true
			var to := View.SUN
			if what != "sun":
				to = view._far._things[-1 if what == "wreckage" else 0].home
				sim.pos = to - to.normalized() * float(_args.get("s", str(to.length())))
			sim._face(to.normalized())
			sim.rocks = sim.rocks.filter(func(r): return r.pos.distance_to(sim.pos) > 150.0)
			_begin()
		"steel":
			# The three ways steel gets in the way: --s=0 one, 1 a rolling one, 2 a wall, 3 a wall and a fuel blast.
			_hands_off = bot.skill < 0.0
			bot.dodges = false
			lesson = 99
			if _hands_off:
				bot = null
			sim._face((sim.planet_pos - sim.pos).normalized())
			sim.rocks = sim.rocks.filter(func(r): return r.pos.distance_to(sim.pos) > 200.0)
			while sim.rocks.filter(func(r): return r.kind == Sim.STEEL).size() < [1, 1, 5, 5][int(_args.get("s", "0"))]:
				sim.rocks = sim.rocks.filter(func(r): return r.kind != Sim.STEEL)
				sim.steels = 0 if int(_args.get("s", "0")) == 0 else 5
				sim._lay_steel()
				if int(_args.get("s", "0")) >= 2 and sim.rocks[-1].wheel == Vector3.ZERO:
					sim.rocks = sim.rocks.filter(func(r): return r.kind != Sim.STEEL)
				if int(_args.get("s", "0")) == 1 and sim.rocks[-1].vel == Vector3.ZERO:
					sim.rocks.pop_back()
			for r in sim.rocks:
				if r.kind == Sim.STEEL:
					var back := (sim.planet_pos - sim.pos).normalized() * ((r.pos - sim.pos).dot((sim.planet_pos - sim.pos).normalized()) - 420.0)
					r.pos -= back
					r.hub -= back
					r.age = 9.0
			if int(_args.get("s", "0")) == 3:      # and a blast that throws it apart
				var can := (sim.planet_pos - sim.pos).normalized() * 390.0 + sim.basis() * Vector3(21, 21, 0)
				sim._add_pickup(sim.pos + can, Sim.FUEL)
				sim._blow_up(sim.pickups[-1])
			_begin()
		"swarm":
			# The swarm on Bronte's way (--flight=3), close by.
			lesson = 99
			_hands_off = bot.skill < 0.0
			if _hands_off:
				bot = null
			sim._face((sim.planet_pos - sim.pos).normalized())
			var had := sim.rocks.size()
			sim._lay_swarm()
			var way := (sim.planet_pos - sim.pos).normalized()
			for r in sim.rocks.slice(had):
				r.pos -= way * 800.0
				r.age = 9.0
			sim.pickups[-1].pos -= way * 800.0
			_begin()
		"star":
			# A dead star on Nyx (--flight=6): --s=80 is how far off the line it lies.
			lesson = 99
			_hands_off = bot.skill < 0.0
			if _hands_off:
				bot = null
			sim._face((sim.planet_pos - sim.pos).normalized())
			var had := sim.rocks.size()
			sim._add_star()
			var way := (sim.planet_pos - sim.pos).normalized()
			var back := sim.stars[0].pos - (sim.pos + way * 620.0 + sim.basis() * Vector3(float(_args.get("s", "80")), 10, 0))
			sim.stars[0].pos -= back
			sim.stars[0].age = 9.0
			for r in sim.rocks.slice(had):
				r.pos -= back
				r.hub -= back
				r.age = 9.0
			for p in sim.pickups:
				p.pos -= back
			if _args.has("fan"):         # a fan of shots, to see them curve
				for i in 40:
					var shot := Sim.Bolt.new()
					shot.life = 0.75
					shot.pos = sim.pos + sim.basis() * Vector3(-160.0 + i * 11.0, -14, -40)
					shot.vel = way * Sim.BOLT_SPEED
					sim.bolts.append(shot)
			_begin()
		"guards":
			# Viridian (--flight=7): --s=0 a guarded swarm, 1 the station's guards.
			lesson = 99
			_hands_off = bot.skill < 0.0
			if _hands_off:
				bot = null
			if int(_args.get("s", "0")) == 1:
				sim.pos = sim.station.spot(-1150.0, Vector2.ZERO)
				sim.rocks = sim.rocks.filter(func(r): return r.pos.distance_to(sim.pos) > 300.0)
			sim._face((sim.planet_pos - sim.pos).normalized())
			if int(_args.get("s", "0")) == 0:
				var had := sim.rocks.size()
				sim._lay_swarm()
				var back := (sim.planet_pos - sim.pos).normalized() * 700.0
				for r in sim.rocks.slice(had):
					r.pos -= back
					r.age = 9.0
				for r in sim.raiders:
					r.pos -= back
					r.hub -= back
				sim.pickups[-1].pos -= back
			_begin()
		"jump":
			# Endless (--flight=8): just before the first jump, --s=N jumps already made.
			sim.jumps = int(_args.get("s", "0"))
			sim.pos = sim.planet_pos.normalized() * (sim.planet_pos.length() - sim.planet_r - 320.0 - Sim.JUMP_AT - 300.0)
			sim.best_gap = sim.gap()
			sim._face(sim.planet_pos.normalized())
			_begin()
		"machine":
			# Cinder's machines (--flight=5): --s=0 arms, 1 wheels, 2 scissors, --boom blows it up.
			lesson = 99
			_hands_off = bot.skill < 0.0
			if _hands_off:
				bot = null
			sim._face((sim.planet_pos - sim.pos).normalized())
			var way := (sim.planet_pos - sim.pos).normalized()
			var b := sim.basis()
			sim._build_machine(way, 480.0, Vector3.ZERO, b.x, b.y, int(_args.get("s", "0")))
			for r in sim.rocks:
				r.age = 9.0
			sim.machines = 1
			if _args.has("boom"):
				sim._add_pickup(sim.pos + way * 440.0 + b * Vector3(35, 20, 0), Sim.FUEL)
				sim._blow_up(sim.pickups[-1])
			_begin()
		"raid":
			# Raiders (--flight=4): --s=0 from ahead, 1 across, 2 from behind.
			lesson = 99
			_hands_off = bot.skill < 0.0
			if _hands_off:
				bot = null
			sim._face((sim.planet_pos - sim.pos).normalized())
			sim.raids = int(_args.get("s", "0"))
			sim._raid()
			_begin()
		"kinds":
			# A harmless rock, one on its way here and one with fuel, close by.
			bot = null
			lesson = 99
			_hands_off = true
			for i in 6:
				var r := sim._add_rock(sim.pos + sim.basis() * Vector3((i % 3 - 1) * 32.0, 26.0 - (i / 3) * 34.0, -125.0), sim.velocity() * 1.0, 9.0 + (i / 3) * 3.0)
				r.kind = Sim.FUEL_ROCK if i % 3 == 2 else Sim.ROCK
				r.shape = i + 1
				if i % 3 == 1:
					r.vel += (sim.pos - r.pos) / 1.4
		"rocks":
			# Rocks blow up ahead, one after another.
			bot = null
			lesson = 99
			_hands_off = true
			for i in 6:
				var r := sim._add_rock(sim.pos + sim.forward() * (170.0 + i * 60.0) + sim.basis() * Vector3((i % 3 - 1) * 26.0, 14.0 - i * 3.0, 0), Vector3.ZERO, 5.0 + i * 1.5)
				get_tree().create_timer(0.35 + i * 0.12).timeout.connect(func(): sim.events.append({t = "boom", pos = r.pos, r = r.r, vel = Vector3.ZERO, kind = r.kind, points = 0}); sim.rocks.erase(r))
		"drift":
			sim.fuel = 1.0
		"wreck":
			sim.hull = 20.0
			bot = null
			lesson = 99
			_hands_off = true

func _fit_window() -> void:
	if _testing() or get_window().mode != Window.MODE_WINDOWED:
		if _args.has("size"):
			var p := str(_args.size).split("x")
			get_window().size = Vector2i(int(p[0]), int(p[1]))
		return
	var room := DisplayServer.screen_get_usable_rect(get_window().current_screen)
	var k := minf(room.size.x * 0.85 / 1600.0, room.size.y * 0.85 / 900.0)
	get_window().size = Vector2i(int(1600 * k), int(900 * k))
	get_window().position = room.position + (room.size - get_window().size) / 2

## Keeps very large screens fast. The words and gauges always stay sharp.
func _fit_pixels() -> void:
	var w := get_window().size
	get_viewport().scaling_3d_scale = clampf(sqrt((PIXELS_STATION if flight == 2 or flight >= Sim.LAST else PIXELS) / maxf(1.0, w.x * w.y)), 0.6, 1.0)

func _testing() -> bool:
	return _args.has("shots") or _args.has("perf")

func _load() -> void:
	var c := ConfigFile.new()
	if _testing() or c.load(save_path) != OK:
		return
	for k: int in best:
		best[k] = int(c.get_value("score", "best_%d" % k, 0))
	flight = int(c.get_value("play", "flight", 1))
	for k: int in best:          # older saves only knew the scores
		if bool(c.get_value("score", "reached_%d" % k, k < flight and best[k] > 0)):
			reached[k] = true
	flight = clampi(flight, 1, best.size())
	muted = bool(c.get_value("sound", "muted", false))
	menu.set_.sound = clampi(int(c.get_value("sound", "sound", 8)), 0, 10)
	menu.set_.music = clampi(int(c.get_value("sound", "music", 7)), 0, 10)
	menu.set_.invert = bool(c.get_value("controls", "invert", false))
	menu.set_.shake = clampi(int(c.get_value("play", "shake", 2)), 0, 2)
	menu.set_.full = bool(c.get_value("play", "full", false))
	keys.load(c)
	_apply()
	lesson = 99 if bool(c.get_value("play", "knows_how", false)) else 0
	AudioServer.set_bus_mute(0, muted)

func _save() -> void:
	if _testing():
		return
	var c := ConfigFile.new()
	for k: int in best:
		c.set_value("score", "best_%d" % k, best[k])
		c.set_value("score", "reached_%d" % k, reached.has(k))
	c.set_value("play", "flight", flight)
	c.set_value("sound", "muted", muted)
	c.set_value("sound", "sound", menu.set_.sound)
	c.set_value("sound", "music", menu.set_.music)
	c.set_value("controls", "invert", menu.set_.invert)
	c.set_value("play", "shake", menu.set_.shake)
	c.set_value("play", "full", menu.set_.full)
	keys.save(c)
	c.set_value("play", "knows_how", lesson >= 5)
	c.save(save_path)

func _apply() -> void:
	audio.mix(menu.set_.sound / 10.0, menu.set_.music / 10.0)
	view.gentle = menu.set_.shake * 0.5
	if not _testing() and DisplayServer.get_name() != "headless":
		var full: bool = get_window().mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
		if full != menu.set_.full:
			get_window().mode = Window.MODE_FULLSCREEN if menu.set_.full else Window.MODE_WINDOWED

func _settings_changed() -> void:
	_apply()
	_save()

func _chosen(what: String) -> void:
	match what:
		"go_on": _pause(false)
		"again": _start()
		"title": _to_title()
		"quit": get_tree().quit()

func _to_title() -> void:
	screen = "title"
	menu.open("")
	sim = Sim.new(randi(), 12500.0, flight)
	_fit_pixels()
	bot = Bot.new(0.9)
	_begin()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _pick(k: int) -> void:
	if k != flight:
		flight = k
		_to_title()

func _start(by_bot := false) -> void:
	if _args.has("flight"):
		flight = int(_args.flight)
	sim = Sim.new(int(_args.get("seed", "1")) if _testing() else randi(), 12500.0, flight)
	_fit_pixels()
	bot = Bot.new(float(_args.get("bot", "0.8"))) if by_bot else null
	screen = "play"
	menu.open("")
	cursor = get_viewport().get_visible_rect().size * 0.5
	_fire_held = true
	steered = 0.0
	lesson_age = 0.0
	_begin()
	if not _testing():
		get_viewport().warp_mouse(cursor)
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN

func _begin() -> void:
	end_age = 0.0
	trail.clear()
	_trail_in = 0.0
	_trail_from = Vector3.ZERO
	hurt = 0.0
	freeze = 0.0
	view.begin(sim)
	hud.sim = sim
	hud.shown_flight = sim.level
	hud.begin()

func _pause(on: bool) -> void:
	if on and screen == "play" and not sim.over():
		screen = "paused"
		menu.open("paused")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not on and screen == "paused":
		screen = "play"
		menu.open("")
		_fire_held = true
		get_viewport().warp_mouse(cursor)
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _testing():
		_pause(true)

func _input(e: InputEvent) -> void:
	hud.pad = hud.pad and not (e is InputEventMouse or e is InputEventKey) or e is InputEventJoypadButton
	if menu.page != "":
		if not _testing():
			menu.take(e)
		return
	if e is InputEventMouseMotion:
		if screen == "title":
			for k: int in best:
				if hud.flight_box(k).has_point((e as InputEventMouseMotion).position):
					_pick(k)
		if screen == "play" and bot == null:
			if (e as InputEventMouseMotion).relative.length() > 1.0:
				_keys_steer = false
			if not _keys_steer:
				cursor = (e as InputEventMouseMotion).position
		return
	if not e.is_pressed() or e.is_echo() or _testing():
		return
	var go := false
	if e is InputEventMouseButton:
		go = (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
		if go and screen == "title":
			for i in 2:
				if hud.corner_box(i).has_point((e as InputEventMouseButton).position):
					if i == 0:
						menu.open("settings")
					else:
						get_tree().quit()
					return
	elif e is InputEventJoypadButton:
		var b := (e as InputEventJoypadButton).button_index
		go = b == JOY_BUTTON_A
		if b == JOY_BUTTON_START:
			if screen == "end":
				_to_title()
			else:
				_pause(screen == "play")
			return
		if screen == "title":
			var by: int = {JOY_BUTTON_DPAD_LEFT: -1, JOY_BUTTON_DPAD_RIGHT: 1, JOY_BUTTON_DPAD_UP: -4, JOY_BUTTON_DPAD_DOWN: 4}.get(b, 0)
			if by != 0:
				_pick(clampi(flight + by, 1, best.size()))
			if b == JOY_BUTTON_Y:
				menu.open("settings")
	elif e is InputEventKey:
		match (e as InputEventKey).physical_keycode:
			KEY_ENTER, KEY_KP_ENTER:
				go = true
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				if screen == "title":
					_pick((e as InputEventKey).physical_keycode - KEY_0)
				return
			KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
				if screen == "title":
					_pick(clampi(flight + {KEY_LEFT: -1, KEY_RIGHT: 1, KEY_UP: -4, KEY_DOWN: 4}[(e as InputEventKey).physical_keycode], 1, best.size()))
			KEY_S:
				if screen == "title":
					menu.open("settings")
					return
			KEY_ESCAPE:
				if screen == "end":
					_to_title()
				else:
					_pause(screen == "play")
				return
			KEY_R:
				if screen == "end":
					_start()
					return
			KEY_Q:
				if screen != "play":
					get_tree().quit()
					return
	if not go or screen == "play":
		match keys.action_of(e):
			"pause":
				if screen == "play":
					_pause(true)
				return
			"sound":
				muted = not muted
				AudioServer.set_bus_mute(0, muted)
				_save()
				return
			"full":
				menu.set_.full = not menu.set_.full
				_settings_changed()
				return
	if go:
		if screen == "title" or (screen == "end" and end_age > hud.end_wait() + 0.3):
			_start()
		elif screen == "end" and sim.state == Sim.ARRIVED and end_age > 2.8 and end_age < hud.end_wait():
			end_age = hud.end_wait()       # enough of the view: on to the results

func _controls(dt: float) -> Sim.Controls:
	var c := Sim.Controls.new()
	var all := get_viewport().get_visible_rect().size
	var mid := all * 0.5
	var reach := all.y * STEER_R
	var key := Vector2(
		float(keys.down("right")) - float(keys.down("left")),
		float(keys.down("down")) - float(keys.down("up"))).limit_length(1.0)
	var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if pad.length() > 0.18:
		key = pad.limit_length(1.0)
	if key != Vector2.ZERO:
		_keys_steer = true
	if _keys_steer:
		_stick = _stick.lerp(key, 1.0 - exp(-dt * (6.0 if key != Vector2.ZERO else 9.0)))
		cursor = mid + _stick * reach
	var d := (cursor - mid) / reach
	var far := d.length()
	if far > 0.04:
		d = d / far * pow(clampf((far - 0.04) / 0.96, 0.0, 1.0), 1.25)
	else:
		d = Vector2.ZERO
	c.stick = Vector2(d.x, d.y if menu.set_.invert else -d.y)
	c.aim = view.aim_at(cursor)
	var trigger := keys.down("shoot") or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.4 or Input.is_joy_button_pressed(0, JOY_BUTTON_A)
	if not trigger:
		_fire_held = false
	c.fire = trigger and not _fire_held
	c.boost = keys.down("boost") or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.4
	c.brake = keys.down("slow") or Input.is_joy_button_pressed(0, JOY_BUTTON_B)
	return c

func _process(real: float) -> void:
	var dt := minf(real, 0.05)
	if screen != "paused":
		_advance(dt, real)
	audio.step(sim, real, screen == "play" or screen == "end")
	hud.screen = screen
	view.title = screen == "title"
	hud.cursor = cursor
	hud.end_age = end_age
	hud.best = best
	hud.flight = flight
	hud.muted = muted
	hud.reached = reached
	hud.trail = trail
	hud.step(real)
	if screen == "paused" and _testing():      # pictures of the menus: time stands still there
		end_age += real
	_capture(real)

func _advance(dt: float, real: float) -> void:
	var g := dt
	if freeze > 0.0:
		freeze -= real
		g *= 0.08
	var c: Sim.Controls
	if bot:
		c = bot.play(sim, g)
		c.boost = _args.has("boost")
		var mid := get_viewport().get_visible_rect().size * 0.5
		var to := mid + Vector2(c.stick.x, -c.stick.y) * mid.y * 2.0 * STEER_R
		if c.fire and not view.camera.is_position_behind(c.aim):
			to = view.camera.unproject_position(c.aim)
		cursor = cursor.lerp(to, 1.0 - exp(-dt * 12.0))
	elif _hands_off:
		c = Sim.Controls.new()
	else:
		c = _controls(dt)
	var parts := maxi(1, ceili(g / 0.017))
	for i in parts:
		sim.step(g / parts, c)
	_remember(g)
	for e in sim.events:
		match e.t:
			"boom":
				if e.r > 6.0 and e.pos.distance_to(sim.pos) < 260.0:
					freeze = maxf(freeze, 0.03 if e.r < 10.0 else 0.06)
			"fuel_boom":
				freeze = maxf(freeze, 0.11)
			"door":
				freeze = maxf(freeze, 0.04)
			"hit":
				freeze = 0.09
				hurt = 0.65 if e.graze else 1.0
				hurt_side = e.side
			"arrived", "lost":
				if screen == "play":
					_finish()
	view.show_events(sim)
	if screen != "title":
		audio.show_events(sim)
	hud.show_events()
	sim.events.clear()
	view.step(sim, g, real)
	if screen == "end":
		end_age += real
		if end_age > hud.end_wait() and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE and not _testing():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif screen == "title" and sim.over():
		_to_title()
	elif screen == "play":
		_teach(dt, c)
	hurt = maxf(0.0, hurt - real * 1.7)
	var rush := clampf((sim.speed - Sim.CRUISE) / (Sim.BOOST - Sim.CRUISE), 0.0, 1.0)
	var m := post.material as ShaderMaterial
	m.set_shader_parameter("hurt", hurt * hurt)
	m.set_shader_parameter("hurt_side", hurt_side)
	m.set_shader_parameter("split", 0.010 + rush * 0.035 + hurt * 0.09 * view.gentle)
	m.set_shader_parameter("veil", view.veil)
	m.set_shader_parameter("glare", view.glare)
	m.set_shader_parameter("sun_at", view.sun_at)
	m.set_shader_parameter("sun_tint", view.world.sun)
	var all := get_viewport().get_visible_rect().size
	m.set_shader_parameter("wide", all.x / all.y)
	m.set_shader_parameter("veil_color", view.world.air.lerp(Color.WHITE, 0.35))
	m.set_shader_parameter("flash", view.flash * view.flash * maxf(0.2, view.gentle))
	m.set_shader_parameter("dim", 0.0 if sim.state == Sim.ARRIVED else 1.0 if sim.state == Sim.DRIFTING else clampf(1.0 - sim.fuel / 18.0, 0.0, 0.7))

## The way flown, a few points a second, with what happened on it.
func _remember(dt: float) -> void:
	if screen != "play":
		return
	var mark := ""
	for e in sim.events:
		match e.t:
			"jump":
				_trail_from = trail[-1].at if trail else Vector3.ZERO
				mark = "jump"
			"hit": mark = "hit"
			"swing": mark = "swing"
			"raider_down", "fuel_boom": mark = "boom" if mark == "" else mark
	_trail_in -= dt
	if _trail_in <= 0.0 or mark != "" or sim.over():
		_trail_in = 0.25
		trail.append({at = _trail_from + sim.pos, speed = sim.speed, mark = mark})
		if trail.size() > 2400:      # a very long flight: every other plain point
			var kept: Array[Dictionary] = []
			for i in trail.size():
				if i % 2 == 0 or trail[i].mark != "":
					kept.append(trail[i])
			trail = kept

func _finish() -> void:
	screen = "end"
	var got := int(sim.miles if sim.level == Sim.ENDLESS else sim.score)
	hud.new_best = got > best[flight]
	best[flight] = maxi(best[flight], got)
	hud.all_reached = false
	if sim.state == Sim.ARRIVED:
		var had := reached.size()
		reached[flight] = true
		hud.all_reached = had < Sim.LAST and reached.size() == Sim.LAST
	if sim.state == Sim.ARRIVED and best.has(flight + 1):
		flight += 1       # the next click flies on
	_save()

## One thing at a time, and only until the player has done it.
func _teach(dt: float, c: Sim.Controls) -> void:
	lesson_age += dt
	hud.prompt = ""
	if bot:
		return
	if lesson < 4 and sim.time < 30.0:      # nothing is thrown at a beginner yet
		sim._threat_in = maxf(sim._threat_in, 1.0)
		sim._cross_in = maxf(sim._cross_in, 1.0)
		sim._steel_in = maxf(sim._steel_in, 300.0)
	if sim.inside and sim.doors_opened == 0:
		for d in sim.station.gates:
			var far := d.s - sim.station.along(sim.pos)
			if d.kind == Station.DOOR and far > 0.0 and far < 620.0:
				hud.prompt = "SHOOT THE RED CORE TO OPEN THE DOOR"
				return
	if sim.level == Sim.ENDLESS and lesson >= 3 and sim.jumps == 0 and sim.time < 8.0:
		hud.prompt = "FLY FROM PLANET TO PLANET, AS FAR AS YOU CAN. EACH JUMP GIVES SOME FUEL"
		return
	if sim.level == Sim.LAST and lesson >= 3 and sim.time < 9.0:
		hud.prompt = "THE LAST PLANET. RAIDERS GUARD THE FUEL: SHOOT THE CAN IN THEIR MIDDLE"
		return
	if sim.station and lesson >= 3 and sim.level == 2 and sim.time < 7.0:
		hud.prompt = "THE STATION IS A FAST SHORTCUT, BUT DON'T TOUCH ITS ORANGE GATES"
		return
	if sim.level == 3 and lesson >= 3 and sim.time < 6.0:
		hud.prompt = "BIG ROCKS BREAK INTO PIECES HERE: SHOOT THEM EARLY"
		return
	if sim.level == 6 and lesson >= 3 and sim.swings == 0 and sim.stars.size() > 0 and sim.time < 30.0:
		hud.prompt = "A DEAD STAR PULLS YOU IN: STEER AWAY, AND IT THROWS YOU ON"
		return
	if sim.level == 5 and lesson >= 3 and sim.machines > 0 and sim.time < 12.0:
		hud.prompt = "STEEL MACHINES: FLY BETWEEN THE ARMS, OR BLOW THEM APART WITH FUEL"
		return
	if sim.level == 4 and lesson >= 3 and sim.raids > 0 and sim.time < 11.0:
		hud.prompt = "RAIDERS FLY PAST AND SHOOT: SWERVE, OR SHOOT THEM FIRST"
		return
	if steel_told < 3.0:
		for r in sim.rocks:
			if r.kind == Sim.STEEL and r.pos.distance_to(sim.pos) < 750.0 and (r.pos - sim.pos).normalized().dot(sim.forward()) > 0.9:
				hud.prompt = "NOTHING BREAKS STEEL: FLY AROUND IT"
				steel_told += dt
				return
	match lesson:
		0:
			hud.prompt = "PUSH THE LEFT STICK TO STEER" if hud.pad else "MOVE THE MOUSE TO STEER"
			steered += c.stick.length() * dt
			if steered > 0.9:
				_learned()
		1:
			hud.prompt = ("HOLD %s TO SHOOT" % keys.say("shoot", hud.pad)).replace("LEFT BUTTON", "THE LEFT BUTTON").replace("RIGHT BUTTON", "THE RIGHT BUTTON")
			if sim.kills > 0:
				_learned()
		2:
			hud.prompt = "FOLLOW THE VIOLET MARK TO THE PLANET"
			if (sim.planet_pos - sim.pos).normalized().dot(sim.forward()) > 0.96 and lesson_age > 2.0:
				_learned()
		3:
			hud.prompt = "FLY INTO GOLD CANS FOR FUEL" if lesson_age > 0.6 else ""
			if hud._banner == "FUEL" or lesson_age > 16.0:
				_learned()
		4:
			hud.prompt = ("HOLD %s TO FLY FASTER. IT BURNS MORE FUEL" % keys.say("boost", hud.pad)).replace("LEFT BUTTON", "THE LEFT BUTTON").replace("RIGHT BUTTON", "THE RIGHT BUTTON")
			if sim.speed > Sim.CRUISE + 90.0 or lesson_age > 9.0:
				_learned()

func _learned() -> void:
	lesson += 1
	lesson_age = 0.0
	if lesson == 3:              # one right ahead to try it on
		sim._add_pickup(sim._ahead(520.0, 12.0, 6.0), Sim.FUEL)
	if lesson == 5:
		_save()

func _capture(real: float) -> void:
	if not _testing():
		return
	if _args.has("perf"):
		if sim.time + end_age > float(_args.get("from", "2")):
			_frames.append(real * 1000.0)
			_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
			_cpu.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		if sim.time + end_age > float(_args.get("until", "8")) or sim.state == Sim.LOST:
			_frames.sort()
			_gpu.sort()
			_cpu.sort()
			print("graphics card ms: median %.2f, worst %.2f; script ms: median %.2f, worst %.2f" % [_gpu[_gpu.size() / 2], _gpu[-1], _cpu[_cpu.size() / 2], _cpu[-1]])
			print("frame ms: median %.2f, 99%% %.2f, worst %.2f at %s, %d draw calls" % [_frames[_frames.size() / 2], _frames[int(_frames.size() * 0.99)], _frames[-1], get_window().size, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
			get_tree().quit()
		return
	if _shot_times.is_empty():
		get_tree().quit()
		return
	if sim.time + end_age >= _shot_times[0]:
		var t: float = _shot_times.pop_front()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_args.shots, str(t)])
