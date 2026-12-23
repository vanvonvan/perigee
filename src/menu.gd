class_name Menu
extends Control
## The pause menu, the settings and the keys. Mouse, keyboard or gamepad.

signal chosen(what: String)      # go_on, again, title, quit
signal changed

const PALE := Hud.PALE
const CYAN := Hud.CYAN
const GOLD := Hud.GOLD

var page := ""                   # "", paused, settings, keys
var keys: Keys
var set_ := {sound = 8, music = 7, invert = false, shake = 2, full = false}
var row := 0
var place := 0                   # which of an action's two keys
var waiting := false             # for the new key
var from := ""                   # the page the settings were opened from
var _note := ""
var _bold: Font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")
var _plain: Font = preload("res://assets/fonts/ChakraPetch-Medium.ttf")

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func open(p: String) -> void:
	if p == "settings" and page != "keys":
		from = page
	page = p
	row = 0
	place = 0
	waiting = false
	_note = ""
	queue_redraw()

func back() -> void:
	match page:
		"keys":
			open("settings")
			row = 5
		"settings":
			open(from)
		"paused":
			chosen.emit("go_on")
	queue_redraw()

func rows() -> Array:
	match page:
		"paused":
			return [["CONTINUE", ""], ["START AGAIN", ""], ["SETTINGS", ""], ["TITLE SCREEN", ""], ["QUIT", ""]]
		"settings":
			return [["SOUND", set_.sound], ["MUSIC", set_.music], ["UP AND DOWN", "SWAPPED" if set_.invert else "NORMAL"], ["SHAKING AND FLASHES", ["OFF", "HALF", "FULL"][set_.shake]], ["FULL SCREEN", "ON" if set_.full else "OFF"], ["CHOOSE KEYS", ""], ["BACK", ""]]
		"keys":
			var r := []
			for a: String in Keys.ACTIONS:
				r.append([Keys.LABELS[a], [Keys.name_of(keys.of[a][0]), Keys.name_of(keys.of[a][1])]])
			return r + [["BACK TO THE FIRST KEYS", ""], ["BACK", ""]]
	return []

const WIDE := 760.0
func _high() -> float:
	return 46.0 if page == "keys" else 58.0

func box(i: int) -> Rect2:
	var n := rows().size()
	return Rect2(size.x * 0.5 - WIDE * 0.5, size.y * 0.54 - n * _high() * 0.5 + i * _high(), WIDE, _high() - 8.0)

## One of the two keys of a row.
func slot(i: int, k: int) -> Rect2:
	var b := box(i)
	return Rect2(b.position.x + 310.0 + k * 225.0, b.position.y + 4.0, 215.0, b.size.y - 8.0)

