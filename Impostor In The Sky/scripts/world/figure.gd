class_name Figure
extends Node3D
## One player: a sky mechanic with a long coat, a leather cap with goggles and a scarf. Color and symbol, so nobody
## depends on color alone.

const COLORS := [Color("e4572e"), Color("2e6fd8"), Color("f2b91f"), Color("2f9e6b"), Color("8e5bd0"), Color("eef2f4"), Color("2b3442"), Color("f08fc0")]
const DYES := [Color("6e1a14"), Color("19365f"), Color("a26c14"), Color("1d452d"), Color("432d60"), Color("a19b8c"), Color("191b20"), Color("95506e")]      # the same colors as real cloth
const COLOR_NAMES := ["Red", "Blue", "Yellow", "Green", "Purple", "White", "Black", "Pink"]
const SYMBOLS := ["star", "drop", "bolt", "leaf", "moon", "bell", "anchor", "heart"]
const SCARVES := [Color("ffd35c"), Color("f4f7f6"), Color("2c7a86"), Color("e4572e"), Color("2b3442"), Color("9fe0f0")]
const SCARF_DYES := [Color("a87a24"), Color("a09a8a"), Color("17464f"), Color("7c2618"), Color("272c34"), Color("6695a5")]
const SKINS := [Color(0.90, 0.84, 0.80), Color(0.84, 0.75, 0.68), Color(0.68, 0.53, 0.45), Color(0.92, 0.85, 0.80), Color(0.55, 0.40, 0.33), Color(0.88, 0.80, 0.75), Color(0.78, 0.65, 0.56), Color(0.90, 0.82, 0.77)]

var target := Vector2.ZERO
var target_yaw := 0.0
var moving := false
var show_name := true

var _legs: Array[Node3D] = []       # only for the plain figure
var _t := 0.0
var _eyes: Node3D
var _pale := false
var _moves: AnimationPlayer
var _bones: Skeleton3D
var _man := true
var _tail: ShaderMaterial
var _fly := 0.0
var _was := Vector2.INF
var _speed := 0.0
var _now := ""

static var _symbols: Array = []

static func symbol(i: int) -> Texture2D:
	if _symbols.is_empty():        # kept for good: a picture that nobody holds is gone before it is drawn
		_symbols = SYMBOLS.map(func(n: String) -> Texture2D: return load("res://assets/symbols/%s.svg" % n))
	return _symbols[clampi(i, 0, SYMBOLS.size() - 1)]

func eyes(on: bool) -> void:
	if on and not _eyes:
		_eyes = Node3D.new()
		var y := 1.59
		var z := 0.26
		if _bones:
			y = 1.69 if _man else 1.62
			z = 0.125 if _man else 0.075
		for x: float in [-0.1, 0.1] if not _bones else [-0.032, 0.032]:
			var b := Harbor.box(Vector3(0.12, 0.09, 0.05) if not _bones else Vector3(0.026, 0.014, 0.012), Vector3(x, y, z), Color("ff3b1f"))
			var s := (b.mesh as BoxMesh).material as StandardMaterial3D
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			s.disable_fog = true
			s.albedo_color = Color(6.0, 0.9, 0.3) if _bones else s.albedo_color
			_eyes.add_child(b)
		_at_bone(_eyes, "Bip01 Head") if _bones else add_child(_eyes)
	elif not on and _eyes:
		_eyes.queue_free()
		_eyes = null

## Things that are placed for a standing player and then follow one bone.
func _at_bone(n: Node3D, bone: String) -> void:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	_bones.add_child(a)
	n.transform = _bones.get_bone_global_rest(_bones.find_bone(bone)).affine_inverse() * n.transform
	a.add_child(n)

func dress(p: Dictionary, ghost := false) -> void:
	_pale = ghost
	_eyes = null
	_bones = null
	_moves = null
	_tail = null
	for c in get_children():
		c.queue_free()
	_legs.clear()
	if Look.plain():
		_boxes(p)
	else:
		_person(p, ghost)
	if show_name:
		_sign(p)

