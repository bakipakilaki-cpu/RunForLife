class_name UIKit
extends RefCounted
## Shared look for every menu: dark glass panels, amber accents, Cinzel-style titles, Inter-style text.

const BG := Color("06080A")
const PANEL := Color(0.035, 0.04, 0.05, 0.88)
const AMBER := Color("E8A13A")
const AMBER_L := Color("F6C46A")
const CYAN := Color("7FD6E8")
const TEXT := Color("E8E2D4")
const MUTED := Color("8E897E")
const RED := Color("B3412E")

static var _theme: Theme
static var _fonts := []

static func fonts() -> Array:
	if _fonts.is_empty():
		_fonts = HUD.fonts()
	return _fonts

static func title_font() -> Font:
	return fonts()[0]

static func body_font() -> Font:
	return fonts()[1]

static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 18
	# buttons
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0.0)
	normal.set_content_margin_all(10)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	var hover := normal.duplicate()
	hover.bg_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.10)
	hover.border_color = AMBER
	hover.border_width_left = 3
	var pressed := hover.duplicate()
	pressed.bg_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.22)
	var disabled := normal.duplicate()
	for n in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		pass
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", hover)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", AMBER_L)
	t.set_color("font_focus_color", "Button", AMBER_L)
	t.set_color("font_pressed_color", "Button", AMBER_L)
	t.set_color("font_disabled_color", "Button", Color(MUTED.r, MUTED.g, MUTED.b, 0.5))
	t.set_font_size("font_size", "Button", 20)
	# panels
	var panel := StyleBoxFlat.new()
	panel.bg_color = PANEL
	panel.border_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.28)
	panel.set_border_width_all(1)
	panel.set_content_margin_all(28)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_color("font_color", "Label", TEXT)
	# sliders
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.12)
	track.content_margin_top = 2
	track.content_margin_bottom = 2
	var fill := StyleBoxFlat.new()
	fill.bg_color = AMBER
	fill.content_margin_top = 2
	fill.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var grab := GradientTexture2D.new()
	grab.width = 16
	grab.height = 16
	grab.fill = GradientTexture2D.FILL_RADIAL
	grab.fill_from = Vector2(0.5, 0.5)
	grab.fill_to = Vector2(1.0, 0.5)
	var gg := Gradient.new()
	gg.set_color(0, AMBER_L)
	gg.add_point(0.7, AMBER_L)
	gg.set_color(gg.get_point_count() - 1, Color(AMBER_L.r, AMBER_L.g, AMBER_L.b, 0))
	grab.gradient = gg
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", grab)
	# check buttons / option buttons
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_color("font_hover_color", "CheckButton", AMBER_L)
	t.set_color("font_focus_color", "CheckButton", AMBER_L)
	t.set_stylebox("focus", "CheckButton", hover)
	t.set_stylebox("hover", "CheckButton", hover)
	t.set_stylebox("normal", "CheckButton", normal)
	t.set_stylebox("pressed", "CheckButton", normal)
	var opt := normal.duplicate()
	opt.bg_color = Color(1, 1, 1, 0.05)
	t.set_stylebox("normal", "OptionButton", opt)
	t.set_stylebox("hover", "OptionButton", hover)
	t.set_stylebox("focus", "OptionButton", hover)
	t.set_stylebox("pressed", "OptionButton", pressed)
	t.set_color("font_color", "OptionButton", TEXT)
	var tabsel := StyleBoxFlat.new()
	tabsel.bg_color = Color(0, 0, 0, 0)
	tabsel.border_color = AMBER
	tabsel.border_width_bottom = 2
	tabsel.set_content_margin_all(10)
	var tabun := tabsel.duplicate()
	tabun.border_color = Color(1, 1, 1, 0.1)
	t.set_stylebox("tab_selected", "TabBar", tabsel)
	t.set_stylebox("tab_unselected", "TabBar", tabun)
	t.set_stylebox("tab_hovered", "TabBar", tabsel)
	t.set_stylebox("tab_focus", "TabBar", tabsel)
	t.set_color("font_selected_color", "TabBar", AMBER_L)
	t.set_color("font_unselected_color", "TabBar", MUTED)
	t.set_color("font_hovered_color", "TabBar", TEXT)
	t.set_font("font", "TabBar", title_font())
	t.set_font_size("font_size", "TabBar", 17)
	var sc := StyleBoxFlat.new()
	sc.bg_color = Color(1, 1, 1, 0.08)
	t.set_stylebox("scroll", "VScrollBar", sc)
	var scg := StyleBoxFlat.new()
	scg.bg_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.6)
	t.set_stylebox("grabber", "VScrollBar", scg)
	t.set_stylebox("grabber_highlight", "VScrollBar", scg)
	_theme = t
	return t

static func label(text: String, size := 18, color := TEXT, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", title_font() if title else body_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func para(text: String, size := 16, color := MUTED, width := 520.0) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(width, 0)
	return l

static func button(text: String, cb: Callable, size := 20) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", title_font())
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func():
		Audio.sfx("ui_click", -6)
		cb.call())
	b.focus_entered.connect(func(): Audio.sfx("ui_move", -14))
	return b

static func panel() -> PanelContainer:
	var p := PanelContainer.new()
	return p

static func vbox(sep := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(AMBER.r, AMBER.g, AMBER.b, 0.35)
	r.custom_minimum_size = Vector2(0, 1)
	return r

static func spacer(h := 12.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c
