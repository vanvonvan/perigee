extends SceneTree
## Plays the whole game with a pretend mouse and keyboard, without a window.

var failed := 0
var passed := 0
var game: Node3D

func ok(yes: bool, what: String) -> void:
	if yes:
		passed += 1
	else:
		failed += 1
		printerr("FAIL " + what)

func wait(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await wait(2)

func button(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = game.cursor
	Input.parse_input_event(e)
	await wait(2)

func mouse(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	# Events come in window pixels; the window is smaller than the canvas here.
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	e.relative = Vector2(5, 5)
	Input.parse_input_event(e)
	await wait(2)

func _initialize() -> void:
	await play()
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

## Everything in the menus, from the pause: all of it must be saved.
func menus(save: String) -> void:
	ok(game.menu.page == "paused", "the pause has a menu")
	await click(game.menu.box(2).get_center())
	ok(game.menu.page == "settings" and game.screen == "paused", "settings open from it")
	await click(Vector2(game.menu.slot(0, 0).position.x + 96.0, game.menu.box(0).get_center().y))
	ok(game.menu.set_.sound == 3, "a click on the bar sets the sound (%d)" % game.menu.set_.sound)
	await key(KEY_DOWN)
	await key(KEY_LEFT)
	ok(game.menu.set_.music == 6, "the arrows set the music")
	ok(AudioServer.get_bus_volume_linear(1) < 0.2 and AudioServer.get_bus_volume_linear(3) < 0.8, "and both are heard")
	await click(game.menu.box(2).get_center())
	ok(game.menu.set_.invert, "up and down swap")
	await click(game.menu.box(3).get_center())
	ok(game.view.gentle == 0.5, "less shaking")
	await click(game.menu.box(5).get_center())
	ok(game.menu.page == "keys", "the keys have a page")
	await click(game.menu.slot(0, 1).get_center())
	ok(game.menu.waiting, "a click on a place waits for a key")
	await key(KEY_K)
	ok(game.keys.of.shoot[1] == KEY_K and not game.menu.waiting, "K shoots now")
	await click(game.menu.slot(1, 0).get_center())
	await click(game.menu.slot(1, 0).get_center())
	ok(game.keys.of.boost[0] == -MOUSE_BUTTON_LEFT and game.keys.of.shoot[0] == -MOUSE_BUTTON_RIGHT, "a button that is taken swaps places")
	await click(game.menu.slot(2, 0).get_center())
	await key(KEY_ESCAPE)
	ok(game.menu.page == "keys" and game.keys.of.slow[0] == KEY_SPACE, "escape only stops the waiting")
	var c := ConfigFile.new()
	ok(c.load(save) == OK and c.get_value("keys", "shoot") == [-MOUSE_BUTTON_RIGHT, KEY_K] and c.get_value("sound", "sound") == 3, "all of it is saved")
	var again := Keys.new()
	again.load(c)
	ok(again.of == game.keys.of, "and read again")
	await click(game.menu.box(Keys.ACTIONS.size()).get_center())
	ok(game.keys.of == Keys.DEFAULTS, "the first keys come back")
	for p in ["paused", "settings", "keys"]:
		game.menu.open(p)
		for i in game.menu.rows().size():
			ok(Rect2(Vector2.ZERO, game.menu.size).encloses(game.menu.box(i)), "%s row %d is on the screen" % [p, i])
	game.menu.from = "paused"
	game.menu.open("keys")
	await key(KEY_ESCAPE)
	ok(game.menu.page == "settings", "escape goes back to the settings")
	await click(game.menu.box(2).get_center())
	game.menu.set_.sound = 8
	game.menu.set_.shake = 2
	game._settings_changed()
	game.menu.from = "paused"
	await key(KEY_ESCAPE)
	ok(game.menu.page == "paused" and game.screen == "paused", "and to the pause")

func click(at: Vector2) -> void:
	await mouse(at)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = root.get_final_transform() * at
		e.global_position = e.position
		Input.parse_input_event(e)
		await wait(2)

func play() -> void:
	var save := "user://test_%d.cfg" % OS.get_process_id()
	game = load("res://main.tscn").instantiate()
	game.save_path = save
	root.add_child(game)
	await wait(5)
	ok(game.screen == "title", "starts on the title")
	for k in game.best:
		var box: Rect2 = game.hud.flight_box(k)
		ok(Rect2(Vector2.ZERO, game.hud.size).encloses(box), "planet %d's box is on the screen" % k)
		for m in game.best:
			ok(m == k or not box.intersects(game.hud.flight_box(m)), "and doesn't overlap another")
	await mouse(game.hud.flight_box(2).get_center())
	ok(game.flight == 2 and game.sim.station != null, "pointing at the station picks it")
	await key(KEY_1)
	ok(game.flight == 1 and game.sim.station == null, "1 picks the first planet")
	await key(KEY_2)
	ok(game.flight == 2, "2 picks the station")
	await mouse(game.hud.flight_box(3).get_center())
	ok(game.flight == 3 and game.sim.level == 3, "pointing at the third planet picks it")
	await key(KEY_8)
	ok(game.sim.level == Sim.ENDLESS, "8 picks the endless flight")
	game.sim.pos = game.sim.planet_pos.normalized() * (game.sim.planet_pos.length() - game.sim.planet_r - 1300.0)
	await wait(5)
	ok(game.sim.jumps == 1 and game.view._planet.position == game.sim.planet_pos and (game.view._station != null) == (game.sim.station != null), "a jump shows the next planet")
	await mouse(game.hud.flight_box(1).get_center())
	ok(game.flight == 1, "pointing at the first planet picks it")
	await button(MOUSE_BUTTON_LEFT, true)
	ok(game.screen == "play", "a click starts")
	await wait(5)
	ok(game.sim.bolts.is_empty(), "the click that starts doesn't shoot")
	await button(MOUSE_BUTTON_LEFT, false)
	game.sim.rocks.clear()
	game.sim._threat_in = 1e9
	game.sim._path_in = 1e9
	# The sun dazzles unless something is in front of it, and scenery keeps its distance.
	var up: Vector3 = View.SUN.normalized()
	var here: Vector3 = game.sim.pos
	ok(View.sun_seen(here, up, game.sim, false) == 1.0, "an open sky lets the sun shine in")
	var block = game.sim._add_rock(here + up * 60.0, Vector3.ZERO, 6.0)
	ok(View.sun_seen(here, up, game.sim, false) == 0.0, "a rock covers it")
	block.pos = here - up * 60.0
	ok(View.sun_seen(here, up, game.sim, false) == 1.0, "but not from behind")
	game.sim.rocks.clear()
	ok(View.sun_seen(game.sim.planet_pos - up * (game.sim.planet_r + 400.0), up, game.sim, false) == 0.0, "the planet covers it")
	for w in 7:
		var world = Worlds.of(w + 1)
		ok(world.moons.size() > 0 and world.sky.size() > 0, "%s has its own sky and a moon" % world.name)
		for m in world.moons:
			ok(m[0].length() < game.view.camera.far - m[1], "%s: its moon is near enough to be drawn" % world.name)
	ok(Far.keep_away(Vector3(0, 0, -3000), 1000.0, Vector3(0, 0, -2900)).distance_to(Vector3(0, 0, -2900)) > 3500.0, "scenery backs off from the ship")
	ok(Far.keep_away(Vector3(0, 0, -9000), 1000.0, Vector3.ZERO) == Vector3(0, 0, -9000), "and stays put when far")
	# Aim: the sight must be exactly where the shots go.
	var all: Vector2 = root.get_visible_rect().size
	for at: Vector2 in [all * 0.5, all * Vector2(0.2, 0.3), all * Vector2(0.9, 0.8)]:
		var back: Vector2 = game.view.camera.unproject_position(game.view.aim_at(at))
		ok(back.distance_to(at) < 0.5, "aim is exact at %s (got %s)" % [at, back])
	await mouse(Vector2(all.x * 0.5 + all.y * 0.4, all.y * 0.5))
	var yaw: float = game.sim.yaw
	for i in 200:
		await wait(1)
		if absf(game.sim.yaw - yaw) > 0.3:
			break
	ok(game.sim.yaw < yaw - 0.3, "mouse right turns right")
	var off: float = game.view.camera.global_basis.z.angle_to(game.sim.basis().z)
	ok(off < 0.45, "the camera stays behind in a hard turn (%.2f)" % off)
	await button(MOUSE_BUTTON_LEFT, true)
	await wait(3)
	ok(game.sim.bolts.size() > 0, "holding the button shoots")
	await button(MOUSE_BUTTON_LEFT, false)
	await key(KEY_ESCAPE)
	ok(game.screen == "paused", "escape pauses")
	var t: float = game.sim.time
	await wait(10)
	ok(game.sim.time == t, "nothing moves while paused")
	await menus(save)
	await key(KEY_ESCAPE)
	ok(game.screen == "play", "escape flies on")
	await key(KEY_M)
	ok(AudioServer.is_bus_mute(0), "M mutes")
	await key(KEY_M)
	game.sim.pos = game.sim.planet_pos + Vector3(0, 0, game.sim.planet_r + 321.0)
	game.sim.yaw = 0.0
	game.sim.pitch = 0.0
	await wait(30)
	ok(game.screen == "end" and game.sim.state == Sim.ARRIVED, "reaching the planet ends the flight")
	ok(game.best[1] > 0, "the best score is kept")
	ok(game.reached.has(1) and not game.hud.all_reached, "the planet is marked as reached")
	ok(game.trail.size() > 2 and game.trail[-1].at.distance_to(game.sim.planet_pos) < 5600.0, "the way flown is remembered to the end")
	var c := ConfigFile.new()
	ok(c.load(save) == OK and c.get_value("score", "best_1") == game.best[1], "and saved")
	# The arrival: a dive, a cut to a glide over the ground, then the results.
	await button(MOUSE_BUTTON_LEFT, true)
	await button(MOUSE_BUTTON_LEFT, false)
	ok(game.screen == "end" and game.end_age < game.hud.end_wait(), "shooting on at the planet skips nothing")
	var lowest := 1e9
	for i in 2000:
		await wait(1)
		lowest = minf(lowest, game.sim.pos.distance_to(game.sim.planet_pos) - game.sim.planet_r)
		if game.end_age > 3.2:
			break
	ok(lowest > 60.0, "the dive never goes into the ground (%.0f)" % lowest)
	var high: float = game.view.camera.position.distance_to(game.sim.planet_pos) - game.sim.planet_r
	ok(high > 20.0 and high < 120.0, "the glide is low over the planet (%.0f)" % high)
	ok(game.view.camera.unproject_position(game.view.ship.position).x < all.x * 0.6 and not game.view.camera.is_position_behind(game.view.ship.position), "with the ship in the picture")
	await button(MOUSE_BUTTON_LEFT, true)
	await button(MOUSE_BUTTON_LEFT, false)
	ok(game.screen == "end" and game.end_age >= game.hud.end_wait(), "a click goes on to the results")
	for i in 400:
		await wait(1)
		if game.end_age > game.hud.end_wait() + 0.5:
			break
	await button(MOUSE_BUTTON_LEFT, true)
	await button(MOUSE_BUTTON_LEFT, false)
	ok(game.screen == "play" and game.sim.state == Sim.FLYING, "and another starts the next flight")
	ok(game.view.arriving < 0.0 and game.view.veil == 0.0, "with a clear view")
	ok(game.sim.level == 2 and game.sim.station != null, "after the first planet comes the station")
	game.sim.rocks.clear()
	game.sim.hull = 1.0
	game.sim._add_rock(game.sim.pos + game.sim.forward() * 20.0, Vector3.ZERO, 5.0)
	for i in 60:
		await wait(1)
		if game.screen == "end":
			break
	ok(game.screen == "end" and game.sim.state == Sim.LOST, "a wreck ends the flight")
	await key(KEY_ESCAPE)
	ok(game.screen == "title", "escape goes back to the title")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save))
	game.queue_free()
	await wait(2)
