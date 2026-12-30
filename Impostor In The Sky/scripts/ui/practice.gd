extends Control
## Practise alone with computer players. Needs no internet, no app and no account; nothing is counted or sent.

const ROLES := ["", "crew", "impostor"]
const PACE := [{"catch": 60, "storms": false}, {"catch": 45, "storms": true}, {"catch": 30, "storms": true}]

var main: Node
var _go: Button
var _show := {}
var _v: Dictionary

func _ready() -> void:
	_v = main.last_practice
	add_child(Kit.panel(Rect2(110, 150, 830, 740)))
	add_child(Kit.panel(Rect2(980, 150, 830, 740)))
	add_child(Kit.title(tr("Practise"), 960, 40))
	add_child(Kit.label(tr("You and computer players. No internet needed."), 28, Kit.SOFT, Rect2(160, 185, 730, 50)))
	_row("role", tr("You are"), 270)
	_row("players", tr("Players"), 390)
	_row("pace", tr("The Impostor"), 510)
	add_child(Kit.label(tr("The round in short"), 32, Kit.CREAM, Rect2(160, 625, 730, 46)))
	var short := Kit.label(tr("Crew: do your jobs, they lift the town above the storm. The Impostor breaks things and catches lonely players. Found a scarf? Tell everybody, then talk and vote."), 25, Kit.WHITE, Rect2(160, 675, 730, 180))
	short.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(short)
	add_child(Kit.label(tr("Play with friends"), 40, Kit.CREAM, Rect2(1030, 185, 730, 60)))
	var how := Kit.label("\n\n".join([tr("1. Open the PB Studios app and sign in. It is free."), tr("2. Start this game there with Play."), tr("3. One of you presses Make a room and gives the 6-digit number to the others."),
		tr("4. The others press Join a room and type the number."), tr("Up to 8 friends. Computer players fill the empty places.")]), 28, Kit.WHITE, Rect2(1030, 262, 730, 560))
	how.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	add_child(how)
	add_child(Kit.button(tr("Back"), "second", back, Rect2(110, 930, 260, 92), 36))
	_go = Kit.button(tr("Start"), "main", func() -> void: Net.practise(rules(), ROLES[int(_v.role)]), Rect2(1330, 930, 480, 92), 40)
	add_child(_go)
	_draw_values()
	focus_first()

func focus_first() -> void:
	_go.grab_focus()

func back() -> void:
	main.menu()

func rules() -> Dictionary:
	return Net.NORMAL.merged({"players": _v.players, "impostors": 2 if _v.players >= 7 else 1, "meet": 30, "vote": 20}, true).merged(PACE[int(_v.pace)], true)

func _row(key: String, text: String, y: float) -> void:
	add_child(Kit.label(text, 32, Kit.WHITE, Rect2(160, y, 260, 76)))
	add_child(Kit.button("<", "second", _step.bind(key, -1), Rect2(440, y, 76, 76), 36))
	add_child(Kit.button(">", "second", _step.bind(key, 1), Rect2(814, y, 76, 76), 36))
	var l := Kit.label("", 30, Kit.CREAM, Rect2(520, y, 290, 76), HORIZONTAL_ALIGNMENT_CENTER)
	add_child(l)
	_show[key] = l

func _step(key: String, by: int) -> void:
	_v[key] = clampi(int(_v[key]) + by, 4, 8) if key == "players" else posmod(int(_v[key]) + by, 3)
	_draw_values()

func _draw_values() -> void:
	_show.role.text = [tr("A surprise"), tr("Crew"), tr("Impostor")][int(_v.role)]
	_show.players.text = str(_v.players)
	_show.pace.text = [tr("Calm"), tr("Normal"), tr("Quick")][int(_v.pace)]
