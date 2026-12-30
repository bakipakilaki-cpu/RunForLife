class_name Keys
## Which key does what. The player can change them; Esc and the sticks of a controller always stay the same.

## [action, text, key, controller button]. A mouse button is a key below zero. -1: no controller button, there is the stick.
const LIST := [
	["go_forward", "Walk forward", KEY_W, -1], ["go_back", "Walk back", KEY_S, -1], ["go_left", "Walk left", KEY_A, -1], ["go_right", "Walk right", KEY_D, -1],
	["use", "Do a job, ring the bell, ride", KEY_E, JOY_BUTTON_A], ["catch", "Catch (Impostor), push a box (ghost)", KEY_Q, JOY_BUTTON_X],
	["find", "Tell everybody about a scarf", KEY_R, JOY_BUTTON_Y], ["powers", "Break something (Impostor)", KEY_F, JOY_BUTTON_LEFT_SHOULDER]]
const ARROWS := {"go_forward": KEY_UP, "go_back": KEY_DOWN, "go_left": KEY_LEFT, "go_right": KEY_RIGHT}      # they walk too, as long as nothing else wants them
const STICKS := {"go_forward": [JOY_AXIS_LEFT_Y, -1.0], "go_back": [JOY_AXIS_LEFT_Y, 1.0], "go_left": [JOY_AXIS_LEFT_X, -1.0], "go_right": [JOY_AXIS_LEFT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0], "look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0]}
const MOUSE := {MOUSE_BUTTON_LEFT: "Left mouse button", MOUSE_BUTTON_RIGHT: "Right mouse button", MOUSE_BUTTON_MIDDLE: "Middle mouse button", MOUSE_BUTTON_XBUTTON1: "Mouse button 4", MOUSE_BUTTON_XBUTTON2: "Mouse button 5"}
const BUTTONS := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_BACK: "Select", JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down", JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right"}

static var key := {}                # action -> key or mouse button
static var button := {}             # action -> controller button
static var pad := false             # the player uses a controller right now, so the hints name its buttons
static var turn := 1.0              # how fast the mouse and the stick turn the camera

static func setup() -> void:
	for a: String in LIST.map(func(l: Array) -> String: return l[0]) + STICKS.keys() + ["game_menu"]:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.2)
	for a: String in STICKS:
		var e := InputEventJoypadMotion.new()
		e.axis = STICKS[a][0]
		e.axis_value = STICKS[a][1]
		InputMap.action_add_event(a, e)
	_give("game_menu", KEY_ESCAPE, JOY_BUTTON_START)
	turn = speed() / 5.0
	for l: Array in LIST:
		key[l[0]] = Prefs.read("keys", l[0], int(l[2]))
		if l[3] >= 0:
			button[l[0]] = Prefs.read("controller", l[0], int(l[3]))
	_apply()

static func speed() -> int:
	return clampi(Prefs.read("keys", "mouse", 5), 1, 10)

static func set_speed(v: int) -> void:
	Prefs.write("keys", "mouse", clampi(v, 1, 10))
	turn = speed() / 5.0

static func _give(a: String, k: int, b := -1) -> void:
	if k > 0:
		var e := InputEventKey.new()
		e.physical_keycode = k as Key
		InputMap.action_add_event(a, e)
	elif k < 0:
		var e := InputEventMouseButton.new()
		e.button_index = -k as MouseButton
		InputMap.action_add_event(a, e)
	if b >= 0:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		InputMap.action_add_event(a, e)

static func _apply() -> void:
	for l: Array in LIST:
		var a: String = l[0]
		for e in InputMap.action_get_events(a):
			if not e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)
		_give(a, key[a], button.get(a, -1))
		if ARROWS.has(a) and not key.values().has(int(ARROWS[a])):
			_give(a, ARROWS[a])

## A new key or button for one action. If another action has it already, the two change places. False: this one cannot be used.
static func change(a: String, e: InputEvent) -> bool:
	var to := {}
	var what := 0
	if e is InputEventKey:
		what = e.physical_keycode if e.physical_keycode else e.keycode
		if what in [0, KEY_ESCAPE]:
			return false
		to = key
	elif e is InputEventMouseButton:
		if not MOUSE.has(e.button_index):
			return false
		what = -e.button_index
		to = key
	elif e is InputEventJoypadButton:
		if not BUTTONS.has(e.button_index) or e.button_index == JOY_BUTTON_B or not button.has(a):      # B always means back
			return false
		what = e.button_index
		to = button
	else:
		return false
	for o: String in to:
		if to[o] == what:
			to[o] = to[a]
	to[a] = what
	for o: String in to:
		Prefs.write("keys" if to == key else "controller", o, int(to[o]))
	_apply()
	return true

static func reset() -> void:
	for l: Array in LIST:
		key[l[0]] = int(l[2])
		Prefs.write("keys", l[0], int(l[2]))
		if l[3] >= 0:
			button[l[0]] = int(l[3])
			Prefs.write("controller", l[0], int(l[3]))
	_apply()

static func key_name(k: int) -> String:
	if k < 0:
		return TranslationServer.translate(MOUSE.get(-k, "?"))
	var here := k                   # the letter that is printed on this keyboard at that place
	if DisplayServer.get_name() != "headless":
		here = DisplayServer.keyboard_get_keycode_from_physical(k as Key)
	return TranslationServer.translate(OS.get_keycode_string((here if here else k) as Key))

static func button_name(b: int) -> String:
	return TranslationServer.translate(BUTTONS.get(b, "?"))

## The name for a hint on the screen: of the key, or of the button when the player holds a controller.
static func hint(a: String) -> String:
	if a == "stop":
		return "B" if pad else "Esc"
	return button_name(button[a]) if pad and button.has(a) else key_name(key[a])

## "Hold {use} or the mouse button." -> "Hold E or the mouse button."
static func say(text: String) -> String:
	for a: String in ["use", "catch", "find", "powers", "stop"]:
		text = text.replace("{%s}" % a, hint(a))
	return text

static func watch(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		pad = true
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.relative.length() > 4.0):
		pad = false
