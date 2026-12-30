extends Control
## The meeting: first talk with ready-made phrases, then vote. No typing and no voice.

var main: Node
var chosen := 0

var _title: Label
var _time: Label
var _rows := {}
var _marks := {}
var _log: Label
var _phrases: Array[Button] = []
var _vote: Button
var _skip: Button
var _first: Button

func _ready() -> void:
	add_child(Kit.panel(Rect2(110, 40, 1700, 1000)))
	_title = Kit.label("", 34, Kit.CREAM, Rect2(160, 60, 1240, 100))
	add_child(_title)
	_time = Kit.label("", 38, Kit.CREAM, Rect2(1420, 60, 340, 100), HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(_time)
	var y := 172
	var numbers := Net.cast.keys()
	numbers.sort()
	for n: int in numbers:
		var p: Dictionary = Net.cast[n]
		var b := Kit.button("      " + str(p.name) + ("  (%s)" % tr("you") if n == Net.me and not Net.practice else ""), "second", _choose.bind(n), Rect2(160, y, 740, 74), 28)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		add_child(b)
		var dot := Panel.new()
		dot.add_theme_stylebox_override("panel", Kit.style(Figure.COLORS[int(p.color)], Color.WHITE, 3, 20))
		dot.position = Vector2(14, 16)
		dot.size = Vector2(42, 42)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dot)
		var s := Kit.symbol(p.symbol, 26, Kit.INK if (Figure.COLORS[int(p.color)] as Color).get_luminance() > 0.45 else Color.WHITE)
		s.position = Vector2(8, 8)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_child(s)
		var m := Kit.label("", 24, Kit.CREAM, Rect2(400, 8, 320, 58), HORIZONTAL_ALIGNMENT_RIGHT)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(m)
		if p.get("bot", false):
			b.add_child(Kit.robot(Vector2(300, 18), 36))
		_rows[n] = b
		_marks[n] = m
		if not _first:
			_first = b
		y += 84
	_vote = Kit.button("", "main", func() -> void: Net.do("vote", chosen), Rect2(160, 930, 460, 84), 30)
	add_child(_vote)
	_skip = Kit.button(tr("Skip the vote"), "second", func() -> void: Net.do("vote", 0), Rect2(640, 930, 260, 84), 28)
	add_child(_skip)
	var back := ColorRect.new()
	back.color = Color("0f3343")
	back.position = Vector2(940, 172)
	back.size = Vector2(820, 400)
	add_child(back)
	_log = Kit.label("", 26, Kit.WHITE, Rect2(964, 182, 780, 380))
	_log.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_log.clip_text = true
	add_child(_log)
	for i in RoundLogic.PHRASES.size():
		var b := Kit.button("", "second", _say.bind(i), Rect2(940 + (i % 2) * 414, 588 + (i / 2) * 54, 406, 46), 20)
		add_child(b)
		_phrases.append(b)
	Net.view_changed.connect(refresh)
	refresh()
	focus_first()

func focus_first() -> void:
	_first.grab_focus()

func _choose(n: int) -> void:
	chosen = n
	refresh()

func _say(i: int) -> void:
	Net.do("say", i * 10 + (chosen if i < RoundLogic.ABOUT else 0))

func _sentence(l: Array) -> String:
	var s: String = tr(RoundLogic.PHRASES[l[1]])
	return "%s: %s" % [Net.name_of(l[0]), s % Net.name_of(l[2]) if l[1] < RoundLogic.ABOUT else s]

func refresh() -> void:
	var v: Dictionary = Net.view
	if not v.has("meeting"):
		return
	var m: Dictionary = v.meeting
	_title.text = tr("%s found the scarf of %s: %s") % [Net.name_of(m.by), Net.name_of(m.found), tr(m.place) if m.place != "" else tr("Bridge")] if m.found else tr("%s rang the bell.") % Net.name_of(m.by)
	var votes: bool = v.phase == "vote"
	var result: bool = v.phase == "result"
	if chosen and (v.known.has(chosen) or not Net.here(chosen)):
		chosen = 0
	for n: int in _rows:
		var out: bool = v.known.has(n)
		var gone: bool = not Net.here(n)
		_rows[n].disabled = out or gone or not v.alive
		_rows[n].modulate = Color(1.0, 0.9, 0.55) if n == chosen else Color.WHITE
		var mark := ""
		if gone: mark = tr("left the room")
		elif result and m.result.count.has(n): mark = tr("%d votes") % m.result.count[n]
		elif out: mark = tr("is out")
		elif m.voted.has(n): mark = tr("voted")
		_marks[n].text = mark
	var can: bool = votes and v.alive and not m.voted.has(Net.me)
	_vote.disabled = not can or chosen == 0
	_vote.text = tr("Vote for %s") % Net.name_of(chosen) if chosen else tr("Choose a player")
	_skip.disabled = not can
	if result:
		var r: Dictionary = m.result
		var text := tr("Nobody leaves: the votes are even.") if r.tie else tr("Nobody leaves the town.")
		if r.out:
			text = tr("%s leaves in a small balloon.") % Net.name_of(r.out) + "\n" + (tr("It was an Impostor!") if r.was == "impostor" else tr("It was not an Impostor."))
		_log.text = text
		_log.add_theme_font_size_override("font_size", 40)
	else:
		var lines: Array = m.talk.map(_sentence)
		if m.has("ghosts"):
			lines.append_array(m.ghosts.map(func(l: Array) -> String: return "(" + tr("ghost") + ") " + _sentence(l)))
		_log.text = "\n".join(lines.slice(-10)) if not lines.is_empty() else tr("Say something with the buttons below. Choose a player first to talk about them.")
	for i in _phrases.size():
		var s: String = tr(RoundLogic.PHRASES[i])
		_phrases[i].text = s % (Net.name_of(chosen).left(12) if chosen else "...") if i < RoundLogic.ABOUT else s
		_phrases[i].disabled = result or (i < RoundLogic.ABOUT and chosen == 0)

func _process(_dt: float) -> void:
	var v: Dictionary = Net.view
	if v.is_empty():
		return
	var s := maxi(0, ceili(float(v.phase_end) - Net.clock()))
	_time.text = {"talk": tr("Talk: %d s"), "vote": tr("Vote: %d s"), "result": "%d s"}.get(v.phase, "%d s") % s
