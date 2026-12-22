extends SceneTree
## Runs every test without a window: make test

var passed := 0
var failed := 0

func _initialize() -> void:
	# "-- bots 0.5" runs one bot; "-- rules" runs everything else.
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "bots":
		play_bot(float(args[1]))
		_done()
		return
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_") and call(n) != true:
			failed += 1
			printerr("FAIL %s: did not finish" % n)
	_done()

func _done() -> void:
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func ok(yes: bool, what: String) -> void:
	if yes:
		passed += 1
	else:
		failed += 1
		printerr("FAIL " + what)

func empty(seed_value := 1) -> Sim:
	var s := Sim.new(seed_value)
	s.rocks.clear()
	s._cross_in = 1e9; s._path_in = 1e9; s._threat_in = 1e9; s._fuel_in = 1e9; s._repair_in = 1e9
	return s

func has(s: Sim, t: String) -> bool:
	return s.events.any(func(e): return e.t == t)

func rock(s: Sim, at: Vector3, r := 4.0) -> Sim.Rock:
	var k := s._add_rock(at, Vector3.ZERO, r)
	k.kind = Sim.ROCK
	return k

func run(s: Sim, c: Sim.Controls, seconds: float) -> void:
	for i in int(seconds * 60.0):
		s.step(1.0 / 60.0, c)

func finish(s: Sim, b: Bot) -> void:
	while not s.over() and s.time < 400.0:
		s.step(1.0 / 60.0, b.play(s, 1.0 / 60.0))
		s.events.clear()

func test_never_stops() -> bool:
	var s := empty()
	var c := Sim.Controls.new()
	c.brake = true
	run(s, c, 5.0)
	ok(s.speed >= Sim.BRAKE - 1.0, "braking never stops the ship")
	c.brake = false
	c.boost = true
	run(s, c, 3.0)
	ok(s.speed > 290.0, "boost is fast")
	return true

func test_steering() -> bool:
	var s := empty()
	var c := Sim.Controls.new()
	c.stick = Vector2(1, 0)
	run(s, c, 0.5)
	ok(s.forward().x > 0.3, "stick right turns right")
	s = empty()
	c.stick = Vector2(0, 1)
	run(s, c, 0.5)
	ok(s.forward().y > 0.3, "stick up climbs")
	run(s, c, 5.0)
	ok(s.pitch <= Sim.MAX_PITCH, "the ship never ends upside down")
	return true

func test_fuel_and_drift() -> bool:
	var s := empty()
	var c := Sim.Controls.new()
	run(s, c, Sim.FUEL_SECONDS + 1.0)
	ok(s.state == Sim.DRIFTING, "an empty tank means drifting, not losing")
	ok(has(s, "low_fuel") and has(s, "drift"), "low fuel warns first")
	s._add_pickup(s.pos + s.forward() * 20.0, Sim.FUEL)
	run(s, c, 0.5)
	ok(s.state == Sim.FLYING and s.fuel > 20.0, "fuel rescues a drifting ship")
	run(s, c, 40.0)
	ok(s.state == Sim.LOST and s.lost_to == "OUT OF FUEL", "drifting too long loses")
	return true

func test_boost_burns_more_per_mile() -> bool:
	var a := empty()
	var b := empty()
	var c := Sim.Controls.new()
	run(a, c, 10.0)
	c.boost = true
	run(b, c, 10.0)
	ok((100.0 - b.fuel) / b.pos.length() > (100.0 - a.fuel) / a.pos.length() * 1.15, "boost costs more per mile")
	return true

func test_direct_hit_and_graze() -> bool:
	var s := empty()
	rock(s, s.pos + s.forward() * 60.0)
	run(s, Sim.Controls.new(), 1.0)
	var direct := 100.0 - s.hull
	ok(direct > 20.0, "a direct hit hurts")
	s = empty()
	rock(s, s.pos + s.forward() * 60.0 + Vector3.RIGHT * 4.9)
	run(s, Sim.Controls.new(), 1.0)
	var graze := 100.0 - s.hull
	ok(graze > 0.0 and graze < direct * 0.6, "a graze hurts less (%s, %s)" % [graze, direct])
	return true

func test_fast_ship_cannot_skip_through() -> bool:
	for i in 20:
		var s := empty()
		s.speed = Sim.BOOST
		var c := Sim.Controls.new()
		c.boost = true
		rock(s, s.pos + s.forward() * (60.0 + i * 0.5), 2.2)
		run(s, c, 1.0)
		if s.hits != 1:
			ok(false, "boosting passed through a small rock")
			return true
	ok(true, "")
	return true

