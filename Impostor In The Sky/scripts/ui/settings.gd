extends Control
## The settings: language, picture, sound, mouse and keys. Opened from the first screen and from the pause menu.

const TEXTS := ["Low", "Normal", "High"]

var main: Node
var from_round := false
var at := "language"                # what has the focus when it opens
var _first: Button
var _marks := {}                    # name -> the button that gets the focus again

func _ready() -> void:
	if from_round:
		main.shade(self)
	add_child(Kit.panel(Rect2(380, 110, 1160, 850)))
	add_child(Kit.title(tr("Settings"), 960, 46))
	_row(tr("Language"), 176)
	for i in 2:
		_pick("language", ["English", "Srpski"][i], i == ["en", "sr"].find(Words.language()), Rect2(850 + 318 * i, 176, 302, 70), func() -> void: main.speak(["en", "sr"][i]))
	_row(tr("Picture"), 260)
	for i in 3:
		_pick("picture", tr(TEXTS[i]), i == Look.quality(), Rect2(850 + 212 * i, 260, 196, 70), func() -> void: Look.choose(i, get_tree()))
	add_child(Kit.label([tr("Low is for weak laptops: a softer picture that moves fast."), tr("Normal is good for most computers."), tr("High is for a strong graphics card.")][Look.quality()], 23, Kit.SOFT, Rect2(440, 334, 1040, 36), HORIZONTAL_ALIGNMENT_RIGHT))
	_row(tr("Full screen"), 382)
	for i in 2:
		_pick("full", [tr("Off"), tr("On")][i], (i == 1) == Look.full(), Rect2(850 + 318 * i, 382, 302, 70), func() -> void: Look.set_full(i == 1))
	_row(tr("Text during a round"), 466)
	for i in 2:
		_pick("big", [tr("Normal"), tr("Big")][i], (i == 1) == Hud.big(), Rect2(850 + 318 * i, 466, 302, 70), func() -> void: main.big_text(i == 1))
	_steps("effects", tr("Sounds"), 550, Sound.volume("effects"), 0, func(v: int) -> void: Sound.set_volume("effects", v))
	_steps("music", tr("Music"), 634, Sound.volume("music"), 0, func(v: int) -> void: Sound.set_volume("music", v))
	_steps("mouse", tr("Mouse speed"), 718, Keys.speed(), 1, Keys.set_speed)
	_marks.keys = Kit.button(tr("Choose your keys"), "second", func() -> void: main.keys(from_round), Rect2(440, 846, 500, 84), 32)
	add_child(_marks.keys)
	add_child(Kit.button(tr("Back"), "main", back, Rect2(980, 846, 500, 84), 36))
	_first = _marks.get(at)
	focus_first()

func focus_first() -> void:
	_first.grab_focus()

func _row(text: String, y: float) -> void:
	add_child(Kit.label(text, 32, Kit.CREAM, Rect2(440, y, 400, 70)))

func _pick(key: String, text: String, on: bool, where: Rect2, act: Callable) -> void:
	var b := Kit.button(text, "main" if on else "second", func() -> void:
		if not on:
			act.call()
			main.settings(from_round, key), where, 28)
	add_child(b)
	if on:
		_marks[key] = b

## A number from least to 10, with a button on each side.
func _steps(key: String, text: String, y: float, now: int, least: int, act: Callable) -> void:
	_row(text, y)
	var show := Kit.label("", 32, Kit.WHITE, Rect2(940, y, 440, 70), HORIZONTAL_ALIGNMENT_CENTER)
	add_child(show)
	var v := [now]
	var draw := func() -> void: show.text = tr("Silent") if v[0] == 0 else "%d / 10" % v[0]
	for way: int in [-1, 1]:
		var b := Kit.button("−" if way < 0 else "+", "second", func() -> void:
			v[0] = clampi(v[0] + way, least, 10)
			act.call(v[0])
			draw.call(), Rect2(850 if way < 0 else 1400, y, 80, 70), 38)
		add_child(b)
		if way > 0:
			_marks[key] = b
	draw.call()

func back() -> void:
	if from_round:
		main.pause(true)
	else:
		main.menu()
