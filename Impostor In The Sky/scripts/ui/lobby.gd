extends Control
## 2. The lobby: everybody stands on the wooden landing place and gets ready.

var main: Node

var _world: Node3D
var _cam: Camera3D
var _figures := {}
var _looks := {}
var _tags := {}
var _code: Label
var _hide: Button
var _set: VBoxContainer
var _ready_btn: Button
var _start: Button
var _why: Label
var _colors: Array[Button] = []
var _symbol: TextureRect
var _scarf: ColorRect
var _asked := false
var _real := false

func _ready() -> void:
	_world = Node3D.new()
	add_child(_world)
	_real = not Look.plain()
	if _real:                       # everybody stands on the town square, in front of the bell
		var town := Harbor.new()
		town.position = Vector3(0, 0, -7.4)
		_world.add_child(town)
	else:
		_world.add_child(Harbor.sky())
		_world.add_child(Harbor.sun())
		for i in 14:
			_world.add_child(Harbor.box(Vector3(0.68, 0.2, 2.6), Vector3(-6.2 + i * 0.71, -0.1, 0), Color("b87646") if i % 2 else Color("a8683a")))
	_cam = Camera3D.new()
	_cam.fov = 35.0 if _real else 20.0
	_cam.position = Vector3(0, 2.7, 10.6) if _real else Vector3(0, 5.0, 18.8)
	_world.add_child(_cam)
	_cam.look_at(Vector3(0, 1.45, 0))
	_cam.make_current()
	get_viewport().size_changed.connect(_frame)
	_frame()

	add_child(Kit.panel(Rect2(40, 32, 1030, 300)))
	add_child(Kit.label(tr("Room number"), 32, Kit.SOFT, Rect2(88, 56, 600, 46)))
	_code = Kit.label("", 140, Kit.CREAM, Rect2(84, 96, 720, 170))
	add_child(_code)
	add_child(Kit.label(tr("Give this number to your friends."), 26, Kit.SOFT, Rect2(88, 262, 720, 40)))
	add_child(Kit.button(tr("Copy"), "main", func() -> void:
		DisplayServer.clipboard_set(Kit.number(Net.code)), Rect2(836, 82, 190, 80)))
	_hide = Kit.button("", "second", func() -> void:
		main.streamer = not main.streamer
		refresh(), Rect2(836, 190, 190, 80))
	add_child(_hide)

	add_child(Kit.panel(Rect2(1488, 32, 392, 640)))
	add_child(Kit.label(tr("Room settings"), 34, Kit.CREAM, Rect2(1516, 52, 340, 50)))
	_set = VBoxContainer.new()
	_set.position = Vector2(1516, 112)
	_set.size = Vector2(336, 430)
	_set.add_theme_constant_override("separation", 2)
	add_child(_set)
	if Net.is_host:
		add_child(Kit.button(tr("Change settings"), "second", func() -> void: main.setup(true), Rect2(1516, 574, 336, 72), 28))

	add_child(Kit.panel(Rect2(40, 900, 1010, 148)))
	add_child(Kit.label(tr("Color"), 25, Kit.WHITE, Rect2(72, 912, 300, 36)))
	add_child(Kit.label(tr("Symbol"), 25, Kit.WHITE, Rect2(588, 912, 200, 36)))
	add_child(Kit.label(tr("Scarf"), 25, Kit.WHITE, Rect2(806, 912, 200, 36)))
	for i in Net.COLORS:
		var b := Kit.button("", "second", func() -> void: _change({"color": i}), Rect2(72 + i * 60, 960, 52, 52), 28)
		b.tooltip_text = tr(Figure.COLOR_NAMES[i])
		add_child(b)
		_colors.append(b)
	_symbol = _picker(588, "symbol", Net.SYMBOLS)
	_scarf = ColorRect.new()
	_scarf.position = Vector2(868, 966)
	_scarf.size = Vector2(68, 40)
	add_child(_scarf)
	_arrows(806, 196, "scarf", Net.SCARVES)

	add_child(Kit.button(tr("Leave"), "danger", back, Rect2(1080, 888, 180, 74), 29))
	add_child(Kit.button(tr("Invite a friend"), "second", _invite, Rect2(1278, 888, 300, 74), 29))
	_ready_btn = Kit.button("", "main", func() -> void: Net.set_ready(not Net.players[Net.me].ready), Rect2(1596, 888, 284, 74), 29)
	add_child(_ready_btn)
	_why = Kit.label("", 22, Kit.WHITE, Rect2(1080, 972, 372, 92))
	_why.add_theme_color_override("font_outline_color", Kit.INK)
	_why.add_theme_constant_override("outline_size", 10)
	add_child(_why)
	if Net.is_host:
		_start = Kit.button(tr("Start"), "main", Net.start_round, Rect2(1460, 980, 420, 74), 34)
		add_child(_start)
	Net.room_changed.connect(refresh)
	refresh()
	focus_first()

