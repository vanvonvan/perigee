class_name Hud
extends Control
## Everything flat: sight, planet marker, radar, gauges, words and menus.

const CYAN := Color(0.35, 0.92, 1.0)
const RED := Color(1.0, 0.22, 0.32)
const GOLD := Color(1.0, 0.76, 0.2)
const GREEN := Color(0.3, 1.0, 0.55)
const PALE := Color(0.82, 0.92, 1.0)
const VIOLET := Color(0.75, 0.6, 1.0)

var sim: Sim
var camera: Camera3D
var cursor := Vector2.ZERO
var screen := "title"        # title, play, paused, end
var end_age := 0.0
var best := {1: 0, 2: 0}
var flight := 1              # chosen for the next click
var shown_flight := 1        # the one on screen
var new_best := false
var muted := false
var keys: Keys
var reached := {}
var all_reached := false     # with this flight, for the first time
var trail: Array[Dictionary] = []
var prompt := ""
var pad := false
var bare := "no"             # for art: "" draws nothing, "name" only the name

var _bold: Font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")
var _plain: Font = preload("res://assets/fonts/ChakraPetch-Medium.ttf")
var _pops: Array[Dictionary] = []
var _banner := ""
var _banner_left := 0.0
var _banner_tint := PALE
var _fuel_shown := 100.0
var _hull_shown := 100.0
var _score_shown := 0.0
var _hull_flash := 0.0
var _mark := 0.0             # the sight's "you got it" flick
var _t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func begin() -> void:
	_pops.clear()
	_banner_left = 0.0
	_fuel_shown = 100.0
	_hull_shown = 100.0
	_score_shown = 0.0

func show_events() -> void:
	for e in sim.events:
		match e.t:
			"chip":
				_mark = maxf(_mark, 0.4)
			"boom":
				if e.points > 0:
					_mark = 1.0
					_pop(e.pos, "+%d" % e.points, PALE, 20 if e.r < 10.0 else 30)
			"jump":
				_pops.clear()
				_say("%s   +%d" % [Worlds.title(sim.world), e.points], CYAN, 2.6)
			"swing":
				_say("SWING! +%d" % e.points, CYAN, 1.6)
			"raider_down":
				if e.points > 0:
					_mark = 1.0
					_pop(e.pos, "RAIDER +%d" % e.points, RED.lightened(0.35), 32)
			"fuel_boom":
				_mark = 1.0
				_pop(e.pos, "FUEL BLAST +%d" % e.points, GOLD, 30)
			"fuel_combo":
				_say("%d ROCKS AT ONCE" % e.rocks, GOLD, 1.4)
			"hoop":
				_mark = 0.6
			"enter":
				_say("INTO THE STATION", CYAN, 1.4)
			"door":
				_pop(e.pos, "OPEN +%d" % e.points, GREEN, 30)
			"through":
				_say(("PERFECT! +%d" if e.clean else "THROUGH! +%d") % e.points, GREEN, 2.2)
			"near":
				_pop(sim.pos + sim.forward() * 30.0 + sim.basis().x * signf(e.side) * 11.0, "CLOSE! +%d" % e.points, CYAN, 24)
			"pickup":
				_say("FUEL" if e.kind == Sim.FUEL else "HULL REPAIRED", GOLD if e.kind == Sim.FUEL else GREEN, 1.0)
			"rescued":
				_say("SAVED!  +250", GOLD, 1.8)
			"low_fuel":
				_say("LOW FUEL", RED, 1.6)
			"hit":
				_hull_flash = 1.0
				_say("SHOT!" if e.get("shot", false) else "SCRAPED" if e.graze else "HIT!", RED, 0.9)

func _pop(at: Vector3, words: String, tint: Color, size_: int) -> void:
	_pops.append({at = at, words = words, tint = tint, size = size_, age = 0.0, spot = null})

func _say(words: String, tint: Color, seconds: float) -> void:
	_banner = words
	_banner_tint = tint
	_banner_left = seconds

