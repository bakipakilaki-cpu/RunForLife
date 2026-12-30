class_name Figure
extends Node3D
## One player as simple boxes: boots, long coat, cap with goggles and a scarf. Color and symbol, so nobody depends on
## color alone.

const COLORS := [Color("e4572e"), Color("2e6fd8"), Color("f2b91f"), Color("2f9e6b"), Color("8e5bd0"), Color("eef2f4"), Color("2b3442"), Color("f08fc0")]
const COLOR_NAMES := ["Red", "Blue", "Yellow", "Green", "Purple", "White", "Black", "Pink"]
const SYMBOLS := ["star", "drop", "bolt", "leaf", "moon", "bell", "anchor", "heart"]
const SCARVES := [Color("ffd35c"), Color("f4f7f6"), Color("2c7a86"), Color("e4572e"), Color("2b3442"), Color("9fe0f0")]

var target := Vector2.ZERO
var target_yaw := 0.0
var moving := false
var show_name := true

var _legs: Array[Node3D] = []
var _t := 0.0

static func symbol(i: int) -> Texture2D:
	return load("res://assets/symbols/%s.svg" % SYMBOLS[clampi(i, 0, SYMBOLS.size() - 1)])

func eyes(on: bool) -> void:
	if on and not _eyes:
		_eyes = Node3D.new()
		for x: float in [-0.1, 0.1]:
			var b := Harbor.box(Vector3(0.12, 0.09, 0.05), Vector3(x, 1.59, 0.26), Color("ff3b1f"))
			var s := (b.mesh as BoxMesh).material as StandardMaterial3D
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.disable_fog = true
			_eyes.add_child(b)
		add_child(_eyes)
	elif not on and _eyes:
		_eyes.queue_free()
		_eyes = null

var _eyes: Node3D
var _pale := false

func _box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	return Harbor.box(size, at, color.lerp(Color.WHITE, 0.6) * Color(1, 1, 1, 0.35) if _pale else color)

func dress(p: Dictionary, ghost := false) -> void:
	_pale = ghost
	_eyes = null
	for c in get_children():
		c.queue_free()
	_legs.clear()
	var coat: Color = COLORS[int(p.color)]
	var scarf: Color = SCARVES[int(p.scarf)]
	for x: float in [-0.14, 0.14]:
		var leg := Node3D.new()
		leg.position = Vector3(x, 0.5, 0)
		leg.add_child(_box(Vector3(0.2, 0.5, 0.24), Vector3(0, -0.25, 0), Color("4f2f19")))
		add_child(leg)
		_legs.append(leg)
	add_child(_box(Vector3(0.74, 0.35, 0.46), Vector3(0, 0.55, 0), coat.darkened(0.12)))
	add_child(_box(Vector3(0.6, 0.6, 0.38), Vector3(0, 0.98, 0), coat))
	add_child(_box(Vector3(0.62, 0.08, 0.4), Vector3(0, 0.75, 0), Color("5b3620")))
	for x: float in [-0.39, 0.39]:
		add_child(_box(Vector3(0.16, 0.56, 0.2), Vector3(x, 0.95, 0), coat.darkened(0.2)))
	add_child(_box(Vector3(0.42, 0.4, 0.4), Vector3(0, 1.5, 0), Color("6b4326")))
	add_child(_box(Vector3(0.3, 0.2, 0.06), Vector3(0, 1.43, 0.19), Color("e3ae82")))
	add_child(_box(Vector3(0.38, 0.1, 0.08), Vector3(0, 1.59, 0.2), Color("e0a93f")))
	add_child(_box(Vector3(0.52, 0.14, 0.48), Vector3(0, 1.27, 0), scarf))
	add_child(_box(Vector3(0.14, 0.7, 0.06), Vector3(0.16, 1.0, -0.24), scarf))
	for z: float in [0.2, -0.21]:      # the symbol on the chest and on the back
		var s := Sprite3D.new()
		s.texture = symbol(int(p.symbol))
		s.pixel_size = 0.0028
		s.modulate = Color.WHITE if coat.get_luminance() < 0.7 else Color("16283a")
		s.position = Vector3(-0.13 if z > 0 else 0.0, 1.06, z)
		s.rotation.y = 0.0 if z > 0 else PI
		add_child(s)
	if show_name:
		var l := Label3D.new()
		l.text = str(p.name)
		l.font_size = 56
		l.outline_size = 14
		l.pixel_size = 0.006
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position.y = 2.05
		add_child(l)
		if p.get("bot", false):     # everybody can see who is a computer player
			var r := Sprite3D.new()
			r.texture = load("res://assets/ui/robot.svg")
			r.pixel_size = 0.0034
			r.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			r.position.y = 2.42
			add_child(r)

func _process(delta: float) -> void:
	var k := 1.0 - exp(-14.0 * delta)
	var p := Vector2(position.x, position.z)
	p = target if p.distance_to(target) > 6.0 else p.lerp(target, k)
	position = Vector3(p.x, position.y, p.y)
	rotation.y = lerp_angle(rotation.y, target_yaw, k)
	_t = _t + delta * 11.0 if moving else 0.0
	for i in _legs.size():
		_legs[i].rotation.x = sin(_t + PI * i) * 0.6