func test_near_miss() -> bool:
	var s := empty()
	rock(s, s.pos + s.forward() * 60.0 + Vector3.RIGHT * 11.0)
	run(s, Sim.Controls.new(), 1.0)
	ok(s.nears == 1 and s.hull == 100.0, "a close pass counts once")
	s.chain = 16.0
	ok(s.multiplier() == 5, "the multiplier stops at 5")
	rock(s, s.pos + s.forward() * 60.0)
	run(s, Sim.Controls.new(), 1.0)
	ok(s.multiplier() == 1, "a hit resets the multiplier")
	return true

func test_shooting() -> bool:
	var s := empty()
	var r := rock(s, s.pos + s.forward() * 300.0)
	r.kind = Sim.FUEL_ROCK
	var c := Sim.Controls.new()
	c.fire = true
	c.aim = r.pos + Vector3(4, 0, 0)
	run(s, c, 0.6)
	ok(s.kills == 1 and s.score > 0.0, "a shot destroys a small rock")
	ok(s.pickups.size() == 1, "a fuel rock leaves fuel")
	s = empty()
	r = rock(s, s.pos + s.forward() * 300.0 + Vector3(90, 0, 0))
	c.aim = s.pos + s.forward() * 300.0
	run(s, c, 0.6)
	ok(s.kills == 0, "aim help doesn't hit rocks far from the aim")
	return true

func test_cans_come_to_the_ship() -> bool:
	for speed: float in [Sim.CRUISE, Sim.BOOST]:
		for side: float in [30.0, 65.0, 180.0]:
			var s := empty()
			s.fuel = 50.0
			s.speed = speed
			var c := Sim.Controls.new()
			c.boost = speed == Sim.BOOST
			s._add_pickup(Vector3(side, 0, -300), Sim.FUEL)
			run(s, c, 3.0)
			var got := has(s, "pickup")
			ok(got == (side < 100.0), "speed %.0f, can %.0f to the side: taken %s" % [speed, side, got])
	return true

func test_shot_fuel_blows_up() -> bool:
	var s := empty()
	s._add_pickup(Vector3(0, 0, -420), Sim.FUEL)
	s.pickups[0].age = 5.0
	rock(s, Vector3(40, 0, -420))
	rock(s, Vector3(0, 70, -420), 12.0)
	rock(s, Vector3(-190, 0, -420))
	var c := Sim.Controls.new()
	c.fire = true
	c.aim = Vector3(0, 0, -420)
	run(s, c, 0.45)
	c.fire = false
	run(s, c, 0.6)
	ok(has(s, "fuel_boom") and s.pickups.is_empty(), "a shot blows up a fuel can")
	ok(s.kills == 2 and s.rocks.size() == 1, "the blast breaks near rocks, big ones too, not far ones (%d)" % s.kills)
	ok(s.hull == 100.0, "the blast doesn't hurt the ship")
	s = empty()
	s._add_pickup(Vector3(0, 0, -100), Sim.FUEL)
	s.pickups[0].age = 5.0
	run(s, c, 0.05)
	c.fire = true
	run(s, c, 1.0)
	ok(has(s, "pickup") and not has(s, "fuel_boom"), "a can on its way in is safe from shots")
	s = empty()
	for z: float in [-300.0, -370.0, -440.0]:
		s._add_pickup(Vector3(200, 0, z), Sim.FUEL)
		s.pickups[-1].age = 5.0
	s._blow_up(s.pickups[0])
	run(s, Sim.Controls.new(), 1.2)
	ok(s.events.filter(func(e): return e.t == "fuel_boom").size() == 3, "cans set each other off")
	return true

func test_rocks_cross_from_the_side() -> bool:
	var close := 0
	for i in 30:
		var s := empty(i + 1)
		s._cross(1)
		var r := s.rocks[0]
		ok(absf(r.vel.normalized().dot(s.forward())) < 0.1, "it flies across our way")
		ok(r.pos.distance_to(s.pos) < Sim.FIELD_R, "it starts inside the field")
		var least := 999.0
		for k in 300:
			s.step(1.0 / 60.0, Sim.Controls.new())
			if s.rocks.is_empty() or s.hits > 0:
				least = 0.0
				break
			least = minf(least, r.pos.distance_to(s.pos))
		if least < 30.0:
			close += 1
	ok(close >= 24, "most of them pass close (%d of 30)" % close)
	return true