func step(dt: float) -> void:
	_t += dt
	_banner_left -= dt
	_mark = maxf(0.0, _mark - dt * 5.0)
	_hull_flash = maxf(0.0, _hull_flash - dt * 1.4)
	var k := 1.0 - exp(-dt * 7.0)
	_fuel_shown = lerpf(_fuel_shown, sim.fuel, k)
	_hull_shown = lerpf(_hull_shown, sim.hull, 1.0 - exp(-dt * 3.0))
	_score_shown = lerpf(_score_shown, sim.score, k)
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i].age += dt
		if _pops[i].age > 0.9:
			_pops.remove_at(i)
	queue_redraw()

func _text(at: Vector2, words: String, size_: int, tint: Color, align := 0, font: Font = null) -> void:
	var f := font if font else _bold
	var wide := f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var p := at - Vector2(wide * 0.5 * (align + 1), 0) if align != -1 else at
	draw_string_outline(f, p, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 6, Color(0, 0.01, 0.04, 0.65 * tint.a))
	draw_string(f, p, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, tint)

func _draw() -> void:
	if bare != "no":
		if bare == "name":
			_text(size * Vector2(0.775, 0.5) + Vector2(0, 62.0), "PERIGEE", 250, PALE, 0)
		return
	if sim == null:
		return
	if screen == "play" or screen == "paused":
		_draw_cans()
		_draw_raiders()
		_draw_stars()
		_draw_pops()
		_draw_goal()
		_draw_gauges()
		_draw_radar(Vector2(190, size.y - 130), 150.0)
		_draw_score()
		_draw_words()
	if screen == "play":
		_draw_sight()
	elif screen == "title":
		_draw_title()
	elif screen == "end":
		_draw_end()

func _draw_sight() -> void:
	var c := cursor
	var mid := size * 0.5
	# A faint line from the middle shows which way, and how hard, you steer.
	var d := c - mid
	if d.length() > 46.0:
		draw_line(mid + d.normalized() * 14.0, c - d.normalized() * 26.0, Color(CYAN, 0.16), 1.5, true)
	draw_circle(mid, 3.0, Color(CYAN, 0.45))
	var gap := 11.0 + _mark * 7.0
	var tint := CYAN.lerp(Color.WHITE, _mark)
	draw_arc(c, 19.0 + _mark * 5.0, 0, TAU, 40, Color(tint, 0.85), 2.0, true)
	for i in 4:
		var u := Vector2.from_angle(PI * 0.5 * i)
		draw_line(c + u * gap, c + u * (gap + 13.0), tint, 2.0, true)
	draw_circle(c, 1.8, tint)

func _draw_pops() -> void:
	for p in _pops:
		# Fixed where it first appeared, so that it stays readable at speed.
		if p.spot == null:
			if camera.is_position_behind(p.at):
				p.spot = Vector2(-999, -999)
			else:
				p.spot = camera.unproject_position(p.at).clamp(Vector2(70, 90), size - Vector2(70, 90))
		var a: float = 1.0 - pow(p.age / 0.9, 3.0)
		_text(p.spot - Vector2(0, 14.0 + p.age * 46.0), p.words, p.size, Color(p.tint, a), 0)

## Corners round each can in front, so that it can be seen from far away, and
## a line to it once the ship is pulling it in.
func _draw_cans() -> void:
	for p in sim.pickups:
		if camera.is_position_behind(p.pos):
			continue
		var at := camera.unproject_position(p.pos)
		var far := p.pos.distance_to(sim.pos)
		var tint := GOLD if p.kind == Sim.FUEL else GREEN
		var r := clampf(3600.0 / maxf(far, 1.0), 13.0, 60.0)
		if p.pulled and not camera.is_position_behind(sim.pos):
			draw_line(camera.unproject_position(sim.pos), at, Color(tint, 0.55), 3.0, true)
		for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var c := at + k * r
			draw_polyline(PackedVector2Array([c - Vector2(k.x * r * 0.5, 0), c, c - Vector2(0, k.y * r * 0.5)]), Color(tint, 0.9), 2.0, true)

