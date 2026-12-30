extends Control
## The end of a round: who won, why, and who was who.

var main: Node
var _first: Button

func _ready() -> void:
	var o: Dictionary = Net.view.over
	add_child(Kit.panel(Rect2(360, 130, 1200, 880)))
	add_child(Kit.title(tr("The Crew wins!") if o.winner == "crew" else tr("The Impostor wins!"), 960, 60))
	add_child(Kit.label({"height": tr("The town is above the storm."), "found": tr("Every Impostor left in a balloon."), "left": tr("Too many players left the room."),
		"storm": tr("The town fell into the storm."), "few": tr("There is not enough Crew left.")}.get(o.why, ""), 34, Kit.WHITE, Rect2(420, 210, 1080, 56), HORIZONTAL_ALIGNMENT_CENTER))
	var y := 284
	var numbers := Net.cast.keys()
	numbers.sort()
	for n: int in numbers:
		var bad: bool = o.roles.get(n, "") == "impostor"
		var text := tr("left the room")
		if o.roles.has(n):
			text = tr("Impostor") if bad else tr("Crew, %d jobs") % o.done[n]
		add_child(Kit.label(Net.name_of(n), 30, Color("ffb3a6") if bad else Kit.WHITE, Rect2(520, y, 460, 54)))
		add_child(Kit.label(text, 30, Color("ffb3a6") if bad else Kit.SOFT, Rect2(980, y, 420, 54), HORIZONTAL_ALIGNMENT_RIGHT))
		if Net.cast[n].get("bot", false):
			add_child(Kit.robot(Vector2(470, y + 9), 36))
		y += 62
	add_child(Kit.button(tr("Menu") if Net.practice else tr("Leave room"), "danger", func() -> void:
		Net.leave()
		main.menu(), Rect2(420, 890, 300, 90), 32))
	if Net.practice:
		_first = Kit.button(tr("Practise again"), "main", func() -> void: main.practise(), Rect2(1000, 890, 500, 90), 34)
		add_child(_first)
	elif Net.is_host:
		_first = Kit.button(tr("Back to the lobby"), "main", Net.back_to_lobby, Rect2(1000, 890, 500, 90), 34)
		add_child(_first)
	else:
		add_child(Kit.label(tr("Waiting for the host..."), 30, Kit.CREAM, Rect2(1000, 890, 500, 90), HORIZONTAL_ALIGNMENT_CENTER))
	focus_first()

func focus_first() -> void:
	if _first:
		_first.grab_focus()
