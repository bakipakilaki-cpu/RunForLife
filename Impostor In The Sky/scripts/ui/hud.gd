class_name Hud
extends Control
## What a player sees during a round: the height of the town, the own jobs, what is broken and what E, Q, R and F do now.

var main: Node
var _height: Label
var _fill: ColorRect
var _role: Label
var _jobs: Label
var _news: Label
var _keys: Label
var _toast: Label
var _toast_end := 0.0
var _powers: Panel
var _reveal: Control
var _sizes := {}                    # label -> size of the text without "Big"

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := Kit.panel(Rect2(610, 20, 700, 96))
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var back := ColorRect.new()
	back.color = Color("303752")
	back.position = Vector2(230, 30)
	back.size = Vector2(440, 36)
	top.add_child(back)
	_fill = ColorRect.new()
	_fill.position = back.position
	_fill.size = back.size
	top.add_child(_fill)
	_height = Kit.label("", 44, Kit.CREAM, Rect2(24, 14, 200, 66))
	top.add_child(_height)
	_role = _line(Rect2(40, 22, 560, 130), 32, HORIZONTAL_ALIGNMENT_LEFT)
	_role.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_jobs = _line(Rect2(40, 112, 640, 560), 26, HORIZONTAL_ALIGNMENT_LEFT)
	_jobs.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_news = _line(Rect2(490, 124, 940, 150), 30, HORIZONTAL_ALIGNMENT_CENTER)
	_news.add_theme_color_override("font_color", Color("ffb3a6"))
	_keys = _line(Rect2(360, 840, 1200, 226), 30, HORIZONTAL_ALIGNMENT_CENTER)
	_toast = _line(Rect2(460, 774, 1000, 62), 30, HORIZONTAL_ALIGNMENT_CENTER)
	Net.view_changed.connect(_draw_view)
	Net.refused.connect(func(why: String) -> void: toast(_why(why)))
	_draw_view()

static func big() -> bool:
	return Prefs.read("look", "big", false)

## The language or the size of the text changed: write everything again.
func fresh() -> void:
	for l: Label in _sizes:
		l.add_theme_font_size_override("font_size", int(_sizes[l] * (1.25 if big() else 1.0)))
	_draw_view()

func _line(at: Rect2, size: int, align: HorizontalAlignment) -> Label:
	var l := Kit.label("", int(size * (1.25 if big() else 1.0)), Color.WHITE, at, align)
	_sizes[l] = size
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Kit.INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func toast(text: String) -> void:
	if text != "":
		_toast.text = text
		_toast_end = Net.now() + 2.5

func _why(why: String) -> String:
	return {"far": tr("Too far away."), "wait": tr("Not yet."), "used": tr("You can do this once."), "ghost": tr("Ghosts cannot do this.")}.get(why, "")

func _draw_view() -> void:
	var v: Dictionary = Net.view
	if v.is_empty():
		return
	if not v.alive:
		_role.text = tr("You are a ghost. Your jobs still help.") if v.role == "crew" else tr("You are a ghost.")
	elif v.role == "impostor":
		_role.text = tr("You are the Impostor") if v.mates.is_empty() else tr("You are an Impostor, with %s") % ", ".join(v.mates.map(Net.name_of))
	else:
		_role.text = tr("You are Crew")
	_role.add_theme_color_override("font_color", Color("ffb3a6") if v.role == "impostor" else Color("a9f0c0"))
	var lines := [tr("Pretend to do these jobs:") if v.role == "impostor" else tr("Your jobs:")]
	for j: Dictionary in v.jobs:
		var s: Array = Harbor.STATIONS[j.s]
		lines.append(("[x] " if j.done else "[  ] ") + tr(Job.TITLES[s[0]]) + " (" + tr(s[1]) + ")")
	_jobs.text = "\n".join(lines)
	_jobs.position.y = _role.position.y + _role.get_line_count() * _role.get_line_height() + 12      # a long name makes two lines
	if v.phase == "reveal" and not _reveal:
		_show_role(v)
	elif v.phase != "reveal" and _reveal:
		_reveal.queue_free()
		_reveal = null
	if v.phase != "play":
		powers(false)