## Red brackets round raiders, open at the sides; brighter while they charge.
func _draw_raiders() -> void:
	for r in sim.raiders:
		if camera.is_position_behind(r.pos):
			continue
		var at := camera.unproject_position(r.pos)
		var k := clampf(9000.0 / maxf(r.pos.distance_to(sim.pos), 1.0), 15.0, 80.0)
		var tint := RED.lerp(Color.WHITE, r.charge * 0.7)
		for y: float in [-1.0, 1.0]:
			draw_polyline(PackedVector2Array([at + Vector2(-k, y * k * 0.35), at + Vector2(-k * 0.6, y * k * 0.7), at + Vector2(k * 0.6, y * k * 0.7), at + Vector2(k, y * k * 0.35)]), Color(tint, 0.55 + 0.45 * r.charge), 2.0 + 1.5 * r.charge, true)

## A ring round each dead star: pass inside it, and it throws you on.
func _draw_stars() -> void:
	for k in sim.stars:
		if k.used or camera.is_position_behind(k.pos):
			continue
		var far := k.pos.distance_to(sim.pos)
		var at := camera.unproject_position(k.pos)
		var r := camera.unproject_position(k.pos + camera.global_basis.x * Sim.SWING_R).distance_to(at)
		var a := smoothstep(1900.0, 1300.0, far) * smoothstep(120.0, 260.0, far)
		for i in 24:
			var from := TAU * i / 24.0 + _t * 0.25
			draw_arc(at, r, from, from + TAU / 48.0, 5, Color(CYAN, 0.75 * a), 2.0, true)
		# Inside this one only luck and boosting help.
		var red := r * Sim.NO_RETURN / Sim.SWING_R
		draw_arc(at, red, 0, TAU, 64, Color(RED, (0.45 + 0.35 * sim.near_star) * a), 1.5 + 2.0 * sim.near_star, true)
		if far < 1100.0:
			_text(at - Vector2(0, r + 14.0), "SWING", 20, Color(CYAN, a), 0)

func _draw_goal() -> void:
	if sim.inside:
		_text(Vector2(size.x * 0.5, 62), "EXIT  %d MI" % maxi(0, int((Station.LONG - sim.station.along(sim.pos)) / Sim.UNITS_PER_MILE)), 30, CYAN, 0)
		return
	if sim.station and sim.station.along(sim.pos) < -Station.MOUTH:
		var door := sim.station.spot(-Station.MOUTH, Vector2.ZERO)
		if not camera.is_position_behind(door):
			var p := camera.unproject_position(door)
			var far := door.distance_to(sim.pos)
			var r := clampf(42000.0 / far, 16.0, 130.0)
			var dim := clampf((far - 250.0) / 400.0, 0.0, 1.0)
			draw_arc(p, r, 0, TAU, 48, Color(CYAN, 0.9 * dim), 2.5, true)
			_text(p + Vector2(0, -r - 12), "STATION  %d MI" % int(far / Sim.UNITS_PER_MILE), 20, Color(CYAN, dim), 0)
		# One mark at a time: the planet is right behind the station here.
		if (door - sim.pos).angle_to(sim.planet_pos - sim.pos) < 0.12:
			return
	var to := sim.planet_pos
	var endless := sim.level == Sim.ENDLESS
	var miles := int((sim.gap() - (Sim.JUMP_AT if endless else 0.0)) / Sim.UNITS_PER_MILE)
	var local := camera.global_transform.affine_inverse() * to
	var mid := size * 0.5
	var at := Vector2.ZERO
	var inside := false
	if local.z < 0.0:
		at = camera.unproject_position(to)
		inside = Rect2(Vector2.ZERO, size).grow(-70.0).has_point(at)
	if inside:
		var r := 26.0
		var near := clampf(sim.progress() * 3.0 - 1.6, 0.0, 1.0)
		var tint := Color(VIOLET, 1.0 - near * 0.6)
		var q := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0), at + Vector2(0, -r)])
		draw_polyline(q, tint, 2.0, true)
		_text(at + Vector2(0, r + 26), ("JUMP  %d MI" if endless else "%d MI") % miles, 20, tint, 0)
	else:
		var dir := Vector2(local.x, -local.y)
		if dir.length() < 0.001:
			dir = Vector2.RIGHT
		dir = dir.normalized()
		var edge := (mid - Vector2(95, 150)) / Vector2(maxf(absf(dir.x), 0.001), maxf(absf(dir.y), 0.001))
		at = mid + dir * minf(edge.x, edge.y)
		var beat := 1.0 + 0.15 * sin(_t * 7.0)
		var side := dir.orthogonal()
		draw_colored_polygon(PackedVector2Array([at + dir * 30.0 * beat, at - dir * 8.0 + side * 20.0, at + side * 0.0, at - dir * 8.0 - side * 20.0]), VIOLET)
		_text(at - dir * 44.0 + Vector2(0, 7), "PLANET", 20, VIOLET, 0)

