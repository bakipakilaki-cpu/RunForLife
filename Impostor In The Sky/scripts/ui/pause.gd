extends Control
## 3. The pause menu. The round goes on behind it, and it never shows a role: a friend may be looking.

var main: Node
var _first: Button

func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.07, 0.09, 0.16, 0.34)
	shade.position = Vector2(-2000, -2000)
	shade.size = Vector2(6000, 6000)
	add_child(shade)
	add_child(Kit.panel(Rect2(110, 150, 680, 800)))
	add_child(Kit.title(tr("Menu"), 450, 84))
	var n := Kit.label(tr("Practice: the round waits for you.") if Net.practice else tr("The round does not stop.") + "\n" + tr("Your friends are still playing."), 29, Color("2b1a06"), Rect2(160, 242, 580, 106))
	n.add_theme_stylebox_override("normal", Kit.style(Kit.LAMP, Kit.LAMP, 0, 12))
	add_child(n)
	var y := 372
	for b: Array in [[tr("Continue"), "main", func() -> void: main.pause(false)], [tr("Settings"), "second", func() -> void: main.settings(true)], [tr("How to play"), "second", func() -> void: main.help()], [tr("End practice") if Net.practice else tr("Leave room"), "danger", _leave]]:
		var btn := Kit.button(b[0], b[1], b[2], Rect2(160, y, 580, 104), 40)
		btn.disabled = not (b[2] as Callable).is_valid()
		add_child(btn)
		if not _first:
			_first = btn
		y += 126
	add_child(Kit.label(tr("This menu never shows your role."), 24, Kit.SOFT, Rect2(160, 880, 580, 40), HORIZONTAL_ALIGNMENT_CENTER))
	if Net.practice:
		focus_first()
		return
	var room := Kit.label(tr("Room %s") % main.shown_code(), 26, Kit.CREAM, Rect2(1628, 32, 260, 54), HORIZONTAL_ALIGNMENT_CENTER)
	room.add_theme_stylebox_override("normal", Kit.style(Kit.WOOD, Kit.BRASS, 4, 12))
	add_child(room)
	focus_first()

func focus_first() -> void:
	_first.grab_focus()

func _leave() -> void:
	if Net.practice:
		Net.leave()
		main.menu()
		return
	main.message(tr("You are the host. If you leave, the round ends and the room closes for everyone.") if Net.is_host else tr("Your friends keep playing without you."),
		[[tr("Stay"), "main", Callable()], [tr("Close room") if Net.is_host else tr("Leave room"), "danger", func() -> void:
			Net.leave()
			main.menu()]], tr("Close the room?") if Net.is_host else tr("Leave the room?"))
