extends Node
## Per-player input. Player 0 is the father, player 1 the son (co-op).
## Keyboard + mouse and controllers are read directly so two controllers can play at once.

signal device_changed(player: int, is_pad: bool)
signal pads_changed

const ACTIONS := ["attack", "heavy", "dodge", "block", "jump", "interact", "call", "command", "heal", "lock_on", "sprint", "pause", "hint"]
const ACTION_NAMES := {
	"attack": "Light attack", "heavy": "Heavy attack", "dodge": "Dodge roll", "block": "Block",
	"jump": "Jump / climb", "interact": "Interact", "call": "Call Luka", "command": "Luka shoots", "heal": "Use healing herbs", "lock_on": "Lock on",
	"sprint": "Sprint", "pause": "Pause", "hint": "Hint",
}
# keyboard: KEY_* or "mN" for mouse buttons. pad: JOY_BUTTON_* or "a4"/"a5" for triggers.
const DEFAULT_KEYS := {
	"attack": "m1", "heavy": "m2", "dodge": KEY_SHIFT, "block": KEY_Q, "jump": KEY_SPACE, "interact": KEY_E,
	"call": KEY_F, "command": KEY_R, "heal": KEY_C, "lock_on": KEY_TAB, "sprint": KEY_CTRL, "pause": KEY_ESCAPE, "hint": KEY_H,
}
const DEFAULT_PAD := {
	"attack": JOY_BUTTON_RIGHT_SHOULDER, "heavy": "a5", "dodge": JOY_BUTTON_B, "block": JOY_BUTTON_LEFT_SHOULDER,
	"jump": JOY_BUTTON_A, "interact": JOY_BUTTON_Y, "call": JOY_BUTTON_DPAD_UP, "command": JOY_BUTTON_X, "heal": JOY_BUTTON_DPAD_DOWN, "lock_on": JOY_BUTTON_RIGHT_STICK,
	"sprint": JOY_BUTTON_LEFT_STICK, "pause": JOY_BUTTON_START, "hint": JOY_BUTTON_BACK,
}
const DEADZONE := 0.18

var keys := DEFAULT_KEYS.duplicate()
var pad := DEFAULT_PAD.duplicate()
var players := 1
var pad_of := [-2, -2]        # -2: any pad (single player), -1: none, >=0: a specific pad
var uses_kb := [true, false]
var last_pad := [false, false]
var _cur := [{}, {}]
var _prev := [{}, {}]
var _mouse := Vector2.ZERO
var _mouse_frame := Vector2.ZERO
var gameplay := false         # true while mouse look is active
var rebinding := ""           # action being rebound ("" none)
var rebinding_pad := false
signal rebound(action: String)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100
	Input.joy_connection_changed.connect(func(_d, _c): pads_changed.emit())
	_add_menu_buttons()

func _add_menu_buttons() -> void:
	## Godot 4.7 has no controller button for "accept" and "back" in menus: add Cross/A and Circle/B,
	## and let the D-pad and the left stick move through menus on every controller.
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.device = -1
		e.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], e):
			InputMap.action_add_event(pair[0], e)

func sony() -> bool:
	## A PlayStation controller (DualSense / DualShock) is connected: show its button names.
	for d in Input.get_connected_joypads():
		var n := Input.get_joy_name(d).to_lower()
		if n.contains("dualsense") or n.contains("ps5") or n.contains("ps4") or n.contains("dualshock") or n.contains("playstation") or n.contains("sony"):
			return true
	return false

func pads() -> Array:
	return Input.get_connected_joypads()

func setup_players(count: int) -> void:
	players = count
	var p := pads()
	if count == 1:
		pad_of = [-2, -1]
		uses_kb = [true, false]
	else:
		if p.size() >= 2:
			pad_of = [p[0], p[1]]
			uses_kb = [true, false]
		elif p.size() == 1:
			pad_of = [-1, p[0]]
			uses_kb = [true, false]
		else:
			pad_of = [-1, -1]
			uses_kb = [true, true]

func _input(event: InputEvent) -> void:
	if rebinding != "":
		_try_rebind(event)
		return
	if _is_fullscreen_toggle(event):
		get_viewport().set_input_as_handled()
		Game.set_setting("fullscreen", not bool(Game.settings.fullscreen))
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += event.relative
	if event is InputEventKey or event is InputEventMouseButton:
		if last_pad[0]:
			last_pad[0] = false
			device_changed.emit(0, false)
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		var who := player_of_pad(event.device)
		if who >= 0 and not last_pad[who]:
			last_pad[who] = true
			device_changed.emit(who, true)

## F11, Alt+Enter, or Cmd+Ctrl+F on a Mac: switch between full screen and a window.
func _is_fullscreen_toggle(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return false
	if k.keycode == KEY_F11:
		return true
	if k.alt_pressed and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER):
		return true
	return k.keycode == KEY_F and k.meta_pressed and k.ctrl_pressed

func player_of_pad(dev: int) -> int:
	if pad_of[0] == -2 or pad_of[0] == dev:
		return 0
	if players > 1 and pad_of[1] == dev:
		return 1
	return -1

func _process(_delta: float) -> void:
	_mouse_frame = _mouse
	_mouse = Vector2.ZERO
	for p in range(2):
		_prev[p] = _cur[p]
		var d := {}
		for a in ACTIONS:
			d[a] = _raw(p, a)
		_cur[p] = d

func _pad_list(p: int) -> Array:
	if p >= players:
		return []
	if pad_of[p] == -2:
		return pads()
	if pad_of[p] >= 0:
		return [pad_of[p]]
	return []

var frozen := false           # debug renders: ignore all input