func _draw_gauges() -> void:
	var w := 330.0
	var mid := size.x * 0.5
	var y := size.y - 62.0
	var low := sim.fuel < 25.0
	var fuel_tint := GOLD if sim.surge <= 0.0 else CYAN
	if low and fmod(_t, 0.4) < 0.2:
		fuel_tint = RED
	_bar(Vector2(mid - w - 14, y), w, _fuel_shown / 100.0, sim.fuel / 100.0, fuel_tint, "FUEL", true)
	var hull_tint := GREEN if sim.hull > 50.0 else (GOLD if sim.hull > 25.0 else RED)
	_bar(Vector2(mid + 14, y), w, _hull_shown / 100.0, sim.hull / 100.0, hull_tint.lerp(Color.WHITE, _hull_flash), "HULL", false)

func _bar(at: Vector2, w: float, late: float, now: float, tint: Color, name_: String, from_right: bool) -> void:
	var h := 15.0
	draw_rect(Rect2(at - Vector2(4, 4), Vector2(w + 8, h + 8)), Color(0.02, 0.04, 0.09, 0.6))
	var parts := 20
	var step_ := w / parts
	for i in parts:
		var k := (i + 0.5) / parts
		var x := at.x + (w - (i + 1) * step_ if from_right else i * step_)
		var c := Color(tint, 0.13)
		if k < now:
			c = tint
		elif k < late:
			c = Color.WHITE if name_ == "HULL" else tint.lightened(0.5)
		draw_rect(Rect2(x + 1.5, at.y, step_ - 3.0, h), c)
	if from_right:
		_text(at + Vector2(w, -12), name_, 18, tint, 1)
	else:
		_text(at + Vector2(0, -12), name_, 18, tint, -1)