func take(e: InputEvent) -> void:
	queue_redraw()
	if waiting:
		_take_key(e)
		return
	if e is InputEventMouseMotion:
		_point((e as InputEventMouseMotion).position)
		if (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
			_slide((e as InputEventMouseMotion).position)
		return
	if not e.is_pressed():
		return
	var n := rows().size()
	if e is InputEventMouseButton:
		var at := (e as InputEventMouseButton).position
		if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and _point(at) and not _slide(at):
			_do()
		return
	var step := Vector2i.ZERO
	var yes := false
	if e is InputEventKey:
		match (e as InputEventKey).physical_keycode:
			KEY_UP, KEY_W: step.y = -1
			KEY_DOWN, KEY_S: step.y = 1
			KEY_LEFT, KEY_A: step.x = -1
			KEY_RIGHT, KEY_D: step.x = 1
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: yes = not e.is_echo()
			KEY_ESCAPE:
				if not e.is_echo():
					back()
				return
			KEY_R:
				if page == "paused":
					chosen.emit("again")
				return
	elif e is InputEventJoypadButton:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_UP: step.y = -1
			JOY_BUTTON_DPAD_DOWN: step.y = 1
			JOY_BUTTON_DPAD_LEFT: step.x = -1
			JOY_BUTTON_DPAD_RIGHT: step.x = 1
			JOY_BUTTON_A: yes = true
			JOY_BUTTON_B, JOY_BUTTON_START:
				back()
				return
	row = posmod(row + step.y, n)
	if step.x != 0:
		_adjust(step.x)
	if yes:
		_do()

func _point(at: Vector2) -> bool:
	for i in rows().size():
		if box(i).has_point(at):
			row = i
			if page == "keys":
				place = int(at.x >= slot(i, 1).position.x)
			return true
	return false

## On the bars of the two volumes: straight to where the mouse is.
func _slide(at: Vector2) -> bool:
	if page != "settings" or row > 1:
		return false
	var bar := slot(row, 0)
	if at.x < bar.position.x - 30.0:
		return false
	var v := clampi(roundi((at.x - bar.position.x) / 320.0 * 10.0), 0, 10)
	var what: String = ["sound", "music"][row]
	if set_[what] != v:
		set_[what] = v
		changed.emit()
	return true

func _adjust(by: int) -> void:
	if page == "keys":
		place = clampi(place + by, 0, 1)
	if page != "settings":
		return
	match row:
		0: set_.sound = clampi(set_.sound + by, 0, 10)
		1: set_.music = clampi(set_.music + by, 0, 10)
		2: set_.invert = not set_.invert
		3: set_.shake = clampi(set_.shake + by, 0, 2)
		4: set_.full = not set_.full
	if row < 5:
		changed.emit()

func _do() -> void:
	var n := rows().size()
	match page:
		"paused":
			if row == 2:
				open("settings")
			else:
				chosen.emit(["go_on", "again", "", "title", "quit"][row])
		"settings":
			match row:
				2, 4: _adjust(1)
				3:
					set_.shake = posmod(set_.shake - 1, 3)
					changed.emit()
				5: open("keys")
				6: back()
		"keys":
			_note = ""
			if row == n - 1:
				back()
			elif row == n - 2:
				keys.reset()
				_note = "THE FIRST KEYS ARE BACK"
				changed.emit()
			else:
				waiting = true

func _take_key(e: InputEvent) -> void:
	if not e.is_pressed() or e.is_echo() or e is InputEventMouseMotion:
		return
	var code := Keys.code_of(e)
	if code == 0:
		return
	waiting = false
	if code == KEY_ESCAPE:
		return
	_note = keys.bind(Keys.ACTIONS[row], place, code)
	if _note == "":
		changed.emit()

func _write(at: Vector2, words: String, big: int, tint: Color, align := -1, font: Font = null) -> void:
	var f := font if font else _bold
	var w := f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	draw_string(f, at - Vector2(w * 0.5 * (align + 1), 0), words, HORIZONTAL_ALIGNMENT_LEFT, -1, big, tint)

func _draw() -> void:
	if page == "":
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.005, 0.01, 0.03, 0.78))
	var r := rows()
	var mid := size.x * 0.5
	_write(Vector2(mid, box(0).position.y - 42.0), {paused = "PAUSED", settings = "SETTINGS", keys = "KEYS"}[page], 64, PALE, 0)
	for i in r.size():
		var b := box(i)
		var on := i == row
		draw_rect(b, Color(0.05, 0.13, 0.22, 0.9) if on else Color(0.02, 0.05, 0.11, 0.75))
		if on:
			draw_rect(Rect2(b.position, Vector2(4, b.size.y)), CYAN)
		var base := b.position.y + b.size.y * 0.5 + 9.0
		var tint := PALE if on else Color(PALE, 0.75)
		if r[i][1] is String and r[i][1] == "":
			_write(Vector2(mid, base), r[i][0], 26, tint, 0)
			continue
		_write(Vector2(b.position.x + 26, base), r[i][0], 24, tint)
		if r[i][1] is int:
			var bar := slot(i, 0)
			for k in 10:
				draw_rect(Rect2(bar.position.x + k * 32.0, bar.get_center().y - 9.0, 27, 18), Color(CYAN, 0.95 if k < r[i][1] else 0.14))
			_write(Vector2(b.end.x - 26, base), str(r[i][1]) if r[i][1] > 0 else "OFF", 24, tint, 1)
		elif r[i][1] is Array:
			for k in 2:
				var s := slot(i, k)
				var here := on and k == place
				draw_rect(s, Color(CYAN, 0.20 if here else 0.06))
				if here:
					draw_rect(s, CYAN, false, 2.0)
				var ask := here and waiting
				var words: String = "PRESS A KEY" if ask else r[i][1][k]
				var big := 21
				while big > 12 and _bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > s.size.x - 14.0:
					big -= 1
				_write(Vector2(s.get_center().x, s.get_center().y + 7.0), words, big, GOLD if ask else tint, 0)
		else:
			_write(Vector2(b.end.x - 26, base), "<  %s  >" % r[i][1], 24, CYAN if on else Color(CYAN, 0.75), 1)
	var foot := {paused = "", settings = "MUSIC AND SOUND CHANGE AT ONCE", keys = "CLICK A PLACE, THEN PRESS THE NEW KEY OR MOUSE BUTTON.  ESC ALWAYS PAUSES.  A GAMEPAD WORKS TOO."}
	_write(Vector2(mid, box(r.size() - 1).end.y + 38.0), _note if _note != "" else foot[page], 19, GOLD if _note != "" else Color(PALE, 0.7), 0, _plain)
