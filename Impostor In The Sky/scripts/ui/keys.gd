extends Control
## Every player can choose the own keys here. Opened from the settings.

var main: Node
var from_round := false

var _rows := {}                     # action -> [key button, controller button or null]
var _wait := ""                     # this action waits for a new key ...
var _for_pad := false               # ... or for a controller button
var _note: Label
var _since := 0.0

func _ready() -> void:
	if from_round:
		main.shade(self)
	add_child(Kit.panel(Rect2(260, 110, 1400, 850)))
	add_child(Kit.title(tr("Keys"), 960, 46))
	add_child(Kit.label(tr("Keyboard and mouse"), 28, Kit.CREAM, Rect2(860, 158, 370, 44), HORIZONTAL_ALIGNMENT_CENTER))
	add_child(Kit.label(tr("Controller"), 28, Kit.CREAM, Rect2(1254, 158, 346, 44), HORIZONTAL_ALIGNMENT_CENTER))
	var y := 208
	for l: Array in Keys.LIST:
		add_child(Kit.label(tr(l[1]), 28, Kit.WHITE, Rect2(320, y, 530, 62)))
		var row := [Kit.button("", "second", _ask.bind(l[0], false), Rect2(860, y, 370, 62), 26), null]
		add_child(row[0])
		if l[3] >= 0:
			row[1] = Kit.button("", "second", _ask.bind(l[0], true), Rect2(1254, y, 346, 62), 26)
			add_child(row[1])
		else:
			add_child(Kit.label(tr("Left stick"), 26, Kit.SOFT, Rect2(1254, y, 346, 62), HORIZONTAL_ALIGNMENT_CENTER))
		_rows[l[0]] = row
		y += 74
	_note = Kit.label("", 26, Kit.CREAM, Rect2(320, 802, 1280, 44), HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_note)
	add_child(Kit.button(tr("Back"), "main", back, Rect2(320, 858, 620, 78), 34))
	add_child(Kit.button(tr("The usual keys"), "second", func() -> void:
		Keys.reset()
		refresh(), Rect2(980, 858, 620, 78), 30))
	refresh()
	focus_first()

func focus_first() -> void:
	(_rows.go_forward[0] as Button).grab_focus()

func refresh() -> void:
	for a: String in _rows:
		_rows[a][0].text = tr("Press a key...") if a == _wait and not _for_pad else Keys.key_name(Keys.key[a])
		_rows[a][0].modulate = Color(1.0, 0.92, 0.6) if a == _wait and not _for_pad else Color.WHITE
		if _rows[a][1]:
			_rows[a][1].text = tr("Press a button...") if a == _wait and _for_pad else Keys.button_name(Keys.button[a])
			_rows[a][1].modulate = Color(1.0, 0.92, 0.6) if a == _wait and _for_pad else Color.WHITE
	_note.text = tr("Choose one and press the new key. The arrow keys always walk too.") if _wait == "" else tr("Esc: leave it as it is.")

func _ask(a: String, pad: bool) -> void:
	_wait = a
	_for_pad = pad
	_since = Net.now()
	refresh()

func _input(e: InputEvent) -> void:
	if _wait == "" or not (e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not e.is_pressed() or e.is_echo() or Net.now() - _since < 0.15:
		return
	var stop: bool = (e is InputEventKey and e.physical_keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.button_index in [JOY_BUTTON_B, JOY_BUTTON_START])
	if not stop:
		if (e is InputEventJoypadButton) != _for_pad or not Keys.change(_wait, e):
			_note.text = tr("This one does not work here. Try another one.")
			return
		Sound.play("good")
	_wait = ""
	refresh()

func back() -> void:
	main.settings(from_round, "keys")