## Seen from above and behind: the ship in the middle, ahead is up. Each dot
## stands on a stem that shows how far above or below the ship it is.
func _draw_radar(c: Vector2, r: float) -> void:
	var flat := 0.5
	var ring := func(k: float) -> PackedVector2Array:
		var p := PackedVector2Array()
		for i in 49:
			p.append(c + Vector2(cos(TAU * i / 48.0), sin(TAU * i / 48.0) * flat) * r * k)
		return p
	draw_colored_polygon(ring.call(1.0).slice(0, 48), Color(0.02, 0.05, 0.11, 0.62))
	draw_polyline(ring.call(1.0), Color(CYAN, 0.6), 2.0, true)
	draw_polyline(ring.call(0.5), Color(CYAN, 0.2), 1.0, true)
	draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), Color(CYAN, 0.12), 1.0)
	draw_line(c + Vector2(0, -r * flat), c + Vector2(0, r * flat), Color(CYAN, 0.12), 1.0)
	# What the camera can see.
	for s: float in [-1.0, 1.0]:
		draw_line(c, c + Vector2(s * 0.70, -0.71 * flat) * r, Color(CYAN, 0.16), 1.0, true)
	var inv := sim.basis().inverse()
	for k in sim.rocks:
		if k.kind == Sim.STEEL and not sim.inside:
			var off := inv * (k.pos - sim.pos) / 1100.0
			if off.length() < 1.0:
				_blip(c, r, flat, off, Color(1, 1, 1, 0.9).lerp(RED, clampf(k.heat * 3.0, 0, 1)), 3.5 + k.heat * 3.0, 0)
			continue
		if k.r < 9.0 and k.heat <= 0.05 or sim.inside:
			continue
		var d := inv * (k.pos - sim.pos)
		if d.length() < 520.0:
			_blip(c, r, flat, d / 520.0, Color(0.5, 0.6, 1.0, 0.55).lerp(RED, clampf(k.heat * 3.0, 0, 1)), 2.0 + k.heat * 3.0, 0)
	for k in sim.stars:
		var d := inv * (k.pos - sim.pos) / 1100.0
		if d.length() < 1.0:
			_blip(c, r, flat, d, Color(1.0, 0.55, 0.25), 9.0, 0)
			_blip(c, r, flat, d, Color.BLACK, 6.0, 0)
	for k in sim.raiders:
		_blip(c, r, flat, (inv * (k.pos - sim.pos) / 900.0).limit_length(1.0), RED, 7.0, 3)
	for p in sim.pickups:
		var d := inv * (p.pos - sim.pos) / 700.0
		_blip(c, r, flat, d.limit_length(1.0), GOLD if p.kind == Sim.FUEL else GREEN, 5.0, 1)
	if sim.station and not sim.inside and sim.station.along(sim.pos) < 0.0:
		var d := inv * (sim.station.place.origin - sim.pos)
		_blip(c, r, flat, d.normalized() * clampf(d.length() / 1500.0, 0.0, 1.0), CYAN, 6.0, 1)
	var far := inv * (sim.planet_pos - sim.pos)
	_blip(c, r, flat, far.normalized() * clampf(sim.gap() / 3000.0, 0.25, 1.0), VIOLET, 8.0, 2)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(6, 6), c + Vector2(0, 3), c + Vector2(-6, 6)]), Color.WHITE)

func _blip(c: Vector2, r: float, flat: float, d: Vector3, tint: Color, s: float, shape: int) -> void:
	var foot := c + Vector2(d.x, d.z * flat) * r
	var top := foot - Vector2(0, d.y * r * 0.62)
	draw_line(foot, top, Color(tint, tint.a * 0.5), 1.5)
	match shape:
		0:
			draw_circle(top, s, tint)
		1:
			draw_rect(Rect2(top - Vector2(s, s) * 0.8, Vector2(s, s) * 1.6), tint)
		3:
			draw_colored_polygon(PackedVector2Array([top + Vector2(0, -s), top + Vector2(s, s * 0.8), top + Vector2(-s, s * 0.8)]), tint)
		2:
			draw_colored_polygon(PackedVector2Array([top + Vector2(0, -s), top + Vector2(s, 0), top + Vector2(0, s), top + Vector2(-s, 0)]), tint)
			draw_arc(top, s + 4.0 + sin(_t * 4.0), 0, TAU, 24, Color(tint, 0.6), 1.5, true)

func _commas(v: int) -> String:
	var s := str(v)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s

func _draw_score() -> void:
	var right := size.x - 44.0
	_text(Vector2(right, 62), _commas(int(round(_score_shown))), 44, PALE, 1)
	var m := sim.multiplier()
	var part := fmod(sim.chain, 4.0) / 4.0 if m < 5 else 1.0
	var tint := CYAN if m < 5 else GOLD
	_text(Vector2(right, 100), "x%d" % m, 28, tint, 1)
	draw_rect(Rect2(right - 160, 84, 104, 7), Color(tint, 0.15))
	draw_rect(Rect2(right - 160, 84, 104 * part, 7), tint)
	if sim.level == Sim.ENDLESS:
		_text(Vector2(right, 134), "%s MILES" % _commas(int(sim.miles)), 24, PALE, 1)

