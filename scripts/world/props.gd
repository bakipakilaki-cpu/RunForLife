class_name Props
extends RefCounted
## Prop factory: scanned Poly Haven models plus procedural mine timbers, rails, crystals, gates and the portal.

const PH := "res://assets/polyhaven/models/%s/%s_1k.gltf"
## Collision layer of solid scenery (wall rocks, mine timbers). Heroes, monsters and the camera stop at it;
## floor and path rays (layer 1 only) ignore it, so nothing is ever placed on top of a rock by accident.
const SOLID := 8
static var _scenes := {}

static func scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		var path := PH % [id, id]
		_scenes[id] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[id]

static func model(parent: Node, id: String, pos: Vector3, rot_y := 0.0, s := 1.0, collide := false) -> Node3D:
	var ps := scene(id)
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	parent.add_child(n)
	n.global_position = pos
	n.rotation.y = rot_y
	n.scale = Vector3.ONE * s
	if collide:
		_add_collision(n)
	return n

static func _add_collision(n: Node3D) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).create_trimesh_collision()

static var _hulls := {}

## Convex hull points of a model, in the model's own space (computed once per model).
static func hull(id: String, n: Node3D) -> PackedVector3Array:
	if _hulls.has(id):
		return _hulls[id]
	var pts := PackedVector3Array()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		if m == null:
			continue
		var xf := Transform3D.IDENTITY
		var node: Node = mi
		while node != n and node != null:
			xf = (node as Node3D).transform * xf
			node = node.get_parent()
		var shp := m.create_convex_shape(true, true)
		for p in shp.points:
			pts.append(xf * p)
	_hulls[id] = pts
	return pts

