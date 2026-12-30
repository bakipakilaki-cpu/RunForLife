extends Control
## 1. Set up room. The host sees this first, and again when changing the settings in the lobby.

const QUICK := {
	"Easy": {"meet": 90, "vote": 45, "speed": 1, "catch": 60, "jobs": 4, "storms": false},
	"Normal": {"meet": 60, "vote": 30, "speed": 1, "catch": 45, "jobs": 5, "storms": true},
	"Wild": {"meet": 45, "vote": 20, "speed": 2, "catch": 30, "jobs": 7, "storms": true},
}
const LIMITS := {"players": [4, 8, 1], "impostors": [1, 2, 1], "meet": [15, 120, 15], "vote": [15, 60, 5], "speed": [0, 2, 1], "catch": [15, 60, 5], "jobs": [3, 8, 1]}

var main: Node
var editing := false
var values := {}

var _show := {}          # setting -> Label
var _quick := {}
var _go: Button
var _busy := false

func _ready() -> void:
	values = (Net.settings if editing else main.last_settings).duplicate()
	add_child(Kit.panel(Rect2(220, 96, 1480, 780)))
	add_child(Kit.title(tr("Room settings") if editing else tr("Set up room"), 960, 34))
	var x := 275
	for q: String in QUICK:
		var hint: String = {"Easy": tr("More time, no storms"), "Normal": tr("The usual round"), "Wild": tr("Fast, with storms")}[q]
		var b := Kit.button(tr(q) + "\n" + hint, "second", _pick.bind(q), Rect2(x, 185, 342, 116), 27)
		add_child(b)
		_quick[q] = b
		x += 360
	add_child(Kit.button(tr("Reset to normal"), "second", func() -> void:
		values = Net.NORMAL.duplicate()
		_draw_values(), Rect2(x, 185, 290, 116), 27))
	_row("players", tr("Players"), tr("You and your friends"), 0, 0)
	_row("impostors", tr("Impostors"), tr("2 only with 7 or 8 players"), 0, 1)
	_row("bots", tr("Computer players"), tr("They fill the empty places"), 0, 2)
	_row("storms", tr("Storms"), tr("Clouds cover the islands"), 0, 3)
	_row("meet", tr("Meeting time"), tr("To talk before the vote"), 1, 0)
	_row("vote", tr("Voting time"), tr("To choose a player"), 1, 1)
	_row("speed", tr("Walking speed"), tr("For everyone"), 1, 2)
	_row("catch", tr("Impostor can catch"), tr("Longer with few players"), 1, 3)
	_row("jobs", tr("Number of jobs"), tr("For each Crew player"), 1, 4)
	add_child(Kit.label(tr("A round needs at least 4. Computer players have a robot sign by their name."), 26, Kit.CREAM, Rect2(275, 728, 620, 88)))
	add_child(Kit.button(tr("Back"), "second", back, Rect2(220, 930, 260, 92), 36))
	_go = Kit.button(tr("Save") if editing else tr("Create room"), "main", _create, Rect2(1220, 930, 480, 92), 40)
	add_child(_go)
	_draw_values()
	focus_first()

func focus_first() -> void:
	_go.grab_focus()

func back() -> void:
	if editing:
		main.lobby()
	else:
		main.menu()

func _row(key: String, text: String, hint: String, col: int, line: int) -> void:
	var at := Vector2(275 + col * 722, 326 + line * 98)
	add_child(Kit.label(text, 30, Kit.WHITE, Rect2(at.x, at.y, 370, 44)))
	add_child(Kit.label(hint, 22, Color("c3dde2"), Rect2(at.x, at.y + 42, 370, 34)))
	var flip := key == "bots" or key == "storms"
	if flip:
		var b := Kit.button("", "second", func() -> void:
			values[key] = not values[key]
			_draw_values(), Rect2(at.x + 498, at.y + 8, 150, 62), 28)
		add_child(b)
		_show[key] = b
		return
	add_child(Kit.button("−", "second", _step.bind(key, -1), Rect2(at.x + 378, at.y + 8, 62, 62), 36))
	add_child(Kit.button("+", "second", _step.bind(key, 1), Rect2(at.x + 586, at.y + 8, 62, 62), 36))
	var l := Kit.label("", 27 if key == "speed" else 32, Kit.CREAM, Rect2(at.x + 441, at.y + 8, 144, 62), HORIZONTAL_ALIGNMENT_CENTER)
	add_child(l)
	_show[key] = l

func _step(key: String, way: int) -> void:
	var l: Array = LIMITS[key]
	values[key] = clampi(int(values[key]) + way * int(l[2]), l[0], l[1])
	if int(values.players) < 7:
		values.impostors = 1
	_draw_values()

func _pick(q: String) -> void:
	values.merge(QUICK[q], true)
	_draw_values()

func _draw_values() -> void:
	for k: String in _show:
		var v: Variant = values[k]
		var t := str(v)
		if v is bool:
			t = tr("On") if v else tr("Off")
		elif k == "speed":
			t = [tr("Slow"), tr("Normal"), tr("Fast")][int(v)]
		elif k in ["meet", "vote", "catch"]:
			t = "%d s" % int(v)
		_show[k].text = t
	for q: String in _quick:
		var same := true
		for k: String in QUICK[q]:
			same = same and values[k] == QUICK[q][k]
		_quick[q].modulate = Color(1.0, 0.92, 0.6) if same else Color(0.82, 0.88, 0.9)

func _create() -> void:
	if _busy:
		return
	main.last_settings = values.duplicate()
	if editing:
		Net.change_settings(values)
		main.lobby()
		return
	_busy = true
	_go.disabled = true
	_go.text = tr("One moment...")
	var why: String = await Net.make_room(values)
	if not is_inside_tree():
		return
	_busy = false
	_go.disabled = false
	_go.text = tr("Create room")
	if why == "":
		main.lobby()
	else:
		main.message(main.problem_text(why))