func _draw_words() -> void:
	var mid := size.x * 0.5
	if sim.state == Sim.DRIFTING:
		var beat := 0.6 + 0.4 * sin(_t * 12.0)
		_text(Vector2(mid, size.y * 0.25), "OUT OF FUEL", 46, Color(RED, beat), 0)
		_text(Vector2(mid, size.y * 0.25 + 38), "DRIFT INTO A GOLD CAN   %.1f" % sim.drift_left, 26, GOLD, 0)
	elif _banner_left > 0.0:
		_text(Vector2(mid, size.y * 0.25), _banner, 38, Color(_banner_tint, minf(1.0, _banner_left * 4.0)), 0)
	if prompt != "":
		var w := _bold.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		draw_rect(Rect2(mid - w * 0.5 - 24, size.y * 0.12 - 32, w + 48, 46), Color(0.02, 0.05, 0.11, 0.7))
		_text(Vector2(mid, size.y * 0.12), prompt, 28, PALE, 0)

func _card(b: Rect2, a: float) -> void:
	draw_rect(b, Color(0.01, 0.03, 0.07, 0.72 * a))
	draw_rect(b, Color(CYAN, 0.22 * a), false, 1.5)

func _shade(a: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.005, 0.01, 0.03, a))

func _draw_title() -> void:
	_shade(0.42)      # the planet behind the words is bright
	var mid := size.x * 0.5
	_text(Vector2(mid, size.y * 0.27), "PERIGEE", 150, PALE, 0)
	_text(Vector2(mid, size.y * 0.27 + 52), "You can't stop. Reach the planet.", 30, CYAN, 0, _plain)
	_text(Vector2(mid, size.y * 0.27 + 118), "CLICK TO FLY", 38, Color(GOLD, 0.75 + 0.25 * sin(_t * 4.0)), 0)
	for k: int in best:
		var box := flight_box(k)
		var on := k == flight
		draw_rect(box, Color(0.02, 0.05, 0.11, 0.9 if on else 0.75))
		draw_rect(box, Color(CYAN if on else PALE, 1.0 if on else 0.25), false, 2.0)
		# A little planet for each one reached.
		if k != Sim.ENDLESS:
			var o := box.position + Vector2(24, 25)
			if reached.has(k):
				draw_circle(o, 9.0, Worlds.tint(k), true, -1.0, true)
			draw_arc(o, 9.0, 0, TAU, 24, Worlds.tint(k) if reached.has(k) else Color(PALE, 0.35), 1.5, true)
		_text(box.position + Vector2(box.size.x * 0.5, 32), "%d  %s" % [k, Worlds.title(k)], 24, PALE if on else Color(PALE, 0.75), 0)
		_text(box.position + Vector2(box.size.x * 0.5, 58), ("BEST  %s MILES" if k == Sim.ENDLESS else "BEST  %s") % _commas(best[k]) if best[k] > 0 else "NOT FLOWN YET", 17, Color(CYAN, 0.9 if on else 0.7), 0, _plain)
	for i in 2:
		var c := corner_box(i)
		draw_rect(c, Color(0.02, 0.05, 0.11, 0.75))
		draw_rect(c, Color(PALE, 0.25), false, 2.0)
		_text(c.get_center() + Vector2(0, 7), ["SETTINGS", "QUIT"][i], 20, PALE, 0)
	draw_rect(Rect2(0, size.y - 92, size.x, 92), Color(0.01, 0.02, 0.05, 0.6))
	var cells := [["LEFT STICK" if pad else "MOUSE", "steer and aim"], [keys.say("shoot", pad), "shoot"], [keys.say("boost", pad), "boost"], [keys.say("slow", pad), "slow down"], ["START" if pad else "ESC", "pause"]]
	for i in cells.size():
		var x := mid + (i - 2) * 240.0
		_text(Vector2(x, size.y - 50), cells[i][0], 20, CYAN, 0)
		_text(Vector2(x, size.y - 24), cells[i][1], 20, PALE, 0, _plain)
	if muted:
		_text(Vector2(44, 62), "SOUND IS OFF  (%s)" % keys.say("sound"), 20, GOLD, -1)

