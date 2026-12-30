extends Control
## The first screen.

var main: Node
var _first: Button

func _ready() -> void:
	add_child(Kit.title("Impostor In The Sky", 960, 60))
	add_child(Kit.panel(Rect2(620, 230, 680, 640)))
	var col := VBoxContainer.new()
	col.position = Vector2(680, 290)
	col.size = Vector2(560, 520)
	col.add_theme_constant_override("separation", 26)
	add_child(col)
	for b: Array in [[tr("Make a room"), "main", func() -> void: main.online(func() -> void: main.setup())],
		[tr("Join a room"), "second", func() -> void: main.online(func() -> void: main.join())],
		[tr("Practise"), "second", func() -> void: main.practise()], [tr("Quit"), "danger", func() -> void: get_tree().quit()]]:
		var btn := Kit.button(b[0], b[1], b[2], Rect2(0, 0, 560, 104), 40)
		btn.disabled = not (b[2] as Callable).is_valid()
		col.add_child(btn)
		if not _first:
			_first = btn
	var n: Dictionary = Net.notes()
	var line := tr("Early version %s: gray boxes for now, the real town comes later.") % Net.version()
	if n.worked + n.failed > 0:
		line += "\n" + tr("Connections on this computer: %d worked, %d did not.") % [n.worked, n.failed]
	add_child(Kit.label(line, 26, Kit.WHITE, Rect2(360, 930, 1200, 90), HORIZONTAL_ALIGNMENT_CENTER))
	focus_first()
	_invitations()

func focus_first() -> void:
	_first.grab_focus()

func _invitations() -> void:
	var d: Dictionary = await AppLink.ask("/invites")
	if not is_inside_tree() or (d.get("invites", []) as Array).is_empty():
		return
	var i: Dictionary = d.invites[0]
	var p := Kit.panel(Rect2(1360, 230, 500, 270))
	add_child(p)
	p.add_child(Kit.label(tr("%s invites you to play.") % str(i.name), 30, Kit.WHITE, Rect2(30, 24, 440, 110), HORIZONTAL_ALIGNMENT_CENTER))
	p.add_child(Kit.button(tr("Join"), "main", func() -> void:
		AppLink.ask("/uninvite", {"id": i.id})
		main.online(func() -> void: main.join(str(i.code))), Rect2(30, 160, 210, 76)))
	p.add_child(Kit.button(tr("No"), "second", func() -> void:
		AppLink.ask("/uninvite", {"id": i.id})
		p.queue_free()
		focus_first(), Rect2(260, 160, 210, 76)))