func test_rocks_keep_their_speed() -> bool:
	var s := Sim.new(77)
	var was := {}
	var changed := 0
	for i in 900:
		s.step(1.0 / 60.0, Sim.Controls.new())
		s.hull = 100.0
		if s.hits > 0:       # a graze may push a rock; that isn't what is tested
			s.hits = 0
			was.clear()
		for r in s.rocks:
			if was.has(r.id) and r.age > 0.05 and not (was[r.id] as Vector3).is_equal_approx(r.vel):
				changed += 1
			was[r.id] = r.vel
	ok(changed == 0, "no rock changes speed by itself (%d did)" % changed)
	return true

func test_new_rocks_do_not_grow() -> bool:
	# Growing looks like rushing closer, and the end of it like braking.
	var s := empty()
	var r := rock(s, Vector3(0, 0, -500), 6.0)
	var first := View.rock_place(r, s.time).basis.get_scale().x
	run(s, Sim.Controls.new(), 0.7)
	var later := View.rock_place(r, s.time).basis.get_scale().x
	ok(first > 6.0 and is_equal_approx(first, later), "a new rock has its full size at once (%.2f, %.2f)" % [first, later])
	return true

func test_blast_moves_the_ship_unhurt() -> bool:
	for at: Vector3 in [Vector3(0, 0, -200), Vector3(-90, 0, -170), Vector3(60, 60, -260)]:
		var s := empty()
		s._add_pickup(at, Sim.FUEL)
		s._blow_up(s.pickups[0])
		while not has(s, "shoved") and s.time < 2.0:
			s.step(1.0 / 60.0, Sim.Controls.new())
		rock(s, s.pos + (s.velocity() + s.push) * 0.15)      # right in the way
		run(s, Sim.Controls.new(), 1.2)
		ok(has(s, "shoved"), "the wave reaches the ship")
		var off := Vector2(s.pos.x, s.pos.y).length()
		ok(off > 20.0, "and throws it aside (%.0f)" % off)
		ok(s.hull == 100.0, "without hurting it")
		ok(s.pos.z < -120.0 and s.push.length() < 20.0, "it flies on, and steadies")
		if at.x != 0.0:
			ok(signf(s.pos.x) == -signf(at.x), "it is thrown away from the blast")
	var far := empty()
	far._add_pickup(Vector3(0, 0, -900), Sim.FUEL)
	far._blow_up(far.pickups[0])
	run(far, Sim.Controls.new(), 1.5)
	ok(not has(far, "shoved"), "a far blast isn't felt")
	return true

func test_score_only_for_getting_closer() -> bool:
	var s := empty()
	s.yaw = PI
	run(s, Sim.Controls.new(), 5.0)
	ok(s.score == 0.0, "flying away earns nothing")
	return true

func test_arrival() -> bool:
	var s := empty()
	s.pos = s.planet_pos + Vector3(0, 0, s.planet_r + 340.0)
	s.best_gap = 100.0
	run(s, Sim.Controls.new(), 1.0)
	ok(s.state == Sim.ARRIVED and has(s, "arrived"), "reaching the planet wins")
	return true

func test_doing_nothing_loses() -> bool:
	var longest := 0.0
	for i in 12:
		var s := Sim.new(100 + i)
		while not s.over():
			s.step(1.0 / 60.0, Sim.Controls.new())
			s.events.clear()
		ok(s.state == Sim.LOST, "no input must lose")
		longest = maxf(longest, s.time)
	print("no input: lost after at most %.0f s" % longest)
	ok(longest < 45.0, "no input loses soon (%.0f s)" % longest)
	return true

## How often each kind of player should reach planet 1, in 10 flights.
const EXPECT := {0.0: [6, 10], 0.5: [8, 10], 1.0: [8, 10]}

func play_bot(skill: float) -> void:
	var won := 0
	var line := ""
	for i in 10:
		var s := Sim.new(200 + i)
		finish(s, Bot.new(skill, i))
		if s.state == Sim.ARRIVED:
			won += 1
		line += " %s%.0fs/h%.0f/f%.0f/k%d/n%d/hit%d" % ["W" if s.state == Sim.ARRIVED else "L", s.time, s.hull, s.fuel, s.kills, s.nears, s.hits]
	print("bot %.1f won %d of 10:%s" % [skill, won, line])
	ok(won >= EXPECT[skill][0] and won <= EXPECT[skill][1], "bot %.1f won %d, expected %s" % [skill, won, EXPECT[skill]])
