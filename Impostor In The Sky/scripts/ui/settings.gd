extends Control
## The settings: how good the picture is, and the full screen. Opened from the first screen and from the pause menu.

var main: Node
var from_round := false
var _first: Button

const TEXTS := ["Low", "Normal", "High"]

func _ready() -> void:
	if from_round:
		var shade := ColorRect.new()
		shade.color = Color(0.07, 0.09, 0.16, 0.34)
		shade.position = Vector2(-2000, -2000)
		shade.size = Vector2(6000, 6000)
		add_child(shade)
	add_child(Kit.panel(Rect2(480, 170, 960, 740)))
	add_child(Kit.title(tr("Settings"), 960, 100))
	add_child(Kit.label(tr("Picture"), 38, Kit.CREAM, Rect2(560, 270, 800, 56)))
	for i in 3:
		var b := Kit.button(tr(TEXTS[i]), "main" if i == Look.quality() else "second", _choose.bind(i), Rect2(560 + 272 * i, 340, 256, 100), 38)
		add_child(b)
		if i == Look.quality():
			_first = b
	add_child(Kit.label([tr("Low is for weak laptops: a softer picture that moves fast."), tr("Normal is good for most computers."), tr("High is for a strong graphics card.")][Look.quality()], 28, Kit.SOFT, Rect2(560, 456, 800, 50)))
	add_child(Kit.label(tr("Full screen"), 38, Kit.CREAM, Rect2(560, 548, 500, 90)))
	add_child(Kit.button(tr("On") if Look.full() else tr("Off"), "main" if Look.full() else "second", func() -> void:
		Look.set_full(not Look.full())
		_again("full"), Rect2(1104, 548, 256, 92), 38))
	add_child(Kit.button(tr("Back"), "second", back, Rect2(560, 740, 800, 104), 40))
	focus_first()

func focus_first() -> void:
	_first.grab_focus()

func _choose(i: int) -> void:
	if i == Look.quality():
		return
	Look.choose(i, get_tree())
	_again("")

func _again(what: String) -> void:
	main.settings(from_round)
	if what == "full":
		for b in main.screen.get_children():
			if b is Button and b.position.y == 548:
				b.grab_focus()

func back() -> void:
	if from_round:
		main.pause(true)
	else:
		main.menu()