static func box(parent: Node, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, collide := false, layer := 1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_position = pos
	mi.rotation = rot
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = layer
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		sb.add_child(cs)
		mi.add_child(sb)
	return mi

static func cyl(parent: Node, r: float, h: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	mi.mesh = cm
	mi.material_override = mat
	parent.add_child(mi)
	mi.global_position = pos
	mi.rotation = rot
	return mi

static func wood() -> Material:
	return Mats.pbr("rough_wood", Color(0.72, 0.62, 0.52), 0.6, 1.0, 0.0, true)

static func planks() -> Material:
	return Mats.pbr("wood_planks_dirt", Color(0.8, 0.72, 0.62), 0.5, 1.0, 0.0, true)

static func iron() -> Material:
	return Mats.pbr("rusty_metal_02", Color(0.6, 0.55, 0.5), 1.0, 0.9, 0.8, true)

static func stone() -> Material:
	return Mats.pbr("rock_face_03", Color(0.62, 0.6, 0.57), 0.5, 1.0, 0.0, true)

static func light(parent: Node, pos: Vector3, color: Color, energy := 2.0, rng := 9.0, shadow := true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.3
	l.shadow_enabled = shadow
	l.shadow_bias = 0.06
	l.light_volumetric_fog_energy = 1.2
	l.distance_fade_enabled = true
	l.distance_fade_begin = 38.0
	l.distance_fade_length = 10.0
	l.distance_fade_shadow = 22.0
	parent.add_child(l)
	l.global_position = pos
	return l

static func flicker(l: OmniLight3D, base: float) -> void:
	var tw := l.create_tween().set_loops()
	for i in 6:
		tw.tween_property(l, "light_energy", base * randf_range(0.82, 1.08), randf_range(0.06, 0.2))

# ------------------------------------------------------------------ mine
static func mine_frame(parent: Node, c: Vector3, side: Vector3, fwd: Vector3, w: float, h: float) -> void:
	var post_h := minf(h * 0.82, 3.6)
	var yaw := atan2(-fwd.x, -fwd.z)
	var wm := wood()
	for sgn in [-1.0, 1.0]:
		var p: Vector3 = c + side * sgn * (w * 0.78) + Vector3.UP * post_h * 0.5
		box(parent, Vector3(0.24, post_h, 0.24), p, wm, Vector3(0, yaw, sgn * 0.05), true, SOLID)
	box(parent, Vector3(w * 1.75, 0.26, 0.28), c + Vector3.UP * (post_h + 0.1), wm, Vector3(0, yaw, 0), true, SOLID)
	for k in [-0.35, 0.35]:
		box(parent, Vector3(0.12, 0.12, 2.2), c + Vector3.UP * (post_h + 0.28) + side * w * k, wm, Vector3(0, yaw, 0), true, SOLID)

static func hanging_lantern(parent: Node, pos: Vector3, color := Color(1.0, 0.66, 0.32), energy := 2.6) -> OmniLight3D:
	var m := model(parent, "wooden_lantern_01", pos - Vector3(0, 0.25, 0), randf() * TAU, 1.0)
	var l := light(parent, pos - Vector3(0, 0.2, 0), color, energy, 10.0)
	flicker(l, energy)
	var glow := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	glow.mesh = sm
	glow.material_override = Mats.glow(color, 6.0)
	parent.add_child(glow)
	glow.global_position = pos - Vector3(0, 0.12, 0)
	return l

static func rails(parent: Node, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.5:
		return
	var fwd := d / len
	var side := fwd.cross(Vector3.UP).normalized()
	var yaw := atan2(-fwd.x, -fwd.z)
	var pitch := asin(clampf(fwd.y, -1, 1))
	var im := iron()
	var wm := wood()
	for sgn in [-0.42, 0.42]:
		box(parent, Vector3(0.07, 0.08, len), (a + b) * 0.5 + side * sgn + Vector3.UP * 0.1, im, Vector3(pitch, yaw, 0))
	var n := int(len / 0.8)
	for i in n:
		var p := a.lerp(b, (i + 0.5) / n)
		box(parent, Vector3(1.3, 0.08, 0.2), p + Vector3.UP * 0.04, wm, Vector3(pitch, yaw + randf_range(-0.06, 0.06), 0))

static func cart(parent: Node, pos: Vector3, yaw: float) -> void:
	var wm := planks()
	var im := iron()
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	root.rotation.y = yaw
	box(root, Vector3(1.0, 0.65, 1.5), pos + Vector3.UP * 0.7, wm, Vector3(0, yaw, 0), true)
	for sx in [-0.45, 0.45]:
		for sz in [-0.5, 0.5]:
			var off := Vector3(sx, 0.22, sz).rotated(Vector3.UP, yaw)
			cyl(root, 0.2, 0.08, pos + off, im, Vector3(0, yaw, PI * 0.5))

# ------------------------------------------------------------------ caves
static func crystal_cluster(parent: Node, pos: Vector3, up: Vector3, color := Color(0.45, 0.85, 1.0), n := 6, s := 1.0, lit := true) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.5)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.2
	mat.roughness = 0.08
	mat.metallic_specular = 0.9
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var basis := Basis(Quaternion(Vector3.UP, up.normalized()))
	for i in n:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var h := randf_range(0.25, 0.9) * s
		cm.top_radius = 0.0
		cm.bottom_radius = randf_range(0.05, 0.12) * s
		cm.height = h
		cm.radial_segments = 6
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = mat
		parent.add_child(mi)
		var tilt := Basis(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(), randf_range(0.0, 0.6))
		mi.global_transform = Transform3D(basis * tilt, pos + basis * Vector3(randf_range(-0.25, 0.25), h * 0.45, randf_range(-0.25, 0.25)) * 1.0)
	if lit:
		light(parent, pos + up.normalized() * 0.6, color, 1.6, 7.0, false)

static func mushrooms(parent: Node, pos: Vector3, n := 7) -> void:
	var cap := Mats.glow(Color(0.55, 0.95, 0.75), 2.5)
	var stem := Mats.plain(Color(0.7, 0.72, 0.66), 0.6)
	for i in n:
		var p := pos + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
		var h := randf_range(0.06, 0.2)
		cyl(parent, 0.012, h, p + Vector3.UP * h * 0.5, stem, Vector3.ZERO, 6)
		var c := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(0.03, 0.07)
		sm.height = sm.radius
		sm.is_hemisphere = true
		c.mesh = sm
		c.material_override = cap
		parent.add_child(c)
		c.global_position = p + Vector3.UP * h

static func bones_pile(parent: Node, pos: Vector3, n := 6) -> void:
	var ps: PackedScene = load("res://assets/characters/bones.glb")
	if ps == null:
		return
	for i in n:
		var b := ps.instantiate() as Node3D
		parent.add_child(b)
		Mats.dress(b, false)
		# keep one random piece
		var kids := b.find_children("*", "MeshInstance3D", true, false)
		var keep := randi() % 2
		for k in kids.size():
			if k != keep:
				kids[k].visible = false
			else:
				kids[k].position = Vector3.ZERO
		b.global_position = pos + Vector3(randf_range(-0.9, 0.9), 0.0, randf_range(-0.9, 0.9))
		b.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, [-1.0, 1.0].pick_random() * randf_range(1.38, 1.55) if keep == 1 else randf_range(-0.3, 0.3))

# ------------------------------------------------------------------ fx
static var _dot: Texture2D

static func _flames(parent: Node, pos: Vector3, s: float, amount: int, life: float, size: Vector2, c0: Color, c1: Color, additive: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.1 * s
	pm.gravity = Vector3(0, 1.4 if additive else 0.35, 0)
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.45
	pm.scale_min = 0.5
	pm.scale_max = 1.1
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	var curve := CurveTexture.new()
	var cv := Curve.new()
	if additive:
		cv.add_point(Vector2(0, 0.5))
		cv.add_point(Vector2(0.25, 1.0))
		cv.add_point(Vector2(1, 0.0))
	else:
		cv.add_point(Vector2(0, 0.3))
		cv.add_point(Vector2(1, 1.0))
	curve.curve = cv
	pm.scale_curve = curve
	var grad := GradientTexture1D.new()
	var g := Gradient.new()
	g.set_color(0, c0)
	g.set_color(1, c1)
	if additive:
		g.add_point(0.45, Color(1.0, 0.45, 0.1, 0.8))
	grad.gradient = g
	pm.color_ramp = grad
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft_dot()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.3
	q.material = m
	p.draw_pass_1 = q
	parent.add_child(p)
	p.global_position = pos
	return p

static func soft_dot() -> Texture2D:
	if _dot == null:
		var gt := GradientTexture2D.new()
		gt.width = 32
		gt.height = 32
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		gt.gradient = g
		_dot = gt
	return _dot

static func dust_motes(parent: Node, pos: Vector3, extent: Vector3, color := Color(1.0, 0.9, 0.75, 0.5)) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 160
	p.lifetime = 9.0
	p.preprocess = 9.0
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extent
	pm.gravity = Vector3(0, -0.01, 0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.06
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.2
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.01, 0.01)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = soft_dot()
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.3
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 0.4
	m.distance_fade_max_distance = 1.6
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(-extent * 1.5, extent * 3.0)
	parent.add_child(p)
	p.global_position = pos
	return p

static func drips(parent: Node, pos: Vector3, extent: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 24
	p.lifetime = 1.6
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = extent
	pm.gravity = Vector3(0, -9.8, 0)
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.008, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.albedo_color = Color(0.7, 0.85, 0.95, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-extent.x, -12, -extent.z), Vector3(extent.x * 2, 14, extent.z * 2))
	parent.add_child(p)
	p.global_position = pos
	return p

static func fire(parent: Node, pos: Vector3, s := 1.0) -> OmniLight3D:
	# charred logs + glowing embers
	var logm := StandardMaterial3D.new()
	logm.albedo_color = Color(0.018, 0.014, 0.012)
	logm.roughness = 1.0
	logm.emission_enabled = true
	logm.emission = Color(1.0, 0.22, 0.03)
	logm.emission_energy_multiplier = 0.0
	var ember := StandardMaterial3D.new()
	ember.albedo_color = Color(0.02, 0.01, 0.01)
	ember.emission_enabled = true
	ember.emission = Color(1.0, 0.28, 0.05)
	ember.emission_energy_multiplier = 1.4
	var bed := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.11 * s
	bm.height = 0.08 * s
	bm.radial_segments = 12
	bm.rings = 4
	bm.material = ember
	bed.mesh = bm
	bed.layers = 1 << 9
	parent.add_child(bed)
	bed.global_position = pos + Vector3.UP * 0.01
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		var lg := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03 * s
		cm.bottom_radius = 0.04 * s
		cm.height = 0.38 * s
		cm.radial_segments = 8
		cm.material = logm
		lg.mesh = cm
		lg.layers = 1 << 9
		parent.add_child(lg)
		lg.global_position = pos + Vector3(cos(a), 0, sin(a)) * 0.14 * s + Vector3.UP * 0.08 * s
		lg.look_at(pos + Vector3.UP * 0.16 * s, Vector3.UP)
		lg.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	_flames(parent, pos, s, 90, 0.75, Vector2(0.2, 0.32) * s, Color(1.0, 0.85, 0.5), Color(0.7, 0.12, 0.02, 0.0), true)
	_flames(parent, pos + Vector3.UP * 0.25 * s, s, 18, 2.6, Vector2(0.5, 0.5) * s, Color(0.12, 0.1, 0.09, 0.35), Color(0.05, 0.05, 0.05, 0.0), false)
	var l := light(parent, pos + Vector3.UP * 0.4, Color(1.0, 0.6, 0.28), 3.0 * s, 11.0)
	l.light_cull_mask = l.light_cull_mask & ~(1 << 9)
	flicker(l, 3.0 * s)
	return l