func _raw(p: int, a: String) -> bool:
	if p >= players or frozen:
		return false
	if uses_kb[p] and gameplay_keys_allowed(p):
		var k = keys[a]
		if k is String and k.begins_with("m"):
			if Input.is_mouse_button_pressed(int(k.substr(1))):
				return true
		elif k is int and Input.is_physical_key_pressed(k):
			return true
	for dev in _pad_list(p):
		var b = pad[a]
		if b is String and b.begins_with("a"):
			if Input.get_joy_axis(dev, int(b.substr(1))) > 0.5:
				return true
		elif b is int and Input.is_joy_button_pressed(dev, b):
			return true
	return false

func gameplay_keys_allowed(p: int) -> bool:
	# In keyboard-only co-op both players can't share one keyboard sensibly: player 2 then uses IJKL etc.
	return true

func pressed(p: int, a: String) -> bool:
	return _cur[p].get(a, false)

func just_pressed(p: int, a: String) -> bool:
	return _cur[p].get(a, false) and not _prev[p].get(a, false)

func just_released(p: int, a: String) -> bool:
	return not _cur[p].get(a, false) and _prev[p].get(a, false)

func move(p: int) -> Vector2:
	var v := Vector2.ZERO
	if p >= players:
		return v
	if uses_kb[p]:
		if players > 1 and p == 1 and uses_kb[0]:
			v = Vector2(_k(KEY_L) - _k(KEY_J), _k(KEY_K) - _k(KEY_I))
		else:
			v = Vector2(_k(KEY_D) - _k(KEY_A), _k(KEY_S) - _k(KEY_W))
	for dev in _pad_list(p):
		var s := Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		if s.length() > DEADZONE:
			v += s.normalized() * inverse_lerp(DEADZONE, 1.0, minf(s.length(), 1.0))
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP):
			v.y -= 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN):
			v.y += 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT):
			v.x -= 1
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT):
			v.x += 1
	return v.limit_length(1.0)

func look(p: int, delta: float) -> Vector2:
	var sens: float = Game.settings.sensitivity
	var v := Vector2.ZERO
	if p >= players:
		return v
	if uses_kb[p] and p == 0:
		v += _mouse_frame * 0.0024 * sens
	for dev in _pad_list(p):
		var s := Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y))
		if s.length() > DEADZONE:
			var m := inverse_lerp(DEADZONE, 1.0, minf(s.length(), 1.0))
			v += s.normalized() * m * m * 3.2 * sens * delta
	if Game.settings.invert_y:
		v.y = -v.y
	return v

func _k(code: int) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) else 0.0

func is_pad(p: int) -> bool:
	return last_pad[p] or (not uses_kb[p])

func vibrate(p: int, weak: float, strong: float, secs: float) -> void:
	if not Game.settings.vibration:
		return
	for dev in _pad_list(p):
		Input.start_joy_vibration(dev, weak, strong, secs)

# ------------------------------------------------------------------ labels & rebinding
func key_label(a: String) -> String:
	var k = keys[a]
	if k is String:
		return {"m1": "Left click", "m2": "Right click", "m3": "Middle click", "m4": "Mouse 4", "m5": "Mouse 5"}.get(k, k)
	return OS.get_keycode_string(k)

func pad_label(a: String) -> String:
	var b = pad[a]
	if sony():
		if b is String:
			return {"a4": "L2", "a5": "R2"}.get(b, b)
		return {JOY_BUTTON_A: "✕", JOY_BUTTON_B: "○", JOY_BUTTON_X: "□", JOY_BUTTON_Y: "△", JOY_BUTTON_LEFT_SHOULDER: "L1",
			JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_START: "Options",
			JOY_BUTTON_BACK: "Create", JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
			JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right", JOY_BUTTON_GUIDE: "PS", JOY_BUTTON_TOUCHPAD: "Touchpad"}.get(b, "Button %d" % b)
	if b is String:
		return {"a4": "LT", "a5": "RT"}.get(b, b)
	return {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB",
		JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_START: "Start",
		JOY_BUTTON_BACK: "Back", JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
		JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right", JOY_BUTTON_GUIDE: "Guide"}.get(b, "Button %d" % b)

func label(p: int, a: String) -> String:
	return pad_label(a) if is_pad(p) else key_label(a)

func start_rebind(a: String, for_pad: bool) -> void:
	rebinding = a
	rebinding_pad = for_pad

func _try_rebind(event: InputEvent) -> void:
	var a := rebinding
	if not event.is_pressed():
		return
	if rebinding_pad:
		if event is InputEventJoypadButton:
			pad[a] = event.button_index
		elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and event.axis_value > 0.6:
			pad[a] = "a%d" % event.axis
		elif event is InputEventKey and event.physical_keycode == KEY_ESCAPE:
			pass
		else:
			return
	else:
		if event is InputEventKey:
			if event.physical_keycode == KEY_ESCAPE and a != "pause":
				pass
			else:
				keys[a] = event.physical_keycode
		elif event is InputEventMouseButton:
			keys[a] = "m%d" % event.button_index
		else:
			return
	rebinding = ""
	get_viewport().set_input_as_handled()
	rebound.emit(a)

func reset_bindings() -> void:
	keys = DEFAULT_KEYS.duplicate()
	pad = DEFAULT_PAD.duplicate()

func save_bindings(cf: ConfigFile) -> void:
	for a in ACTIONS:
		cf.set_value("keys", a, keys[a])
		cf.set_value("pad", a, pad[a])

func load_bindings(cf: ConfigFile) -> void:
	for a in ACTIONS:
		keys[a] = cf.get_value("keys", a, keys[a])
		pad[a] = cf.get_value("pad", a, pad[a])
	# older saves had "Luka shoots" on F: F now calls Luka, shooting moves to R
	if not cf.has_section_key("keys", "call") and keys.command == KEY_F:
		keys.command = KEY_R
		keys.call = KEY_F
