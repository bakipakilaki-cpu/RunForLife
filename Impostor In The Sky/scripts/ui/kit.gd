class_name Kit
## The look of the approved menu design: painted wood signs with brass edges, big warm buttons.
## (Design: "Impostor In The Sky game menus". Its fonts, Bevan and Barlow, are not in the game yet.)

const WOOD := Color("17465a")
const BRASS := Color("d09a3a")
const LAMP := Color("ffc94d")
const CREAM := Color("ffe2a0")
const WHITE := Color("f6f9f7")
const SOFT := Color("d5e7ea")
const INK := Color("16283a")

static func style(bg: Color, edge: Color, width := 4, radius := 14, drop := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 20
	s.content_margin_right = 20
	if drop > 0:
		s.shadow_color = Color(0.07, 0.09, 0.16, 0.45)
		s.shadow_size = 2
		s.shadow_offset = Vector2(0, drop)
	return s

static func slim(s: StyleBoxFlat) -> StyleBoxFlat:
	s.content_margin_left = 4
	s.content_margin_right = 4
	return s

static func panel(at: Rect2, bg := WOOD) -> Panel:
	var p := Panel.new()
	p.position = at.position
	p.size = at.size
	p.add_theme_stylebox_override("panel", style(bg, BRASS, 7, 18, 14))
	return p

static func label(text: String, size := 30, color := WHITE, at := Rect2(), align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = at.position
	if at.size != Vector2.ZERO:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size = at.size
		l.set_meta("place", at.size)     # tests: a label grows when its text is too long
	return l

static func title(text: String, center_x: float, y: float) -> Label:
	var l := label(text, 64, CREAM)
	var s := style(Color("8a4f28"), BRASS, 7, 16, 8)
	s.content_margin_left = 54
	s.content_margin_right = 54
	s.content_margin_top = 10
	s.content_margin_bottom = 14
	l.add_theme_stylebox_override("normal", s)
	l.position = Vector2(center_x, y)
	l.resized.connect(func() -> void: l.position.x = center_x - l.size.x / 2.0)
	return l

## kind: main (warm), second (blue), danger (red)
static func button(text: String, kind: String, act: Callable, at := Rect2(), size := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.position = at.position
	b.custom_minimum_size = at.size
	b.size = at.size
	b.add_theme_font_size_override("font_size", size)
	var look: Array = {"main": [LAMP, Color("8a5a16"), Color("2b1a06")], "second": [Color("246078"), Color("8fc3cf"), Color.WHITE], "danger": [Color("b3362a"), Color("f0a596"), Color.WHITE]}[kind]
	b.add_theme_stylebox_override("normal", style(look[0], look[1], 4, 14, 6))
	b.add_theme_stylebox_override("hover", style((look[0] as Color).lightened(0.12), Color.WHITE, 4, 14, 6))
	b.add_theme_stylebox_override("pressed", style((look[0] as Color).darkened(0.12), look[1], 4, 14))
	b.add_theme_stylebox_override("disabled", style(Color("56636d"), Color("93a0a9"), 4, 14))
	var f := style(Color.TRANSPARENT, Color.WHITE, 6, 20)
	f.draw_center = false
	f.set_expand_margin_all(10)
	b.add_theme_stylebox_override("focus", f)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, look[2])
	b.add_theme_color_override("font_disabled_color", Color.WHITE)
	if at.size.x > 0 and at.size.x < 100:      # small square buttons
		for st: String in ["normal", "hover", "pressed", "disabled"]:
			slim(b.get_theme_stylebox(st) as StyleBoxFlat)
	b.pressed.connect(Sound.play.bind("click"))
	b.focus_entered.connect(func() -> void:      # only when the player moves from button to button
		if ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"].any(func(a: String) -> bool: return Input.is_action_pressed(a)):
			Sound.play("move"))
	if act.is_valid():
		b.pressed.connect(act)
	return b

static func symbol(i: int, size: float, color: Color) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Figure.symbol(i)
	t.modulate = color
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size = Vector2(size, size)
	t.custom_minimum_size = t.size
	return t

## The sign of a computer player.
static func robot(at: Vector2, size: float) -> TextureRect:
	var t := symbol(0, size, CREAM)
	t.texture = load("res://assets/ui/robot.svg")
	t.position = at
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t

## The room number in two groups: 482 915
static func number(code: String) -> String:
	return code.left(3) + " " + code.substr(3)
