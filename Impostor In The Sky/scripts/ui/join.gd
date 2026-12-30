extends Control
## Join room: six big number boxes. Works with the keyboard, the mouse and a controller.

var main: Node
var first := ""
var digits: Array[int] = [-1, -1, -1, -1, -1, -1]
var at := 0

var _boxes: Array[Button] = []
var _go: Button
var _back_btn: Button
var _note: Label
var _busy := false

func _ready() -> void:
	add_child(Kit.panel(Rect2(400, 220, 1120, 640)))
	add_child(Kit.title(tr("Join room"), 960, 152))
	add_child(Kit.label(tr("Type the 6-digit number from your friend."), 32, Kit.WHITE, Rect2(460, 300, 1000, 60), HORIZONTAL_ALIGNMENT_CENTER))
	for i in 6:
		var b := Kit.button("", "second", func() -> void: at = i, Rect2(525 + i * 142 + (26 if i > 2 else 0), 390, 124, 150), 90)
		for s: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, Kit.style(Kit.WHITE, Color("8fc3cf"), 6, 14))
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, Kit.INK)
		b.focus_entered.connect(func() -> void: at = i)
		add_child(b)
		_boxes.append(b)
	_note = Kit.label("", 32, Kit.CREAM, Rect2(460, 566, 1000, 100), HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_note)
	_back_btn = Kit.button(tr("Back"), "second", back, Rect2(596, 710, 260, 92), 36)
	add_child(_back_btn)
	_go = Kit.button(tr("Join"), "main", _join, Rect2(884, 710, 440, 92), 40)
	add_child(_go)
	add_child(Kit.label(tr("Controller: up and down change the number."), 26, Kit.WHITE, Rect2(400, 910, 1120, 50), HORIZONTAL_ALIGNMENT_CENTER))
	put(first)
	if first != "":
		_join()

func put(number: String) -> void:
	var clean := ""
	for c in number:
		if c >= "0" and c <= "9":
			clean += c
	for i in 6:
		digits[i] = int(clean[i]) if i < clean.length() else -1
	at = mini(clean.length(), 5)
	_draw_digits()

func number() -> String:
	return "".join(digits.map(func(d: int) -> String: return "" if d < 0 else str(d)))

func focus_first() -> void:
	_draw_digits()

func back() -> void:
	Net.leave()
	main.menu()

func _draw_digits() -> void:
	for i in 6:
		_boxes[i].text = str(digits[i]) if digits[i] >= 0 else ""
	_go.disabled = _busy or number().length() < 6
	if _busy:
		_back_btn.grab_focus()
	elif _go.disabled:
		_boxes[at].grab_focus()
	else:
		_go.grab_focus()

func _input(e: InputEvent) -> void:
	if _busy or main._box or not e.is_pressed():
		return
	if e is InputEventKey:
		var k: int = e.unicode
		if k >= 48 and k <= 57:
			digits[at] = k - 48
			at = mini(at + 1, 5)
		elif e.keycode == KEY_BACKSPACE:
			if digits[at] < 0 and at > 0:
				at -= 1
			digits[at] = -1
		elif e.keycode == KEY_V and e.is_command_or_control_pressed():
			put(DisplayServer.clipboard_get())
		else:
			return
	elif e is InputEventJoypadButton and _boxes[at].has_focus() and e.button_index in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		digits[at] = posmod(digits[at] + (1 if e.button_index == JOY_BUTTON_DPAD_UP else -1), 10) if digits[at] >= 0 else 0
		_boxes[at].text = str(digits[at])
		_go.disabled = number().length() < 6
		get_viewport().set_input_as_handled()
		return
	else:
		return
	_note.text = ""
	get_viewport().set_input_as_handled()
	_draw_digits()

func _join() -> void:
	if _busy or number().length() < 6:
		return
	_busy = true
	_note.text = tr("Connecting...")
	_draw_digits()
	var r: Dictionary = await Net.join_room(number())
	if not is_inside_tree() or str(r.get("error", "")) == "cancelled":
		return
	_busy = false
	if not r.has("error"):
		main.lobby()
		return
	var why := str(r.error)
	_note.text = main.problem_text(why, int(r.get("seconds", 0)))
	if why == "connect":
		_note.text += "\n" + tr("Some internet connections cannot reach each other. Try again.")
	if why == "wrong":
		digits.fill(-1)
		at = 0
	_draw_digits()