func _sign(p: Dictionary) -> void:
	var l := Label3D.new()
	l.text = str(p.name)
	l.font_size = 56
	l.outline_size = 14
	l.pixel_size = 0.0045
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 2.05
	add_child(l)
	if p.get("bot", false):     # everybody can see who is a computer player
		var r := Sprite3D.new()
		r.texture = load("res://assets/ui/robot.svg")
		r.pixel_size = 0.0028
		r.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		r.position.y = 2.36
		add_child(r)

static var _shared := {}

static func _paint(shader: String, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/%s.gdshader" % shader)
	for k: String in values:
		m.set_shader_parameter(k, values[k])
	return m

static func _hard(k: String) -> Material:                  # materials that are the same for everybody
	if not _shared.has(k):
		var m := StandardMaterial3D.new()
		match k:
			"leather":
				m.albedo_texture = load("res://assets/real/brown_leather_c.jpg")
				m.albedo_color = Color(0.95, 0.85, 0.75)
				m.normal_enabled = true
				m.normal_texture = load("res://assets/real/brown_leather_n.jpg")
				m.uv1_scale = Vector3(1.5, 1.5, 1)
				m.roughness = 0.55
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
			"brass":
				m.albedo_color = Color(0.80, 0.58, 0.28)
				m.metallic = 1.0
				m.roughness = 0.3
			"lens":
				m.albedo_color = Color(0.05, 0.10, 0.12)
				m.metallic = 0.4
				m.roughness = 0.05
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shared[k] = m
	return _shared[k]

func _person(p: Dictionary, ghost: bool) -> void:
	var c := int(p.color)
	_man = c % 2 == 0
	var who := "man" if _man else "woman"
	var n: Node3D = (load("res://assets/people/%s.scn" % who) as PackedScene).instantiate()
	add_child(n)
	_bones = n.get_node("Skeleton3D")
	_moves = n.get_node("Moves")
	var body: MeshInstance3D = _bones.get_node("Body")
	var dye: Color = DYES[c]
	var wool: Color = SCARF_DYES[int(p.scarf)]
	var weave := {"weave_c": load("res://assets/real/rough_linen_c.jpg"), "weave_n": load("res://assets/real/rough_linen_n.jpg")}
	var knit := {"weave_c": load("res://assets/real/wool_boucle_c.jpg"), "weave_n": load("res://assets/real/wool_boucle_n.jpg")}
	var pic := func(part: String) -> Dictionary: return {"color_map": load("res://assets/people/%s_%s_c.jpg" % [who, part]), "normal_map": load("res://assets/people/%s_%s_n.jpg" % [who, part]), "spec_map": load("res://assets/people/%s_%s_s.jpg" % [who, part]), "skin": SKINS[c]}
	_tail = _paint("tail", knit.merged({"dye": wool}))
	if ghost:
		body.material_override = _paint("ghost", {"dye": dye})
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var hair := StandardMaterial3D.new()
		hair.albedo_texture = load("res://assets/people/%s_hair.png" % who)
		hair.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		hair.alpha_scissor_threshold = 0.4
		hair.cull_mode = BaseMaterial3D.CULL_DISABLED
		hair.roughness = 0.6
		var list := [_paint("body", (pic.call("body") as Dictionary).merged({"dye": dye, "weave_c": weave.weave_c})), _paint("head", pic.call("head")), hair,
			_paint("cloth", weave.merged({"dye": dye, "scale": 7.0, "folds": 1.0})), _hard("leather"), _hard("brass"), _hard("lens"), _paint("cloth", knit.merged({"dye": wool, "scale": 1.0, "wool": 1.0}))]
		for i in list.size():
			body.set_surface_override_material(i, list[i])
		for front: bool in [true, false]:      # the symbol on the chest and on the back
			var s := Sprite3D.new()
			s.texture = symbol(int(p.symbol))
			s.pixel_size = 0.0021 if not front else 0.0011
			s.modulate = Color(0.66, 0.62, 0.53) if DYES[c].get_luminance() < 0.32 else Color("1c2530")
			s.shaded = true
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			var y := (1.33 if _man else 1.27) if front else (1.27 if _man else 1.20)
			s.transform = Transform3D(Basis(Vector3.RIGHT, -0.12 if front else 0.0) * Basis(Vector3.UP, 0.0 if front else PI), Vector3(-0.105 if front else 0.0, y, (0.142 if _man else 0.115) if front else (-0.182 if _man else -0.142)))
			_at_bone(s, "Bip01 Spine2" if not front else "Bip01 Spine1")
	var strip := MeshInstance3D.new()          # the long end of the scarf
	var q := PlaneMesh.new()
	q.size = Vector2(0.17, 1.0)
	q.subdivide_depth = 16
	q.subdivide_width = 2
	strip.mesh = q
	strip.material_override = _tail if not ghost else _paint("ghost", {"dye": wool})
	strip.custom_aabb = AABB(Vector3(-1, -1.2, -1.2), Vector3(2, 2, 2))
	strip.position = Vector3(0.07, 1.52 if _man else 1.46, -0.105 if _man else -0.09)
	strip.visible = not ghost
	add_child(strip)
	_now = ""
	_play("idle", 0.0)
	_moves.seek(fmod(float(c) * 0.77, 2.0))

func _play(what: String, blend := 0.22, pace := 1.0) -> void:
	_moves.speed_scale = pace
	if _now != what:
		_now = what
		_moves.play({"idle": "idle_breathe_01", "walk": "walk_neutral", "run": "run_slow_01"}[what], blend)

func _box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	return Harbor.box(size, at, color.lerp(Color.WHITE, 0.6) * Color(1, 1, 1, 0.35) if _pale else color)

## The simple figure of the first versions, for tests without a screen.
func _boxes(p: Dictionary) -> void:
	var coat: Color = COLORS[int(p.color)]
	for x: float in [-0.14, 0.14]:
		var leg := Node3D.new()
		leg.position = Vector3(x, 0.5, 0)
		leg.add_child(_box(Vector3(0.2, 0.5, 0.24), Vector3(0, -0.25, 0), Color("4f2f19")))
		add_child(leg)
		_legs.append(leg)
	add_child(_box(Vector3(0.7, 0.9, 0.44), Vector3(0, 0.9, 0), coat))
	add_child(_box(Vector3(0.42, 0.4, 0.4), Vector3(0, 1.5, 0), Color("6b4326")))
	add_child(_box(Vector3(0.52, 0.14, 0.48), Vector3(0, 1.27, 0), SCARVES[int(p.scarf)]))

func _process(delta: float) -> void:
	var k := 1.0 - exp(-14.0 * delta)
	var p := Vector2(position.x, position.z)
	p = target if p.distance_to(target) > 6.0 else p.lerp(target, k)
	position = Vector3(p.x, position.y, p.y)
	rotation.y = lerp_angle(rotation.y, target_yaw, k)
	if _moves:
		if _was != Vector2.INF and delta > 0.0:
			_speed = lerpf(_speed, p.distance_to(_was) / delta, 1.0 - exp(-8.0 * delta))
		_was = p
		if not moving or _speed < 0.25:
			_play("idle")
		elif _speed < 2.0:
			_play("walk", 0.2, clampf(_speed / 1.4, 0.6, 1.5))
		else:
			_play("run", 0.2, clampf(_speed / 3.1, 0.8, 1.45))
		_fly = lerpf(_fly, clampf(_speed / 5.0, 0.0, 1.0) if moving else 0.0, 1.0 - exp(-4.0 * delta))
		_tail.set_shader_parameter("fly", snappedf(_fly, 0.01))
		return
	_t = _t + delta * 11.0 if moving else 0.0
	for i in _legs.size():
		_legs[i].rotation.x = sin(_t + PI * i) * 0.6