func _show_role(v: Dictionary) -> void:
	_reveal = Kit.panel(Rect2(460, 300, 1000, 420), Color("5a1f1a") if v.role == "impostor" else Kit.WOOD)
	add_child(_reveal)
	_reveal.add_child(Kit.label(_role.text, 54, Kit.CREAM, Rect2(40, 40, 920, 150), HORIZONTAL_ALIGNMENT_CENTER))
	_reveal.add_child(Kit.label(tr("Bring the town down into the storm, or catch the Crew one by one. Nobody may see it.") if v.role == "impostor"
		else tr("Do your jobs to lift the town above the storm. Find out who the Impostor is."), 34, Kit.WHITE, Rect2(60, 200, 880, 170), HORIZONTAL_ALIGNMENT_CENTER))

func _process(_dt: float) -> void:
	var v: Dictionary = Net.view
	if v.is_empty() or not main.round_scene:
		return
	var t := Net.clock()
	_height.text = "%d m" % int(Net.height)
	_fill.size.x = 440.0 * clampf(Net.height / RoundLogic.GOAL, 0.0, 1.0)
	_fill.color = Color("e4572e") if Net.height < 250 else Color("f2b91f") if Net.height < 500 else Color("2f9e6b")
	var news := []
	if v.engine_off:
		news.append(tr("An engine stopped! Start it at the Engine House."))
	if v.bridge >= 0:
		news.append(tr("The bridge to the %s is closed: %d s") % [tr(Harbor.BRIDGE_TO[v.bridge]), maxi(0, ceili(v.bridge_end - t))])
	if t < v.storm_end:
		news.append(tr("Storm! %d s") % ceili(v.storm_end - t))
	_news.text = "\n".join(news)
	var keys := []
	for o: Dictionary in main.round_scene.offers():
		keys.append(o.text)
	if v.role == "impostor" and v.alive and v.phase == "play":
		var wait := ceili(v.break_at - t)
		keys.append(Keys.hint("powers") + ": " + (tr("Break something") if wait <= 0 else tr("Break something (%d s)") % wait))
		if v.face_of:
			keys.append(tr("You look like %s: %d s") % [Net.name_of(v.face_of), maxi(0, ceili(v.face_end - t))])
	_keys.text = "" if main.round_scene.job else "\n".join(keys)
	if Net.now() > _toast_end:
		_toast.text = ""

## The Impostor's little menu.
func powers(on: bool) -> void:
	if _powers:
		_powers.queue_free()
		_powers = null
	if main.round_scene:
		main.round_scene.paused = on
	if not on:
		return
	var v: Dictionary = Net.view
	_powers = Kit.panel(Rect2(1330, 180, 560, 720))
	add_child(_powers)
	_powers.add_child(Kit.label(tr("Break something"), 34, Kit.CREAM, Rect2(30, 14, 500, 50)))
	var list := [[tr("Stop an engine"), "break", RoundLogic.BREAK_ENGINE], [tr("Call the storm"), "break", RoundLogic.BREAK_STORM]]
	if not Net.settings.storms:
		list.pop_back()
	for b in 4:
		list.append([tr("Close the bridge: %s") % tr(Harbor.BRIDGE_TO[b]), "break", b])
	if v.face and not v.caught.is_empty():
		list.append([tr("Look like %s for 20 s") % Net.name_of(v.caught[-1]).left(13), "face", v.caught[-1]])
	var y := 74
	for i in list.size():
		var o: Array = list[i]
		var b := Kit.button(o[0], "danger" if o[1] == "face" else "second", func() -> void:
			main.close_powers()
			Net.do(o[1], o[2]), Rect2(30, y, 500, 70), 26)
		_powers.add_child(b)
		if i == 0:
			b.grab_focus()
		y += 78
	_powers.add_child(Kit.button(tr("Close"), "main", func() -> void: main.close_powers(), Rect2(30, 632, 500, 66), 28))

func powers_open() -> bool:
	return _powers != null
