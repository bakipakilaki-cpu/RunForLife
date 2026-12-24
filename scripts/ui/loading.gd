class_name Loading
extends CanvasLayer
## The loading screen: the campfire picture, what is being prepared, a tip and a bar that always moves.
## It stands in front of everything while the cave is built and warmed up, so the player never looks at black.

const TIPS := [
	"Hold block just before a hit lands to parry it.",
	"The mace hits hardest when you jump down from high up.",
	"Shrines save the game and heal both of you.",
	"A heavy attack breaks a raised guard.",
	"Iron passes through the shades. Only light hurts them.",
	"Look for a faint glint near the walls: that is a lost note.",
]

var _root: Control
var _bar: ColorRect
var _track: ColorRect
var _what: Label
var _want := 0.0
var _have := 0.0

func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UIKit.theme()
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.025, 0.02)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	if ResourceLoader.exists("res://assets/ui/loading.jpg"):
		var art := TextureRect.new()
		art.texture = load("res://assets/ui/loading.jpg")
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_root.add_child(art)
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.02, 0.012, 0.01, 0.0), Color(0.02, 0.012, 0.01, 0.92)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0.45)
	gt.fill_to = Vector2(0, 1)
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 90)
	m.add_theme_constant_override("margin_bottom", 70)
	_root.add_child(m)
	var v := UIKit.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_END
	m.add_child(v)
	_what = UIKit.label("Entering the mine…", 26, UIKit.TEXT, true)
	v.add_child(_what)
	v.add_child(UIKit.label(TIPS[randi() % TIPS.size()], 17, Color(0.78, 0.74, 0.66)))
	v.add_child(UIKit.spacer(8))
	_track = ColorRect.new()
	_track.color = Color(1, 1, 1, 0.16)
	_track.custom_minimum_size = Vector2(0, 6)
	v.add_child(_track)
	_bar = ColorRect.new()
	_bar.color = UIKit.AMBER
	_bar.size = Vector2(0, 6)
	_track.add_child(_bar)

func _process(delta: float) -> void:
	_have = lerpf(_have, _want, 1.0 - exp(-10.0 * minf(delta, 0.05)))
	_bar.size = Vector2(_track.size.x * _have, _track.size.y)

## p = 0..1; the picture is on the screen before the next step starts
func step(p: float, what := "") -> void:
	_want = maxf(_want, clampf(p, 0.0, 1.0))
	if what != "":
		_what.text = what
	await get_tree().process_frame

func finish() -> void:
	_want = 1.0
	_have = 1.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.4)
	tw.tween_callback(queue_free)