## All eight places stay in the picture, also on a square screen.
func _frame() -> void:
	var v := get_viewport_rect().size
	var narrow := v.x / v.y < 16.0 / 9.0
	_cam.keep_aspect = Camera3D.KEEP_WIDTH if narrow else Camera3D.KEEP_HEIGHT
	_cam.fov = 34.8 if narrow else 20.0
	if _real:                       # nearer, with a wider look: the same size, but one can see the town
		_cam.fov = 58.0 if narrow else 35.0
	if not _tags.is_empty():
		_people()

func focus_first() -> void:
	_ready_btn.grab_focus()

func _picker(x: float, key: String, count: int) -> TextureRect:
	var t := Kit.symbol(0, 44, Color.WHITE)
	t.position = Vector2(x + 64, 964)
	add_child(t)
	_arrows(x, 172, key, count)
	return t

func _arrows(x: float, width: float, key: String, count: int) -> void:
	for way: int in [-1, 1]:
		add_child(Kit.button("<" if way < 0 else ">", "second", func() -> void:
			_change({key: posmod(int(Net.players[Net.me][key]) + way, count)}), Rect2(x if way < 0 else x + width - 52, 960, 52, 52), 28))

func _change(o: Dictionary) -> void:
	var p: Dictionary = Net.players[Net.me].duplicate()
	p.merge(o, true)
	Net.set_look(p.color, p.symbol, p.scarf)

func refresh() -> void:
	if not Net.players.has(Net.me):
		return
	var mine: Dictionary = Net.players[Net.me]
	_code.text = main.shown_code()
	_hide.text = tr("Show") if main.streamer else tr("Hide")
	for c in _set.get_children():
		c.queue_free()
	var s: Dictionary = Net.settings
	for r: Array in [[tr("Players"), str(s.players)], [tr("Impostors"), str(s.impostors)], [tr("Computer players"), tr("On") if s.bots else tr("Off")],
		[tr("Storms"), tr("On") if s.storms else tr("Off")], [tr("Meeting time"), "%d s" % s.meet], [tr("Voting time"), "%d s" % s.vote],
		[tr("Walking speed"), [tr("Slow"), tr("Normal"), tr("Fast")][int(s.speed)]], [tr("Impostor catches"), tr("about %d s") % s.catch], [tr("Number of jobs"), str(s.jobs)]]:
		var h := HBoxContainer.new()
		h.custom_minimum_size.y = 46
		var a := Kit.label(r[0], 25, Kit.SOFT)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(a)
		h.add_child(Kit.label(r[1], 25, Kit.CREAM))
		_set.add_child(h)
	var taken := {}
	for n: int in Net.players:
		taken[int(Net.players[n].color)] = n
	for i in _colors.size():
		var own: bool = taken.get(i, 0) == Net.me
		var other: bool = taken.has(i) and not own
		for st: String in ["normal", "hover", "pressed", "disabled"]:
			_colors[i].add_theme_stylebox_override(st, Kit.slim(Kit.style(Figure.COLORS[i], Kit.LAMP if own else Color("8fc3cf"), 8 if own else 4, 26)))
		_colors[i].text = "X" if other else ""
		_colors[i].disabled = other
	_symbol.texture = Figure.symbol(mine.symbol)
	_scarf.color = Figure.SCARVES[int(mine.scarf)]
	_ready_btn.text = tr("Not ready") if mine.ready else tr("Ready")
	var why := Net.start_problem()
	if Net.is_host:
		_start.disabled = why != ""
		_why.text = (tr("You cannot start yet:") + "\n" + why) if why != "" else tr("Everyone is ready.")
	else:
		_why.text = tr("Waiting for the host to start.") if why == "" else why
	_people()

func _people() -> void:
	for n: int in range(1, 9):
		var there: bool = Net.players.has(n)
		var place := Vector3(-5.3 + (n - 1) * 1.125, 0, 0)
		if not there and _figures.has(n):
			_figures[n].queue_free()
			_figures.erase(n)
			_looks.erase(n)
		if there and _looks.get(n) != Net.players[n]:
			if not _figures.has(n):
				var f := Figure.new()
				f.show_name = false
				f.position = place
				f.target = Vector2(place.x, place.z)
				f.scale = Vector3.ONE * 0.95
				_world.add_child(f)
				_figures[n] = f
			_figures[n].dress(Net.players[n])
			_looks[n] = Net.players[n].duplicate()
		if _tags.has(n):
			_tags[n].queue_free()
			_tags.erase(n)
		if n <= int(Net.settings.players):
			_tags[n] = _tag(n, there, place)

