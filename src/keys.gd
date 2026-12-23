class_name Keys
extends RefCounted
## Which key or mouse button does what. Every action has two places; a code is a
## physical key, or a mouse button as a negative number, or 0 for none.

const ACTIONS := ["shoot", "boost", "slow", "up", "down", "left", "right", "pause", "sound", "full"]
const LABELS := {shoot = "SHOOT", boost = "BOOST", slow = "SLOW DOWN", up = "STEER UP", down = "STEER DOWN", left = "STEER LEFT", right = "STEER RIGHT", pause = "PAUSE", sound = "SOUND ON / OFF", full = "FULL SCREEN"}
const DEFAULTS := {
	shoot = [-MOUSE_BUTTON_LEFT, KEY_J], boost = [-MOUSE_BUTTON_RIGHT, KEY_SHIFT], slow = [KEY_SPACE, KEY_CTRL],
	up = [KEY_W, KEY_UP], down = [KEY_S, KEY_DOWN], left = [KEY_A, KEY_LEFT], right = [KEY_D, KEY_RIGHT],
	pause = [KEY_P, 0], sound = [KEY_M, 0], full = [KEY_F, KEY_F11],
}
const PAD := {shoot = "RIGHT TRIGGER", boost = "LEFT TRIGGER", slow = "B", pause = "START"}

var of := DEFAULTS.duplicate(true)

func reset() -> void:
	of = DEFAULTS.duplicate(true)

func down(action: String) -> bool:
	for code: int in of[action]:
		if code < 0 and Input.is_mouse_button_pressed(-code as MouseButton) or code > 0 and Input.is_physical_key_pressed(code as Key):
			return true
	return false

## The code of a key or button that was just pressed, 0 for anything else.
static func code_of(e: InputEvent) -> int:
	if e is InputEventKey:
		return (e as InputEventKey).physical_keycode
	if e is InputEventMouseButton:
		return -(e as InputEventMouseButton).button_index
	return 0

## The action it belongs to, or "".
func action_of(e: InputEvent) -> String:
	var code := code_of(e)
	if code != 0:
		for a: String in ACTIONS:
			if of[a].has(code):
				return a
	return ""

## Escape always pauses and the wheel can't be held, so they can't be given away.
static func allowed(code: int) -> bool:
	return code != 0 and code != KEY_ESCAPE and not (code <= -MOUSE_BUTTON_WHEEL_UP and code >= -MOUSE_BUTTON_WHEEL_RIGHT)

## If another action has it, the two swap. Returns what is wrong, or "": an
## action's only key can't be taken away without giving one back.
func bind(action: String, place: int, code: int) -> String:
	if not allowed(code):
		return "THAT ONE CAN'T BE USED"
	var old: int = of[action][place]
	for a: String in ACTIONS:
		var at: int = of[a].find(code)
		if at < 0:
			continue
		if old == 0 and a != action and of[a][1 - at] == 0:
			return "THAT IS THE ONLY KEY FOR: %s" % LABELS[a]
		of[a][at] = old
	of[action][place] = code
	for a: String in ACTIONS:       # an empty first place takes the second
		if of[a][0] == 0:
			of[a] = [of[a][1], 0]
	return ""

static func name_of(code: int) -> String:
	if code == 0:
		return "-"
	if code < 0:
		return {1: "LEFT BUTTON", 2: "RIGHT BUTTON", 3: "MIDDLE BUTTON"}.get(-code, "MOUSE BUTTON %d" % -code)
	var k := DisplayServer.keyboard_get_keycode_from_physical(code as Key) if DisplayServer.get_name() != "headless" else code
	return OS.get_keycode_string((k if k != 0 else code) as Key).to_upper()

## For the hints: what to press now.
func say(action: String, pad := false) -> String:
	return PAD[action] if pad and PAD.has(action) else name_of(of[action][0])

func save(c: ConfigFile) -> void:
	for a: String in ACTIONS:
		c.set_value("keys", a, of[a])

## Whatever is missing or makes no sense stays as it was.
func load(c: ConfigFile) -> void:
	reset()
	var seen := {}
	var read := {}
	for a: String in ACTIONS:
		var v: Variant = c.get_value("keys", a, of[a])
		if not (v is Array and v.size() == 2 and v[0] is int and v[1] is int and allowed(v[0]) and (v[1] == 0 or allowed(v[1]))):
			return
		for code: int in v:
			if code != 0 and seen.has(code):
				return
			seen[code] = true
		read[a] = [v[0], v[1]]
	of = read