## Settings and quit, at the top right.
func corner_box(i: int) -> Rect2:
	return Rect2(size.x - 44.0 - 150.0 - (1 - i) * 170.0, 36.0, 150.0, 44.0)

## In rows of four, each row in the middle.
func flight_box(k: int) -> Rect2:
	var row := (k - 1) / 4
	var many := mini(4, best.size() - row * 4)
	return Rect2(size.x * 0.5 + ((k - 1) % 4 - many * 0.5) * 280.0 + 10.0, size.y * 0.27 + 140.0 + row * 86.0, 260.0, 72.0)

## How long the end is only watched, before the results.
func end_wait() -> float:
	return 5.6 if sim.state == Sim.ARRIVED else 1.3

func _draw_end() -> void:
	var won := sim.state == Sim.ARRIVED
	var mid := size * 0.5
	if won:
		# The planet's name, then room for the results.
		var on := smoothstep(2.6, 3.4, end_age) * (1.0 - smoothstep(5.0, 5.5, end_age))
		if on > 0.0:
			_text(Vector2(mid.x, size.y * 0.70), "WELCOME TO", 26, Color(PALE, on * 0.9), 0)
			_text(Vector2(mid.x, size.y * 0.70 + 92), Worlds.title(sim.level), 104, Color(1, 1, 1, on), 0)
	if end_age < end_wait():
		return
	var a := clampf((end_age - end_wait()) * 2.0, 0.0, 1.0)
	if won:
		mid.x = size.x * 0.80      # beside the ship, not over it; a card, so the sun stays bright
		_card(Rect2(mid.x - 285.0, mid.y - 260.0, 570.0, 470.0), a)
	else:
		_shade(0.5 * a)
	_text(Vector2(mid.x, mid.y - 130), Worlds.title(sim.level) if won else sim.lost_to, 84, Color(GREEN if won else RED, a), 0)
	var endless := sim.level == Sim.ENDLESS
	if endless:
		_text(Vector2(mid.x, mid.y - 84), "%d %s left behind      %s points" % [sim.jumps, "planet" if sim.jumps == 1 else "planets", _commas(int(sim.score))], 28, Color(PALE, a), 0, _plain)
	elif not won:
		_text(Vector2(mid.x, mid.y - 84), "%d miles short of the planet" % int(sim.gap() / Sim.UNITS_PER_MILE), 28, Color(PALE, a), 0, _plain)
	else:
		_text(Vector2(mid.x, mid.y - 84), "reached in %d seconds" % int(sim.time), 28, Color(PALE, a), 0, _plain)
	_text(Vector2(mid.x, mid.y + 6), "%s MILES" % _commas(int(sim.miles)) if endless else _commas(int(sim.score)), 72, Color(PALE, a), 0)
	_text(Vector2(mid.x, mid.y + 40), "NEW BEST" if new_best else ("BEST  %s MILES" if endless else "BEST  %s") % _commas(best[shown_flight]), 22, Color(GOLD if new_best else PALE, a), 0)
	_text(Vector2(mid.x, mid.y + 92), "%d destroyed      %d close %s      %d %s" % [sim.kills, sim.nears, "call" if sim.nears == 1 else "calls", sim.hits, "hit" if sim.hits == 1 else "hits"], 24, Color(CYAN, a), 0, _plain)
	if all_reached:
		_text(Vector2(mid.x, mid.y - 210), "YOU HAVE REACHED EVERY PLANET", 34, Color(GOLD, a), 0)
	_draw_trail(Vector2(size.x * 0.165, size.y * 0.70), minf(size.x * 0.13, size.y * 0.27), a)
	_text(Vector2(mid.x, mid.y + 170), "CLICK TO FLY AGAIN" if flight == shown_flight else "CLICK FOR THE ENDLESS FLIGHT" if flight == Sim.ENDLESS else "CLICK FOR THE NEXT PLANET", 34, Color(GOLD, a * (0.7 + 0.3 * sin(_t * 4.0))), 0)