func _tag(n: int, there: bool, place: Vector3) -> Control:
	var t := Panel.new()
	t.add_theme_stylebox_override("panel", Kit.style(Kit.WOOD, Kit.BRASS, 4, 14))
	add_child(t)
	var spot := _cam.unproject_position(place + Vector3(0, 1.95 if there else 0.9, 0)) - _offset()
	t.size = Vector2(172, 100 if there else 56)
	t.position = Vector2(spot.x - 86, spot.y - t.size.y)
	if not there:
		if Net.settings.bots:       # a computer player takes this place, unless a friend comes
			t.add_child(Kit.robot(Vector2(14, 11), 34))
			t.add_child(Kit.label(tr("Computer"), 22, Kit.WHITE, Rect2(52, 2, 116, 50), HORIZONTAL_ALIGNMENT_CENTER))
		else:
			t.add_child(Kit.label(tr("Waiting..."), 26, Kit.WHITE, Rect2(0, 2, 172, 50), HORIZONTAL_ALIGNMENT_CENTER))
		return t
	var p: Dictionary = Net.players[n]
	var dot := Panel.new()
	dot.add_theme_stylebox_override("panel", Kit.style(Figure.COLORS[int(p.color)], Color.WHITE, 3, 18))
	dot.position = Vector2(8, 10)
	dot.size = Vector2(36, 36)
	t.add_child(dot)
	var s := Kit.symbol(p.symbol, 22, Kit.INK if (Figure.COLORS[int(p.color)] as Color).get_luminance() > 0.45 else Color.WHITE)
	s.position = Vector2(7, 7)
	dot.add_child(s)
	var name_label := Kit.label(p.name, 27 if str(p.name).length() < 9 else 19, Kit.WHITE, Rect2(48, 8, 120, 40))
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.add_child(name_label)
	t.add_child(Kit.label(tr("Ready") if p.ready else tr("Not ready"), 24, Color("a9f0c0") if p.ready else Color("ffd978"), Rect2(4, 52, 164, 38), HORIZONTAL_ALIGNMENT_CENTER))
	if p.host:
		var h := Kit.label(tr("Host"), 22, Color("2b1a06"), Rect2(26, -38, 120, 34), HORIZONTAL_ALIGNMENT_CENTER)
		h.add_theme_stylebox_override("normal", Kit.slim(Kit.style(Kit.LAMP, Kit.LAMP, 0, 10)))
		t.add_child(h)
	elif Net.is_host:
		var x := Kit.button("X", "danger", _remove.bind(n), Rect2(130, -30, 48, 48), 22)
		x.tooltip_text = tr("Remove %s") % p.name
		t.add_child(x)
	return t

func _offset() -> Vector2:
	return get_global_transform().origin

func _remove(n: int) -> void:
	if not Net.players.has(n):
		return
	main.message(tr("%s cannot come back to this room. If you block them, they cannot join any of your rooms.") % Net.players[n].name,
		[[tr("Cancel"), "second", Callable()], [tr("Remove"), "danger", func() -> void: Net.remove_player(n)], [tr("Block"), "danger", func() -> void: Net.remove_player(n, true)]],
		tr("Remove %s?") % Net.players[n].name)

func _invite() -> void:
	if _asked:
		return
	_asked = true
	var d: Dictionary = await AppLink.ask("/friends")
	_asked = false
	if not is_inside_tree():
		return
	var list: Array = d.get("friends", [])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.online and not b.online)
	if list.is_empty():
		main.message(tr("You have no friends in the PB Studios app yet. Give them the room number instead."))
		return
	var old := get_node_or_null("Invite")
	if old:
		old.free()
	var p := Kit.panel(Rect2(1160, 200, 560, 640))
	p.name = "Invite"
	add_child(p)
	p.add_child(Kit.label(tr("Invite a friend"), 34, Kit.CREAM, Rect2(30, 20, 500, 50)))
	var sc := ScrollContainer.new()
	sc.position = Vector2(30, 90)
	sc.size = Vector2(500, 430)
	sc.follow_focus = true
	p.add_child(sc)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 12)
	sc.add_child(col)
	for f: Dictionary in list:
		var b := Kit.button("%s  (%s)" % [f.name, tr("online") if f.online else tr("offline")], "second", Callable(), Rect2(0, 0, 470, 66), 26)
		b.pressed.connect(func() -> void:
			b.disabled = true
			var r: Dictionary = await AppLink.ask("/invite", {"id": f.id})
			if is_instance_valid(b):
				b.text = tr("Could not invite") if r.has("error") else tr("Invited: %s") % f.name)
		col.add_child(b)
	var close := Kit.button(tr("Close"), "main", func() -> void:
		p.queue_free()
		focus_first(), Rect2(30, 540, 500, 74))
	p.add_child(close)
	close.grab_focus()

func back() -> void:
	main.message(tr("You are the host. If you leave, the room closes for everyone.") if Net.is_host else tr("You can come back with the room number."),
		[[tr("Stay"), "main", Callable()], [tr("Close room") if Net.is_host else tr("Leave room"), "danger", func() -> void:
			Net.leave()
			main.menu()]], tr("Close the room?") if Net.is_host else tr("Leave the room?"))