## The way flown, in 3D, turning slowly. It draws itself from start to end.
func _draw_trail(c: Vector2, r: float, a: float) -> void:
	if trail.size() < 8:
		return
	# Along its length first, then turned: the way always fills the picture.
	var along: Vector3 = (trail[-1].at - trail[0].at).normalized()
	if along.length() < 0.5:
		along = Vector3.FORWARD
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var flat := Basis(along, side.cross(along), side)
	var look := Basis(Vector3.RIGHT, 0.45) * Basis(Vector3.UP, 0.6 * sin((end_age - end_wait()) * 0.35))
	var low := Vector3.INF
	var high := -Vector3.INF
	for t in trail:
		var q: Vector3 = flat.inverse() * t.at
		low = low.min(q)
		high = high.max(q)
	var mid := (low + high) * 0.5
	var half := (high - low) * 0.5
	var k := r / maxf(60.0, half.length())
	# Sideways moves are small on a long way: show them larger, but inside the card.
	var wide := clampf(0.45 * half.length() / maxf(1.0, maxf(half.y, half.z)), 1.0, 8.0)
	var put := func(p: Vector3) -> Vector2:
		var q := flat.inverse() * p - mid
		q = look * Vector3(q.x, q.y * wide, q.z * wide)
		return c + Vector2(q.x, -q.y) * k
	var shown := int(trail.size() * clampf((end_age - end_wait() - 0.2) / 2.2, 0.0, 1.0))
	if shown < 2:
		return
	var points := PackedVector2Array()
	var tints := PackedColorArray()
	for i in shown:
		var fast := clampf((trail[i].speed - Sim.CRUISE) / (Sim.SURGE - Sim.CRUISE), 0.0, 1.0)
		points.append(put.call(trail[i].at))
		tints.append(Color(CYAN.lerp(GOLD, fast), a))
	_card(Rect2(c - Vector2(r * 1.12, r * 0.68), Vector2(r * 2.24, r * 1.30 + 86.0)), a)
	draw_polyline_colors(points, tints, 2.5, true)
	draw_circle(points[0], 5.0, Color(PALE, a), true, -1.0, true)
	for i in shown:
		var m: String = trail[i].mark
		if m != "":
			var tint: Color = {hit = RED, boom = GOLD, swing = VIOLET, jump = GREEN}[m]
			draw_circle(points[i], 5.5, Color(tint, a * 0.35), true, -1.0, true)
			draw_circle(points[i], 3.0, Color(tint, a), true, -1.0, true)
	if shown == trail.size():
		if sim.state == Sim.ARRIVED:
			draw_circle(points[-1], 13.0, Color(Worlds.tint(sim.world), a), true, -1.0, true)
		else:
			for q: Vector2 in [Vector2(7, 7), Vector2(7, -7)]:
				draw_line(points[-1] - q, points[-1] + q, Color(RED, a), 3.0, true)
	_text(c + Vector2(0, r * 0.62 + 40.0), "YOUR FLIGHT", 22, Color(PALE, a), 0)
	var said := [["hit", RED], ["blast", GOLD], ["swing", VIOLET]]
	for i in 3:
		var at := c + Vector2((i - 1) * 96.0 - 24.0, r * 0.62 + 66.0)
		draw_circle(at, 4.0, Color(said[i][1], a), true, -1.0, true)
		_text(at + Vector2(10, 6), said[i][0], 17, Color(PALE, a * 0.8), -1, _plain)
