extends SceneTree
## Builds the real town once and saves it as assets/world/town.scn. Run it after every change here:
##   godot --headless --path . -s scripts/bake/bake.gd
## The town must fit Harbor: the same islands, bridges, houses and places.

const OUT := "res://assets/world/"
var b := Build.new()
var town := Node3D.new()
var mats := {}
var grass := {}                     # name -> places for many small things
var leaves: Array[Transform3D] = []

func _tex(n: String) -> Texture2D:
	return load("res://assets/real/" + n)

func _real(n: String, tint := Color.WHITE, bump := 1.0, shine := 1.0, grime := 0.0, gray := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/real.gdshader")
	for k: Array in [["color_map", "c"], ["normal_map", "n"], ["arm_map", "a"]]:
		m.set_shader_parameter(k[0], _tex("%s_%s.jpg" % [n, k[1]]))
	m.set_shader_parameter("noise", load("res://assets/world/noise.png"))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("bump", bump)
	m.set_shader_parameter("shine", shine)
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("gray", gray)
	return m

func _plain(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	m.vertex_color_use_as_albedo = true
	return m

func _leaf(tint: Color, sway: float, picture: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/leaf.gdshader")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("cut", picture != "")
	if picture != "":
		m.set_shader_parameter("color_map", _tex(picture))
	return m

func _cloth(a: Color, c: Color, stripes: float, wave: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/cloth.gdshader")
	m.set_shader_parameter("weave_c", _tex("rough_linen_c.jpg"))
	m.set_shader_parameter("weave_n", _tex("rough_linen_n.jpg"))
	m.set_shader_parameter("dye", a)
	m.set_shader_parameter("dye2", c)
	m.set_shader_parameter("stripes", stripes)
	m.set_shader_parameter("scale", 3.0)
	m.set_shader_parameter("wave", wave)
	return m

func _materials() -> void:
	mats = {
		"stone_wall": _real("rustic_stone_wall_02", Color(1.0, 0.97, 0.92), 1.2, 1.0, 0.8), "brick": _real("medieval_red_brick", Color(1.0, 0.94, 0.9), 1.1, 1.0, 0.7),
		"plaster": _real("white_plaster_02", Color(1.22, 1.19, 1.12), 1.3, 1.0, 1.0, 0.7), "beam": _real("rough_wood", Color(1.05, 0.93, 0.82), 1.2, 1.0, 0.3),
		"planks": _real("weathered_brown_planks", Color(1.25, 1.12, 1.0), 1.2, 1.0, 0.2), "boards": _real("brown_planks_03", Color(1.1, 0.95, 0.8), 1.2, 1.0, 0.2),
		"pine": _real("raw_plank_wall", Color.WHITE, 1.1, 1.0, 0.8), "tiles": _real("clay_roof_tiles_02", Color(0.86, 0.80, 0.78), 1.6, 1.0),
		"slate": _real("roof_slates_03", Color.WHITE, 1.5, 0.8), "metal": _real("green_metal_rust", Color(1.5, 1.5, 1.5), 1.0, 0.9, 0.0, 0.2),
		"paint": _real("brown_planks_03", Color(2.0, 2.0, 2.0), 0.7, 0.75, 0.2, 1.0), "cap": _real("white_plaster_02", Color(0.98, 0.95, 0.90), 2.4, 1.0, 0.8, 0.5),
		"rock": _real("cliff_side", Color(0.80, 0.80, 0.80), 2.2, 1.0, 0.0, 0.45), "bark": _real("bark_brown_02", Color(0.95, 0.9, 0.85), 1.5), "leather": _real("brown_leather"),
		"clay": _plain(Color(0.56, 0.27, 0.17), 0.85), "brass": _plain(Color(0.86, 0.62, 0.28), 0.28, 1.0), "copper": _plain(Color(0.62, 0.40, 0.30), 0.42, 0.9), "iron": _plain(Color(0.12, 0.12, 0.13), 0.5, 0.7), "dark": _plain(Color(0.03, 0.03, 0.035), 1.0),
		"curtain": _cloth(Color(0.70, 0.66, 0.58), Color.WHITE, 0.0, 0.0), "rope": _cloth(Color(0.42, 0.33, 0.21), Color.WHITE, 0.0, 0.0), "jute": _cloth(Color(0.40, 0.29, 0.17), Color.WHITE, 0.0, 0.0), "awning_red": _cloth(Color(0.40, 0.075, 0.05), Color(0.74, 0.69, 0.59), 1.4, 0.012), "awning_green": _cloth(Color(0.07, 0.20, 0.10), Color(0.74, 0.69, 0.59), 1.4, 0.012), "awning_yellow": _cloth(Color(0.58, 0.36, 0.06), Color(0.74, 0.69, 0.59), 1.4, 0.012), "awning_blue": _cloth(Color(0.09, 0.20, 0.36), Color(0.74, 0.69, 0.59), 1.4, 0.012),
		"leaves": _leaf(Color(0.62, 0.66, 0.50), 0.06, "twig.svg"), "blades": _leaf(Color(0.30, 0.37, 0.13), 0.05, ""), "petals": _leaf(Color.WHITE, 0.02, ""),
	}
	var g := StandardMaterial3D.new()
	g.albedo_color = Color(0.10, 0.13, 0.16, 0.42)
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.roughness = 0.04
	g.metallic_specular = 0.9
	mats["glass"] = g
	var l := StandardMaterial3D.new()
	l.albedo_color = Color(1.0, 0.86, 0.62)
	l.emission_enabled = true
	l.emission = Color(1.0, 0.72, 0.38)
	l.emission_energy_multiplier = 1.6
	mats["light"] = l
	var gr := ShaderMaterial.new()
	gr.shader = load("res://assets/shaders/ground.gdshader")
	for k: Array in [["stone", "cobblestone_floor_04"], ["flat", "pavement_02"], ["grass", "leafy_grass"], ["earth", "grass_path_2"]]:
		gr.set_shader_parameter(k[0] + "_c", _tex(k[1] + "_c.jpg"))
		gr.set_shader_parameter(k[0] + "_n", _tex(k[1] + "_n.jpg"))
	gr.set_shader_parameter("stone_a", _tex("cobblestone_floor_04_a.jpg"))
	gr.set_shader_parameter("noise", load("res://assets/world/noise.png"))
	mats["ground"] = gr

func at(x: float, y: float, z: float, yaw := 0.0, s := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * s), Vector3(x, y, z))

## Everything built since the last call becomes one group.
func flush(name: String, parent: Node3D = town, shadow := true) -> Node3D:
	var n := Node3D.new()
	n.name = name
	parent.add_child(n)
	n.owner = town
	for m: String in b.parts:
		if (b.parts[m][4] as PackedInt32Array).is_empty():
			continue
		var i := MeshInstance3D.new()
		i.name = m
		i.mesh = b.mesh(m)
		i.mesh.surface_set_material(0, mats[m])
		if m in ["glass", "dark", "curtain", "light"] or not shadow:
			i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(i)
		i.owner = town
	b.parts.clear()
	return n

func many(name: String, mesh: Mesh, mat: Material, list: Array, colors: Array, parent: Node3D, shadow: bool, far := 0.0) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var f := PackedFloat32Array()                # without a screen Godot forgets the places, so they are saved apart
	for i in list.size():
		var t: Transform3D = list[i]
		var c: Color = colors[i]
		f.append_array(PackedFloat32Array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z, c.r, c.g, c.b, c.a]))
	var n := MultiMeshInstance3D.new()
	n.name = name
	n.multimesh = mm
	n.set_meta("count", list.size())
	n.set_meta("places", f)
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visibility_range_end = far
	n.visibility_range_end_margin = far * 0.1
	parent.add_child(n)
	n.owner = town

func model(n: String, t: Transform3D, parent: Node3D, only := "") -> void:
	var s: Node3D = load("res://assets/models/%s/%s.gltf" % [n, n]).instantiate()
	for c in s.find_children("*", "MeshInstance3D"):
		if only == "" or str(c.name).begins_with(only):
			var i := MeshInstance3D.new()
			i.name = n
			i.mesh = c.mesh
			var x := (c as Node3D).transform
			var p := c.get_parent()
			while p != s and p is Node3D:
				x = p.transform * x
				p = p.get_parent()
			if only != "":
				x.origin = Vector3.ZERO
			i.transform = t * x
			parent.add_child(i, true)
			i.owner = town
	s.free()

# ---------------------------------------------------------------- the pieces

var _n1 := FastNoiseLite.new()

func _edge(r: Rect2, ang: float) -> float:                # how far the ground goes from the middle
	var c := cos(ang)
	var s := sin(ang)
	var hx := r.size.x / 2 + 1.5
	var hy := r.size.y / 2 + 1.5
	var p := 9.0
	return pow(pow(absf(c) / hx, p) + pow(absf(s) / hy, p), -1.0 / p)

func island(name: String, r: Rect2, deep: float) -> void:
	var c := r.get_center()
	var n := 144
	var rings := 46
	var first := -1
	var houses := Harbor.BLOCKS.filter(func(q: Rect2) -> bool: return r.encloses(q))
	for j in rings + 1:
		for i in n + 1:
			var a := TAU * i / n
			var k := float(j) / rings
			var e := _edge(r, a)
			var far := e * k * (1.0 + 0.02 * _n1.get_noise_2d(cos(a) * 60.0 + c.x, sin(a) * 60.0) * k)
			var p := Vector2(cos(a), sin(a)) * far
			var w := c + p
			var inside := r.grow(-0.1).has_point(w)
			var y := 0.018 * _n1.get_noise_2d(w.x * 9.0, w.y * 9.0) - (0.0 if inside else 0.25 * smoothstep(0.7, 1.6, maxf(maxf(r.position.x - w.x, w.x - r.end.x), maxf(r.position.y - w.y, w.y - r.end.y))))
			var stone := 1.0
			var green := 0.0
			var edge := minf(minf(w.x - r.position.x, r.end.x - w.x), minf(w.y - r.position.y, r.end.y - w.y))
			var way := absf(p.x) < 2.6 or absf(p.y) < 2.6          # the ways to the bridges stay stone
			if not way:
				green = clampf(1.0 - (edge - 0.2) / 1.3, 0.0, 1.0)
				var corner := absf(p.x) / (r.size.x / 2) + absf(p.y) / (r.size.y / 2)
				green = maxf(green, smoothstep(1.52, 1.72, corner))
			for h: Rect2 in houses:
				var d := Vector2(maxf(maxf(h.position.x - w.x, w.x - h.end.x), 0.0), maxf(maxf(h.position.y - w.y, w.y - h.end.y), 0.0)).length()
				stone = minf(stone, 0.35 + d * 0.9)
			stone = minf(stone, 1.0 - green)
			var flat := smoothstep(3.55, 3.45, p.length()) if name == "Town Square" else 0.0
			var v := b.point("ground", Vector3(w.x, y, w.y), Vector3.UP, w, Color(stone, flat, green))
			first = v if first < 0 else first
			if green > 0.45 and j > 0 and j % 1 == 0:
				for q in 3:
					var g := w + Vector2(b.rng.randf_range(-0.35, 0.35), b.rng.randf_range(-0.35, 0.35))
					if not houses.any(func(h: Rect2) -> bool: return h.grow(0.05).has_point(g)):
						_tuft(name, Vector3(g.x, y - 0.02, g.y), b.rng.randf_range(0.7, 1.5) * (0.6 + green * 0.5))
	for j in rings:
		for i in n:
			var q := first + j * (n + 1) + i
			b.face("ground", [q, q + n + 1, q + 1, q + 1, q + n + 1, q + n + 2])
	# the rock under the island
	first = -1
	var lay := 26
	for j in lay + 1:
		for i in n + 1:
			var a := TAU * i / n
			var k := float(j) / lay
			var e := _edge(r, a) * (1.0 + 0.02 * _n1.get_noise_2d(cos(a) * 60.0 + c.x, sin(a) * 60.0))
			var shape := lerpf(1.0, 0.10, pow(k, 1.25)) + 0.06 * sin(k * 9.0) * (1.0 - k)
			var q3 := Vector3(cos(a) * 30.0 + c.x, k * deep * 3.0, sin(a) * 30.0 + c.y)
			var bump := _n1.get_noise_3dv(q3 * 1.6) * 2.4 + _n1.get_noise_3dv(q3 * 5.0) * 0.9 + _n1.get_noise_3dv(q3 * 14.0) * 0.28
			var rad := e * shape + bump * smoothstep(0.0, 0.10, k) * (0.6 + k)
			var y := -0.28 - k * deep - (0.5 * absf(_n1.get_noise_2d(cos(a) * 200.0, sin(a) * 200.0 + k * 40.0)) if j > 0 else 0.0)
			if j == 0:                                      # the rock starts exactly where the ground ends
				var w := c + Vector2(cos(a), sin(a)) * rad
				y = 0.02 - 0.25 * smoothstep(0.7, 1.6, maxf(maxf(r.position.x - w.x, w.x - r.end.x), maxf(r.position.y - w.y, w.y - r.end.y)))
			var moss := clampf(1.0 - k * 7.0, 0.0, 1.0)
			var v := b.point("rock", Vector3(c.x + cos(a) * rad, y, c.y + sin(a) * rad), Vector3.ZERO, Vector2(a * (r.size.x + r.size.y) / 4.0, k * deep * 1.15) / 5.0, Color(1, 1, 1).lerp(Color(0.45, 0.62, 0.28), moss) * (1.0 - 0.35 * k))
			first = v if first < 0 else first
	for j in lay:
		for i in n:
			var q := first + j * (n + 1) + i
			b.face("rock", [q, q + n + 1, q + 1, q + 1, q + n + 1, q + n + 2])
	_smooth("rock", first, n + 1)
	_smooth("ground", 0, n + 1)

## Soft normals from the triangles.
func _smooth(m: String, from: int, row: int) -> void:
	var p: Array = b.parts[m]
	var pts: PackedVector3Array = p[0]
	var ids: PackedInt32Array = p[4]
	var nn := PackedVector3Array()
	nn.resize(pts.size())
	for i in range(0, ids.size(), 3):
		if ids[i] < from:
			continue
		var f := (pts[ids[i + 2]] - pts[ids[i]]).cross(pts[ids[i + 1]] - pts[ids[i]])
		for k in 3:
			nn[ids[i + k]] += f
	for i in range(from, pts.size(), row):             # first and last column are the same place
		var s := nn[i] + nn[i + row - 1]
		nn[i] = s
		nn[i + row - 1] = s
	var out: PackedVector3Array = p[1]
	for i in range(from, pts.size()):
		out[i] = nn[i].normalized() if nn[i].length() > 0.0 else Vector3.UP
	p[1] = out

func _tuft(name: String, p: Vector3, s: float) -> void:
	if not grass.has(name):
		grass[name] = [[], []]
	grass[name][0].append(Transform3D(Basis(Vector3.UP, b.rng.randf() * TAU).scaled(Vector3(s, s * b.rng.randf_range(0.7, 1.3), s)), p))
	var v := b.rng.randf_range(0.75, 1.3)
	grass[name][1].append(Color(v * b.rng.randf_range(0.85, 1.35), v, v * b.rng.randf_range(0.7, 1.1), 1.0))

func _blades() -> ArrayMesh:
	var q := Build.new()
	q.rng.seed = 7
	for i in 11:
		var a := q.rng.randf() * TAU
		var o := Vector3(q.rng.randf_range(-0.10, 0.10), 0, q.rng.randf_range(-0.10, 0.10))
		var h := q.rng.randf_range(0.09, 0.24)
		var lean := Vector3(cos(a), 0, sin(a)) * q.rng.randf_range(0.02, 0.11)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.0075
		var c0 := Color(0.45, 0.5, 0.4, 0.0)
		var c1 := Color(0.85, 0.9, 0.8, 0.35)
		var c2 := Color(1.25, 1.2, 0.95, 1.0)
		var nn := (Vector3.UP + lean * 3.0).normalized()
		var k := q.point("blades", o - side, nn, Vector2.ZERO, c0)
		q.point("blades", o + side, nn, Vector2.ZERO, c0)
		q.point("blades", o - side * 0.8 + lean * 0.3 + Vector3(0, h * 0.55, 0), nn, Vector2.ZERO, c1)
		q.point("blades", o + side * 0.8 + lean * 0.3 + Vector3(0, h * 0.55, 0), nn, Vector2.ZERO, c1)
		q.point("blades", o + lean + Vector3(0, h, 0), nn, Vector2.ZERO, c2)
		q.face("blades", [k, k + 2, k + 1, k + 1, k + 2, k + 3, k + 2, k + 4, k + 3])
	return _raw(q, "blades")

func _raw(q: Build, m: String) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	for i in 4:
		a[[Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR][i]] = q.parts[m][i]
	a[Mesh.ARRAY_INDEX] = q.parts[m][4]
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out

func _flower(want: bool) -> ArrayMesh:                              # a small plant with a few flowers
	var q := Build.new()
	q.rng.seed = 3
	for i in 40:
		var d := Vector3(q.rng.randf_range(-1, 1), q.rng.randf_range(0.2, 1.4), q.rng.randf_range(-1, 1)).normalized()
		var p := d * q.rng.randf_range(0.05, 0.13)
		var bloom := i % 3 == 0
		var u := d.cross(Vector3.UP).normalized() * (0.030 if bloom else 0.022)
		var v := u.cross(d) if bloom else d * 0.045
		var col := Color(1, 1, 1, 0.6) if bloom else Color(0.13, 0.24, 0.07, 0.4)
		if bloom != want:
			continue
		if bloom:
			var k := q.point("petals", p + d * 0.02, d, Vector2.ZERO, Color(1.0, 0.8, 0.3, 0.6))
			for e in 11:
				var an := TAU * e / 10
				q.point("petals", p + d * 0.018 + (u * cos(an) + v * sin(an)) * (1.0 if e % 2 else 0.72), (d + (u * cos(an) + v * sin(an)) * 12.0).normalized(), Vector2.ONE, col)
				if e:
					q.face("petals", [k, k + e, k + e + 1])
		else:
			var k := q.point("petals", p - u, d, Vector2.ZERO, col)
			q.point("petals", p + v, d, Vector2.ZERO, col)
			q.point("petals", p + u, d, Vector2.ZERO, col)
			q.point("petals", p - v * 0.8, d, Vector2.ZERO, col)
			q.face("petals", [k, k + 1, k + 2, k, k + 2, k + 3])
	return _raw(q, "petals")

func tree(t: Transform3D, h: float, seed_: int) -> void:
	b.rng.seed = seed_
	_branch(t.origin - Vector3(0, 0.2, 0), Vector3(0.05, 1, 0.03).normalized(), h * 0.40, h * 0.040, 0, t.origin + Vector3(0, h * 0.68, 0))

func _branch(p: Vector3, d: Vector3, l: float, r: float, deep: int, mid: Vector3) -> void:
	var pts := [p]
	var v := d
	for i in 5:
		v = (v + Vector3(b.rng.randf_range(-0.16, 0.16), b.rng.randf_range(-0.02, 0.14), b.rng.randf_range(-0.16, 0.16))).normalized()
		pts.append(pts[-1] + v * l / 5)
	if deep == 0:
		b.lathe("bark", Transform3D(Basis(), p), [[r * 2.3, 0.0], [r * 1.6, 0.22], [r * 1.2, 0.5], [r * 1.02, 0.9]], 12)
	b.tube("bark", pts, r, r * 0.62, 10 if deep == 0 else 6 if deep < 3 else 4)
	if deep >= 2:
		for i in range(1, 6):
			for k in 2 if deep == 2 else 3:
				var o := (Vector3(b.rng.randfn(), b.rng.randfn() * 0.7 + 0.15, b.rng.randfn())).normalized()
				_twig(pts[i], (o + v * 0.6).normalized(), b.rng.randf_range(0.42, 0.68), mid)
	if deep >= 3:
		return
	var kids: int = [4, 4, 3][deep]
	var spin := b.rng.randf() * TAU
	for i in kids:
		var a := spin + TAU * i / kids + b.rng.randf_range(-0.4, 0.4)
		var side := v.cross(Vector3(cos(a), 0.2, sin(a))).normalized()
		var open := b.rng.randf_range(0.5, 0.95) if i else 0.2
		_branch(pts[5] if i < 2 else pts[3 + i % 2], (v * cos(open) + side * sin(open)).normalized(), l * b.rng.randf_range(0.62, 0.80), r * 0.56, deep + 1, mid)

func _twig(p: Vector3, d: Vector3, s: float, mid: Vector3) -> void:
	var side := d.cross(Vector3(b.rng.randfn(), b.rng.randfn(), b.rng.randfn())).normalized() * s / 2
	var n := ((p + d * s * 0.5 - mid) * Vector3(1, 1.3, 1)).normalized()
	n = (n + Vector3(0, 0.35, 0)).normalized()
	var deep := clampf((p - mid).length() / 2.6, 0.0, 1.0)
	var v := b.rng.randf_range(0.8, 1.15) * lerpf(0.45, 1.05, deep)
	var c := Color(v * b.rng.randf_range(0.9, 1.25), v, v * 0.9, 0.3)
	var c2 := c
	c2.a = 1.0
	var k := b.point("leaves", p - side, n, Vector2(0, 1), c)
	b.point("leaves", p + side, n, Vector2(1, 1), c)
	b.point("leaves", p + side + d * s, n, Vector2(1, 0), c2)
	b.point("leaves", p - side + d * s, n, Vector2(0, 0), c2)
	b.face("leaves", [k, k + 2, k + 1, k, k + 3, k + 2])

func low_wall(a: Vector2, c: Vector2) -> void:
	var l := a.distance_to(c)
	var t := Transform3D(Basis(Vector3.UP, -(c - a).angle()), Vector3((a.x + c.x) / 2, 0, (a.y + c.y) / 2))
	b.box("stone_wall", t * at(0, 0.30, 0), Vector3(l, 0.72, 0.36), 0.03)
	var n := maxi(1, int(round(l / 0.72)))
	for i in n:
		b.box("cap", t * Transform3D(Basis(Vector3.UP, b.rng.randf_range(-0.02, 0.02)), Vector3(-l / 2 + l * (i + 0.5) / n, 0.715 + b.rng.randf_range(-0.008, 0.008), 0)), Vector3(l / n - 0.012, 0.13, 0.47 + b.rng.randf_range(-0.02, 0.02)), 0.028, b.shade(0.14))

func pillar(x: float, z: float) -> void:
	b.box("stone_wall", at(x, 0.62, z), Vector3(0.56, 1.36, 0.56), 0.03)
	b.box("cap", at(x, 1.35, z), Vector3(0.72, 0.13, 0.72), 0.03)
	b.lathe("cap", at(x, 1.41, z, 45), [[0.42, 0.0], [0.30, 0.10], [0.001, 0.26]], 4)

func lantern(t: Transform3D) -> void:                      # an iron street lamp with a warm light
	b.lathe("iron", t, [[0.17, 0], [0.17, 0.08], [0.11, 0.16], [0.095, 0.5], [0.06, 0.58], [0.05, 0.62], [0.045, 2.5], [0.07, 2.52], [0.07, 2.56], [0.04, 2.6], [0.04, 2.72], [0.10, 2.76], [0.11, 2.80], [0.001, 2.80]], 14)
	for i in 4:
		var q := t * Transform3D(Basis(Vector3.UP, PI / 4 + PI / 2 * i), Vector3.ZERO)
		b.tube("iron", [q * Vector3(0, 2.79, 0.10), q * Vector3(0, 3.16, 0.17)], 0.010, 0.010, 5)
	b.lathe("glass", t * Transform3D(Basis(Vector3.UP, PI / 4), Vector3.ZERO), [[0.095, 2.8], [0.165, 3.16]], 4)
	b.lathe("light", t, [[0.001, 2.84], [0.035, 2.86], [0.045, 2.94], [0.03, 3.02], [0.001, 3.05]], 10)
	b.lathe("iron", t, [[0.21, 3.15], [0.22, 3.17], [0.17, 3.23], [0.07, 3.33], [0.05, 3.40], [0.025, 3.42], [0.03, 3.47], [0.001, 3.52]], 14)

func bridge(r: Rect2) -> void:
	var along := r.size.x > r.size.y
	var c := r.get_center()
	var l := maxf(r.size.x, r.size.y) - 1.2
	var t := Transform3D(Basis(Vector3.UP, PI / 2 if along else 0.0), Vector3(c.x, 0, c.y))
	var n := int(l / 0.235)
	for i in n:
		b.box("planks", t * Transform3D(Basis(Vector3.UP, b.rng.randf_range(-0.012, 0.012)) * Basis(Vector3.BACK, b.rng.randf_range(-0.004, 0.004)), Vector3(b.rng.randf_range(-0.03, 0.03), -0.004 + b.rng.randf_range(-0.008, 0.006), -l / 2 + l * (i + 0.5) / n)), Vector3(4.05 + b.rng.randf_range(-0.06, 0.06), 0.07, l / n - b.rng.randf_range(0.008, 0.022)), 0.012, Color(0.95, 0.86, 0.76) * b.shade(0.2))
	for x: float in [-1.7, 0.0, 1.7]:
		b.box("beam", t * at(x, -0.20, 0), Vector3(0.24, 0.26, l + 0.8), 0.02, Color(0.6, 0.5, 0.42))
	var m := 9
	for s: float in [-1.0, 1.0]:
		var tops := []
		for i in m + 1:
			var z := -l / 2 + 0.15 + (l - 0.3) * i / m
			b.box("beam", t * at(s * 1.98, 0.42, z, b.rng.randf_range(-4, 4)), Vector3(0.14, 1.5, 0.14), 0.02, Color(0.72, 0.6, 0.5) * b.shade())
			b.lathe("iron", t * at(s * 1.98, 1.17, z), [[0.085, 0], [0.085, 0.03], [0.05, 0.05], [0.001, 0.06]], 8)
			tops.append(t * Vector3(s * 1.98, 1.06, z))
			b.tube("beam", [t * Vector3(s * 1.98, -0.3, z), t * Vector3(s * 0.4, -1.25, z)], 0.055, 0.055, 6, Color(0.55, 0.46, 0.4))
		for i in m:
			for y: float in [0.0, -0.42]:
				b.rope(tops[i] + Vector3(0, y, 0), tops[i + 1] + Vector3(0, y, 0), 0.09, 0.022, "rope", 9)
	b.rope(t * Vector3(-0.4, -1.25, -l / 2), t * Vector3(-0.4, -1.25, l / 2), 0.5, 0.07, "iron", 18)
	b.rope(t * Vector3(0.4, -1.25, -l / 2), t * Vector3(0.4, -1.25, l / 2), 0.5, 0.07, "iron", 18)

func bell() -> void:
	b.lathe("cap", at(0, 0, 0), [[3.62, -0.05], [3.62, 0.035], [3.58, 0.05], [3.40, 0.05], [3.36, 0.02]], 64, Color(0.9, 0.88, 0.85))
	for x: float in [-1.5, 1.5]:
		for z: float in [-1.5, 1.5]:
			b.box("cap", at(x, 0.16, z), Vector3(0.52, 0.34, 0.52), 0.04)
			b.box("beam", at(x, 1.75, z), Vector3(0.25, 2.9, 0.25), 0.03, Color(0.72, 0.58, 0.47) * b.shade())
			for k in 2:
				var d := Vector3(-signf(x), 0, 0) if k == 0 else Vector3(0, 0, -signf(z))
				var from := Vector3(x, 2.35, z)
				var to := Vector3(x, 3.1, z) + d * 0.75
				b.box("beam", Transform3D(Basis.looking_at((to - from).normalized(), Vector3(0.1, 1, 0.1)), (from + to) / 2), Vector3(0.12, 0.13, 1.08), 0.02, Color(0.72, 0.58, 0.47))
	for s: float in [-1.5, 1.5]:
		b.box("beam", at(s, 3.22, 0), Vector3(0.24, 0.26, 3.7), 0.03, Color(0.7, 0.57, 0.46))
		b.box("beam", at(0, 3.24, s), Vector3(3.7, 0.24, 0.24), 0.03, Color(0.7, 0.57, 0.46))
	b.box("beam", at(0, 3.42, 0), Vector3(3.5, 0.26, 0.3), 0.03, Color(0.66, 0.53, 0.43))
	for i in 4:                                          # a roof with four sides, in rows of real tiles
		var q := at(0, 3.36, 0, 90.0 * i)
		var e := 2.35
		var up := 1.75
		var rows := 8
		var first := -1
		var nn := (q.basis * Vector3(0, e, up)).normalized()
		for j in rows + 1:
			for x in 13:
				var k0 := float(j) / rows
				var px := lerpf(-1.0, 1.0, x / 12.0) * e * (1.0 - k0)
				var v := b.point("tiles", q * Vector3(px, up * k0 - 0.05 * sin(PI * k0) * (1.0 - absf(x / 6.0 - 1.0)) + b.rng.randf_range(-0.006, 0.006), e * (1.0 - k0)), nn, Vector2(px + 20.0, (1.0 - k0) * sqrt(e * e + up * up)) / Build.SIZE["tiles"], Color(0.95, 0.88, 0.84))
				first = v if first < 0 else first
		for j in rows:
			for x in 12:
				var v := first + j * 13 + x
				b.face("tiles", [v, v + 13, v + 1, v + 1, v + 13, v + 14])
		var down := Transform3D(Basis(Vector3.RIGHT, atan2(up, e)), Vector3(0, 0, e))
		for x in 25:
			b.half("clay", q * down * Transform3D(Basis(), Vector3(-e + 0.05 + x * (e * 2 - 0.1) / 24.0, -0.02, -0.18)), 0.088, 0.096, 0.27, 6, Color(0.95, 0.85, 0.8) * b.shade(0.16))
		b.box("beam", q * at(0, -0.10, e - 0.02), Vector3(e * 2, 0.13, 0.05), 0.01, Color(0.6, 0.5, 0.42))
		b.quad("beam", q * Vector3(-e, -0.13, e - 0.05), q * Vector3(e, -0.13, e - 0.05), q * Vector3(0, up - 0.13, 0), q * Vector3(0, up - 0.13, 0), Rect2(0, 0, 4, 2), Color(0.5, 0.4, 0.34), (q.basis * Vector3(0, e, up)).normalized())
		b.quad("beam", q * Vector3(e, -0.14, e - 0.05), q * Vector3(-e, -0.14, e - 0.05), q * Vector3(0, up - 0.14, 0), q * Vector3(0, up - 0.14, 0), Rect2(0, 0, 4, 2), Color(0.5, 0.4, 0.34), (q.basis * Vector3(0, -e, -up)).normalized())
		for j in 8:
			var k0 := j / 8.0
			b.half("clay", q * Transform3D(Basis.looking_at(Vector3(-e, up, -e).normalized(), Vector3.UP), Vector3(e * k0, up * (1.0 - k0) + 0.02, e * k0)), 0.12, 0.135, 0.52, 8, Color(0.9, 0.8, 0.74) * b.shade(0.14))
	b.lathe("brass", at(0, 5.05, 0), [[0.16, 0], [0.12, 0.1], [0.04, 0.16], [0.035, 0.4], [0.09, 0.47], [0.11, 0.56], [0.07, 0.65], [0.015, 0.72], [0.008, 1.05], [0.001, 1.06]], 16)
	b.lathe("brass", at(0, 2.34, 0), [[0.40, 0.03], [0.46, 0.0], [0.475, 0.03], [0.455, 0.08], [0.40, 0.17], [0.345, 0.30], [0.31, 0.45], [0.29, 0.58], [0.30, 0.60], [0.285, 0.63], [0.26, 0.71], [0.19, 0.79], [0.08, 0.83], [0.07, 0.95], [0.001, 0.97]], 36)
	b.lathe("brass", at(0, 2.34, 0), [[0.001, 0.72], [0.22, 0.66], [0.27, 0.45], [0.32, 0.25], [0.40, 0.03]], 30, Color(0.5, 0.45, 0.4))
	b.tube("iron", [Vector3(0, 3.0, 0), Vector3(0.02, 2.42, 0)], 0.018, 0.022, 6)
	b.lathe("iron", at(0.02, 2.30, 0), [[0.001, 0], [0.055, 0.03], [0.065, 0.08], [0.03, 0.15], [0.001, 0.16]], 12)
	b.rope(Vector3(0.02, 2.31, 0), Vector3(0.10, 1.15, 0.05), 0.0, 0.016, "rope", 5)
	b.lathe("rope", at(0.10, 1.05, 0.05), [[0.001, 0], [0.03, 0.02], [0.035, 0.08], [0.02, 0.13], [0.001, 0.15]], 8)

func stall(t: Transform3D, color: String, apples: Array) -> void:
	var w := 2.5
	var d := 1.15
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.box("beam", t * at(x * (w / 2 - 0.05), 1.15 + 0.14 * -z, z * (d / 2 - 0.05)), Vector3(0.09, 2.3 - 0.28 * z, 0.09), 0.014, Color(0.8, 0.68, 0.56) * b.shade())
	for i in 5:
		b.box("planks", t * Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0, 0.88 - 0.022 * (i - 2) , -d / 2 + d * (i + 0.5) / 5)), Vector3(w, 0.035, d / 5 - 0.012), 0.008, Color(0.95, 0.85, 0.74) * b.shade(0.14))
	for i in 4:
		b.box("planks", t * at(0, 0.24 + i * 0.17, d / 2 - 0.02), Vector3(w - 0.12, 0.15, 0.025), 0.008, Color(0.85, 0.74, 0.64) * b.shade(0.14))
	for i in 3:
		b.box("planks", t * at(0, 0.24 + i * 0.2, -d / 2 + 0.02), Vector3(w - 0.12, 0.13, 0.025), 0.008, Color(0.85, 0.74, 0.64) * b.shade(0.14))
	var n := 24                                        # the cloth roof hangs between the bars
	var k := 10
	var first := -1
	for j in k + 1:
		for i in n + 1:
			var x := lerpf(-w / 2 - 0.12, w / 2 + 0.12, float(i) / n)
			var z := lerpf(-d / 2 - 0.12, d / 2 + 0.42, minf(1.0, float(j) / (k - 1)))
			var y := lerpf(2.62, 2.20, float(j) / (k - 1)) - 0.07 * sin(PI * minf(1.0, float(j) / (k - 1))) * (0.6 + 0.4 * sin(PI * i / n))
			if j == k:
				y = 2.20 - 0.22 - 0.045 * absf(sin(PI * i / 2.0))
				z += 0.012 * sin(i * 1.4)
			var v := b.point("awning_" + color, t * Vector3(x, y, z), (t.basis * Vector3(0, 1.0 if j < k else 0.1, 0.28 if j < k else 1.0)).normalized(), Vector2(float(i) / n * 2.0, float(j) / k * 1.2), Color(1, 1, 1, sin(PI * float(j) / k)))
			first = v if first < 0 else first
	for j in k:
		for i in n:
			var q := first + j * (n + 1) + i
			b.face("awning_" + color, [q, q + 1, q + n + 1, q + 1, q + n + 2, q + n + 1])
	for i in 4:                                        # boxes with fruit
		var q := t * Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(-w / 2 + 0.36 + i * 0.595, 0.935, 0.05))
		var bw := 0.54
		var bd := 0.62
		for s: float in [-1.0, 1.0]:
			for h in 2:
				b.box("pine", q * at(0, 0.045 + h * 0.075, s * bd / 2), Vector3(bw, 0.066, 0.014), 0.003, b.shade(0.12))
				b.box("pine", q * at(s * bw / 2, 0.045 + h * 0.075, 0), Vector3(0.014, 0.066, bd), 0.003, b.shade(0.12))
			for z: float in [-1.0, 1.0]:
				b.box("pine", q * at(s * (bw / 2 - 0.015), 0.08, z * (bd / 2 - 0.015)), Vector3(0.03, 0.16, 0.03), 0.003)
		b.quad("dark", q * Vector3(-bw / 2, 0.05, bd / 2), q * Vector3(bw / 2, 0.05, bd / 2), q * Vector3(bw / 2, 0.05, -bd / 2), q * Vector3(-bw / 2, 0.05, -bd / 2), Rect2(0, 0, 1, 1))
		for a in 6:
			for c in 7:
				apples.append([i, q * Transform3D(Basis.from_euler(Vector3(b.rng.randf() * 0.7, b.rng.randf() * TAU, b.rng.randf() * 0.7)).scaled(Vector3.ONE * b.rng.randf_range(0.82, 0.98)), Vector3(-bw / 2 + 0.055 + a * 0.086 + b.rng.randf_range(-0.01, 0.01), 0.07 + b.rng.randf() * 0.045, -bd / 2 + 0.055 + c * 0.085 + b.rng.randf_range(-0.01, 0.01)))])

func fan(name: String, x: float, z: float, s: float) -> void:      # the engines that hold the town up
	var g := Node3D.new()
	g.name = "Engine"
	town.add_child(g, true)
	g.owner = town
	g.transform = at(x, -2.4, z, 45, s)
	b.lathe("metal", Transform3D(), [[1.72, -0.34], [1.78, -0.40], [1.92, -0.36], [2.0, -0.1], [1.98, 0.22], [1.86, 0.40], [1.76, 0.38], [1.70, 0.2], [1.69, -0.2], [1.72, -0.34]], 40, Color(0.9, 0.95, 1.0))
	for y: float in [-0.24, 0.24]:
		b.lathe("brass", at(0, y, 0), [[1.99, -0.03], [2.03, 0.0], [1.99, 0.03]], 40)
	for i in 4:
		b.box("iron", at(0, 0.28, 0, 45.0 * i), Vector3(3.6, 0.07, 0.10), 0.01)
	b.lathe("metal", Transform3D(), [[0.001, 0.62], [0.2, 0.60], [0.34, 0.5], [0.38, 0.3], [0.36, 0.15]], 20)
	for i in 24:
		b.lathe("iron", Transform3D(Basis(Vector3.UP, TAU * i / 24), Vector3.ZERO) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0.05, 1.985)), [[0.035, 0], [0.03, 0.02], [0.001, 0.03]], 6)
	flush("Ring", g)
	b.lathe("brass", Transform3D(), [[0.001, -0.42], [0.12, -0.38], [0.24, -0.2], [0.27, 0.1], [0.2, 0.16]], 18)
	for i in 5:
		var q := Transform3D(Basis(Vector3.UP, TAU * i / 5), Vector3.ZERO)
		var pts := []
		for k in 7:
			var u := k / 6.0
			var wd := 0.17 + 0.20 * sin(PI * minf(1.0, u * 0.8 + 0.15))
			var tw := lerpf(0.95, 0.32, u)
			pts.append([q * Vector3(cos(tw) * -wd, sin(tw) * -wd, 0.2 + u * 1.42), q * Vector3(cos(tw) * wd, sin(tw) * wd, 0.2 + u * 1.42)])
		for k in 6:
			for f in 2:
				var o := Vector3(0, 0.012 if f else -0.012, 0)
				var c := [pts[k][0] + o, pts[k][1] + o, pts[k + 1][1] + o, pts[k + 1][0] + o]
				if f == 1:
					c = [c[1], c[0], c[3], c[2]]
				b.quad("metal", c[0], c[1], c[2], c[3], Rect2(0, k * 0.24, 0.6, 0.24), Color(1.1, 0.9, 0.7))
	flush("Blades", g)

## The machine at every place where a job is done. It looks to the middle of its island.
func station(kind: String, t: Transform3D) -> void:
	var red := Color(1.5, 0.42, 0.34)
	var wheel := func(q: Transform3D, r: float, m: String, n := 5) -> void:
		var pts := []
		for i in 25:
			pts.append(q * Vector3(sin(TAU * i / 24) * r, cos(TAU * i / 24) * r, 0))
		b.tube(m, pts, r * 0.10, r * 0.10, 8, red if m == "metal" else Color.WHITE)
		for i in n:
			b.tube(m, [q * Vector3.ZERO, q * Vector3(sin(TAU * i / n) * r, cos(TAU * i / n) * r, 0)], r * 0.07, r * 0.06, 6, red if m == "metal" else Color.WHITE)
		b.lathe("brass", q * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -0.03)), [[r * 0.2, 0], [r * 0.2, 0.05], [r * 0.12, 0.08], [0.001, 0.09]], 12)
	var dial := func(q: Transform3D, r: float) -> void:
		b.lathe("brass", q * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), [[r * 1.12, 0], [r * 1.15, 0.03], [r, 0.045], [r * 0.96, 0.03]], 20)
		b.lathe("curtain", q * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), [[r, 0.028], [0.001, 0.029]], 20, Color(1.1, 1.1, 1.05, 0))
		b.box("iron", q * Transform3D(Basis(Vector3.BACK, 0.7), Vector3(r * 0.22, r * 0.2, 0.034)), Vector3(r * 0.9, r * 0.09, 0.004))
	match kind:
		"bridge":
			b.box("cap", t * at(0, 0.06, 0), Vector3(0.8, 0.14, 0.7), 0.03)
			b.box("metal", t * at(0, 0.38, 0), Vector3(0.34, 0.6, 0.30), 0.03, red)
			for x: float in [-0.20, 0.20]:
				wheel.call(t * Transform3D(Basis(Vector3.UP, PI / 2 * signf(x)), Vector3(x, 0.70, 0)), 0.22, "iron", 6)
			b.tube("iron", [t * Vector3(0, 0.62, 0), t * Vector3(0, 1.05, 0.12), t * Vector3(0, 1.42, 0.24)], 0.028, 0.022, 8)
			b.tube("metal", [t * Vector3(0, 1.36, 0.22), t * Vector3(0, 1.62, 0.305)], 0.036, 0.040, 10, red)
			b.lathe("brass", t * at(0, 1.62, 0.305), [[0.042, 0], [0.035, 0.03], [0.001, 0.04]], 10)
		"engine":
			b.box("metal", t * at(0, 0.62, 0), Vector3(1.0, 1.2, 0.7), 0.04, red)
			b.box("iron", t * at(0, 0.05, 0), Vector3(1.15, 0.12, 0.85), 0.02)
			for x: float in [-0.25, 0.25]:
				dial.call(t * at(x, 0.95, 0.35), 0.13)
			wheel.call(t * at(0, 0.48, 0.44), 0.21, "brass")
			b.tube("copper", [t * Vector3(0.35, 1.2, 0), t * Vector3(0.35, 1.7, 0), t * Vector3(0.35, 1.85, -0.2), t * Vector3(0.35, 1.85, -0.9)], 0.07, 0.07, 10)
		"valves":
			for i in 3:
				var x := -0.42 + 0.42 * i
				b.tube("copper", [t * Vector3(x, 0, 0), t * Vector3(x, 1.5 + 0.15 * i, 0), t * Vector3(x, 1.62 + 0.15 * i, -0.1), t * Vector3(x, 1.62 + 0.15 * i, -0.7)], 0.07, 0.07, 12)
				wheel.call(t * at(x, 0.95 + 0.14 * i, 0.13), 0.14, "metal", 4)
				b.lathe("brass", t * at(x, 0.5, 0), [[0.1, 0], [0.1, 0.07]], 12)
		"feed":
			b.lathe("iron", t, [[0.5, 0], [0.52, 0.1], [0.46, 0.2], [0.48, 0.9], [0.5, 0.98], [0.3, 1.12], [0.17, 1.2], [0.14, 2.4]], 24)
			b.box("iron", t * at(0, 0.55, 0.46), Vector3(0.44, 0.38, 0.07), 0.02)
			b.box("light", t * at(0, 0.55, 0.49), Vector3(0.26, 0.16, 0.05))
			for i in 9:
				b.box("bark", t * Transform3D(Basis.from_euler(Vector3(b.rng.randf(), b.rng.randf() * 3, b.rng.randf())), Vector3(0.75 + b.rng.randf_range(-0.14, 0.14), 0.09 + 0.05 * (i % 4), b.rng.randf_range(-0.25, 0.25))), Vector3(0.18, 0.15, 0.16), 0.03, Color(0.25, 0.24, 0.24))
		"sail":
			b.box("cap", t * at(0, 0.1, 0), Vector3(0.9, 0.22, 0.9), 0.04)
			b.tube("beam", [t * Vector3(0, 0, 0), t * Vector3(0, 6.4, 0)], 0.13, 0.07, 14, Color(0.85, 0.72, 0.6))
			b.tube("beam", [t * Vector3(-1.5, 4.6, 0.05), t * Vector3(1.5, 5.1, 0.05)], 0.05, 0.05, 8, Color(0.8, 0.68, 0.56))
			for i in 7:
				b.lathe("curtain", t * Transform3D(Basis(Vector3.BACK, -PI / 2 + 0.165), Vector3(-1.4 + i * 0.4, 4.50 + 0.066 * i, 0.10)), [[0.09, 0], [0.16, 0.12], [0.17, 0.25], [0.085, 0.4]], 10)
				b.lathe("beam", t * Transform3D(Basis(Vector3.BACK, -PI / 2 + 0.165), Vector3(-1.4 + i * 0.4, 4.50 + 0.066 * i, 0.10)), [[0.10, -0.03], [0.10, 0.03]], 10, Color(0.8, 0.7, 0.5))
			b.lathe("beam", t * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.24, 0.95, 0.22)), [[0.15, 0], [0.15, 0.04], [0.09, 0.05], [0.09, 0.43], [0.15, 0.44], [0.15, 0.48]], 16)
			b.tube("iron", [t * Vector3(0.24, 0.95, 0.22), t * Vector3(0.36, 0.95, 0.22), t * Vector3(0.36, 1.2, 0.22), t * Vector3(0.52, 1.2, 0.22)], 0.018, 0.018, 8)
			b.rope(t * Vector3(-1.45, 4.6, 0.05), t * Vector3(0, 0.98, 0.3), 0.05, 0.014, "rope")
			b.rope(t * Vector3(1.45, 5.1, 0.05), t * Vector3(0.1, 0.98, 0.3), 0.05, 0.014, "rope")
		"cable":
			for x: float in [-0.3, 0.3]:
				b.box("beam", t * Transform3D(Basis(Vector3.BACK, 0.12 * -signf(x)), Vector3(x, 1.0, 0)), Vector3(0.16, 2.1, 0.20), 0.025, Color(0.75, 0.62, 0.5))
			b.box("beam", t * at(0, 0.12, 0), Vector3(1.0, 0.2, 0.5), 0.03, Color(0.7, 0.58, 0.47))
			var q := t * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 1.45, 0))
			b.lathe("metal", q * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -0.06)), [[0.36, 0], [0.42, 0.0], [0.36, 0.04], [0.36, 0.08], [0.42, 0.12], [0.36, 0.12], [0.34, 0.06], [0.36, 0]], 28, red)
			wheel.call(q, 0.35, "iron", 6)
			b.tube("iron", [t * Vector3(-0.45, 1.45, 0), t * Vector3(0.45, 1.45, 0)], 0.04, 0.04, 10)
			b.tube("rope", [t * Vector3(0, 1.45, 0.40), t * Vector3(0.0, 0.5, 0.42), t * Vector3(0.05, 0.1, 0.6)], 0.022, 0.022, 7)
		"radio":
			for x: float in [-0.42, 0.42]:
				for z: float in [-0.2, 0.2]:
					b.box("beam", t * at(x, 0.36, z), Vector3(0.07, 0.72, 0.07), 0.012, Color(0.75, 0.6, 0.48))
			b.box("planks", t * at(0, 0.74, 0), Vector3(1.04, 0.05, 0.56), 0.012, Color(0.9, 0.75, 0.62))
			b.box("planks", t * at(0, 1.03, -0.08), Vector3(0.86, 0.54, 0.34), 0.02, Color(0.75, 0.52, 0.40))
			for x: float in [-0.25, 0.0, 0.25]:
				dial.call(t * at(x, 1.13, 0.09), 0.085)
				b.lathe("brass", t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.89, 0.09)), [[0.03, 0], [0.028, 0.04], [0.001, 0.045]], 12)
			b.lathe("brass", t * Transform3D(Basis(Vector3.RIGHT, 1.05), Vector3(0.22, 1.32, -0.1)), [[0.03, 0], [0.035, 0.12], [0.07, 0.25], [0.16, 0.36], [0.20, 0.39], [0.15, 0.35], [0.05, 0.2]], 20)
			b.tube("iron", [t * Vector3(-0.3, 1.3, -0.1), t * Vector3(-0.3, 3.3, -0.1)], 0.018, 0.008, 6)
			for i in 4:
				b.tube("iron", [t * Vector3(-0.62 + 0.06 * i, 2.2 + 0.3 * i, -0.1), t * Vector3(0.02 - 0.06 * i, 2.2 + 0.3 * i, -0.1)], 0.008, 0.008, 5)
		"lift":
			b.lathe("iron", t, [[0.3, 0], [0.3, 0.06], [0.12, 0.14], [0.10, 0.9], [0.22, 1.0], [0.22, 1.06], [0.001, 1.08]], 18)
			b.tube("metal", [t * Vector3(0, 1.05, 0), t * Vector3(0.1, 1.4, 0)], 0.02, 0.02, 8, red)
			dial.call(t * Transform3D(Basis(Vector3.RIGHT, -0.7), Vector3(0, 1.0, 0.16)), 0.1)
		"lamp":
			b.lathe("cap", t, [[0.42, 0], [0.42, 0.16], [0.30, 0.22], [0.26, 0.70], [0.36, 0.78], [0.36, 0.86], [0.001, 0.86]], 24)
			b.lathe("brass", t, [[0.24, 0.86], [0.26, 0.92], [0.10, 1.0], [0.08, 1.05], [0.24, 1.10], [0.25, 1.14]], 24)
			b.lathe("glass", t, [[0.23, 1.14], [0.30, 1.35], [0.23, 1.58]], 16)
			b.lathe("light", t, [[0.001, 1.18], [0.07, 1.22], [0.09, 1.34], [0.05, 1.46], [0.001, 1.52]], 12)
			b.lathe("brass", t, [[0.25, 1.56], [0.28, 1.60], [0.18, 1.70], [0.06, 1.78], [0.05, 1.84], [0.09, 1.88], [0.05, 1.93], [0.001, 1.94]], 24)
			for i in 4:
				var q := t * Transform3D(Basis(Vector3.UP, TAU * i / 4), Vector3.ZERO)
				b.tube("brass", [q * Vector3(0, 1.12, 0.25), q * Vector3(0, 1.35, 0.32), q * Vector3(0, 1.58, 0.25)], 0.012, 0.012, 6)
		_:
			b.box("beam", t * at(0, 0.82, 0), Vector3(1.1, 0.09, 0.6), 0.015, Color(0.8, 0.68, 0.56))
			for x: float in [-0.46, 0.46]:
				for z: float in [-0.22, 0.22]:
					b.box("beam", t * at(x, 0.4, z), Vector3(0.09, 0.8, 0.09), 0.015, Color(0.7, 0.58, 0.47))
			b.box("pine", t * at(-0.2, 1.0, 0), Vector3(0.36, 0.26, 0.36), 0.01)
			b.lathe("brass", t * at(0.28, 0.87, 0), [[0.09, 0], [0.09, 0.04], [0.05, 0.08], [0.07, 0.2], [0.07, 0.3], [0.03, 0.36], [0.001, 0.37]], 14)

## Where people step into the cable car or the wind lift.
func pad(t: Transform3D, wind: bool) -> void:
	b.lathe("cap", t, [[1.42, -0.05], [1.42, 0.05], [1.36, 0.07], [1.2, 0.07], [1.18, 0.05], [0.001, 0.05]], 40)
	if wind:
		for y: float in [0.09, 2.9]:
			b.lathe("brass", t, [[1.30, y - 0.04], [1.36, y], [1.30, y + 0.04], [1.24, y], [1.30, y - 0.04]], 40)
		for i in 3:
			b.tube("brass", [t * Transform3D(Basis(Vector3.UP, TAU * i / 3), Vector3.ZERO) * Vector3(0, 0, 1.3), t * Transform3D(Basis(Vector3.UP, TAU * i / 3), Vector3.ZERO) * Vector3(0, 2.9, 1.3)], 0.035, 0.035, 8)
	else:
		for x: float in [-1.25, 1.25]:
			b.box("beam", t * at(x, 1.9, -0.5), Vector3(0.2, 3.8, 0.2), 0.03, Color(0.72, 0.6, 0.5))
		b.box("beam", t * at(0, 3.75, -0.5), Vector3(3.0, 0.22, 0.24), 0.03, Color(0.7, 0.57, 0.46))
		b.lathe("iron", t * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.05, 3.62, -0.5)), [[0.001, 0], [0.28, 0], [0.22, 0.05], [0.28, 0.1], [0.001, 0.1]], 24)

func crate() -> void:                                     # the box that a ghost can push
	b.rng.seed = 4
	for ax in 3:
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var q := Transform3D(Basis.looking_at(-n, Vector3.UP if ax != 1 else Vector3.BACK), n * 0.43)
			for i in 5:
				b.box("pine", q * at(-0.352 + 0.176 * i, 0, 0), Vector3(0.170, 0.86, 0.022), 0.005, Color(0.80, 0.68, 0.56) * b.shade(0.15))
			for i in 4:
				var z := Transform3D(Basis(Vector3.BACK, PI / 2 * i), Vector3.ZERO)
				b.box("pine", q * z * at(0, 0.395, 0.02), Vector3(0.90, 0.11, 0.022), 0.006, Color(0.70, 0.58, 0.47) * b.shade(0.12))
				for x: float in [-0.39, 0.39]:
					b.lathe("iron", q * z * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.395, 0.03)), [[0.013, 0], [0.01, 0.004], [0.001, 0.005]], 7)
			if ax != 1:
				b.box("pine", q * Transform3D(Basis(Vector3.BACK, 0.785), Vector3(0, 0, 0.018)), Vector3(1.05, 0.11, 0.018), 0.006, Color(0.72, 0.6, 0.48))
	var keep := town
	town = Node3D.new()
	town.name = "Crate"
	flush("Box", town)
	var ps := PackedScene.new()
	ps.pack(town)
	ResourceSaver.save(ps, OUT + "crate.scn", ResourceSaver.FLAG_COMPRESS)
	town = keep

func _alone(name: String, make: Callable) -> void:          # a small scene of its own
	var keep := town
	town = Node3D.new()
	town.name = name.capitalize()
	make.call()
	var ps := PackedScene.new()
	ps.pack(town)
	ResourceSaver.save(ps, OUT + name + ".scn", ResourceSaver.FLAG_COMPRESS)
	town = keep

func _basket(high: float) -> void:                         # a round floor with a wooden rail
	b.lathe("metal", Transform3D(), [[0.001, -0.16], [0.7, -0.15], [1.05, -0.06], [1.10, 0.0], [1.05, 0.02]], 32, Color(0.85, 0.95, 1.0))
	for i in 9:
		var x := -0.92 + i * 0.23
		b.box("planks", at(x, 0.0, 0), Vector3(0.222, 0.04, 2.0 * sqrt(1.06 - x * x)), 0.006, Color(0.95, 0.84, 0.72) * b.shade(0.14))
	for y: float in [0.5, 1.0]:
		b.lathe("brass", Transform3D(), [[1.05, y - 0.03], [1.08, y], [1.05, y + 0.03], [1.02, y], [1.05, y - 0.03]], 36)
	for i in 20:
		var a := TAU * i / 20
		b.box("boards", Transform3D(Basis(Vector3.UP, a), Vector3.ZERO) * at(0, 0.24, 1.06), Vector3(0.325, 0.46, 0.03), 0.008, Color(0.95, 0.42, 0.32) * b.shade(0.1))
	for i in 4:
		var q := Transform3D(Basis(Vector3.UP, TAU * i / 4 + PI / 4), Vector3.ZERO)
		b.tube("brass", [q * Vector3(0, 0, 1.05), q * Vector3(0, high, 1.05)], 0.028, 0.028, 8)

func cabin() -> void:                                      # hangs from the cable between the two islands
	b.rng.seed = 8
	_basket(2.35)
	b.lathe("copper", Transform3D(), [[1.10, 2.28], [1.24, 2.30], [1.22, 2.36], [0.85, 2.56], [0.40, 2.70], [0.10, 2.76], [0.09, 2.86], [0.001, 2.88]], 32)
	b.lathe("copper", Transform3D(), [[0.001, 2.62], [0.5, 2.55], [1.10, 2.28]], 32, Color(0.6, 0.6, 0.6))
	b.tube("iron", [Vector3(0, 2.8, 0), Vector3(0.12, 3.1, 0), Vector3(0.12, 3.45, 0), Vector3(0, 3.62, 0)], 0.045, 0.04, 8)
	for z: float in [-0.2, 0.2]:
		b.lathe("iron", Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0.05, 3.70, z)), [[0.001, 0], [0.13, 0], [0.10, 0.05], [0.13, 0.1], [0.001, 0.1]], 18)
	b.box("iron", at(0.09, 3.66, 0), Vector3(0.03, 0.12, 0.56), 0.01)
	b.lathe("iron", at(0, 2.18, 0), [[0.012, 0], [0.012, 0.4]], 6)
	b.lathe("light", at(0, 2.04, 0), [[0.001, 0], [0.06, 0.03], [0.08, 0.09], [0.04, 0.15], [0.001, 0.16]], 10)
	flush("Body", town)

func lift() -> void:                                       # flies on the wind with a big propeller under the floor
	b.rng.seed = 9
	_basket(1.5)
	b.lathe("brass", Transform3D(), [[1.05, 1.47], [1.08, 1.5], [1.05, 1.53], [1.02, 1.5], [1.05, 1.47]], 36)
	b.lathe("metal", Transform3D(), [[1.32, -0.62], [1.38, -0.66], [1.46, -0.55], [1.46, -0.30], [1.40, -0.22], [1.33, -0.26], [1.32, -0.62]], 40, Color(0.9, 0.95, 1.0))
	for i in 4:
		var q := Transform3D(Basis(Vector3.UP, TAU * i / 4), Vector3.ZERO)
		b.tube("iron", [q * Vector3(0, -0.06, 0.95), q * Vector3(0, -0.3, 1.36)], 0.04, 0.04, 8)
		b.lathe("light", q * at(0, 1.515, 1.05), [[0.001, 0], [0.05, 0.02], [0.065, 0.07], [0.03, 0.12], [0.001, 0.13]], 10)
	b.lathe("iron", Transform3D(), [[0.10, -0.5], [0.12, -0.14]], 14)
	flush("Body", town)
	blade(at(0, -0.46, 0), 4, 1.28, "planks", Color(0.95, 0.75, 0.55))
	flush("Blades", town)

## A round tower of white stone with red bands, a balcony and the big lamp.
func lighthouse(c: Vector2, h: House) -> void:
	var t := at(c.x, 0, c.y)
	b.box("stone_wall", t * at(0, 0.45, 0), Vector3(4.9, 1.1, 4.9), 0.04)
	b.box("cap", t * at(0, 1.04, 0), Vector3(5.0, 0.14, 5.0), 0.04)
	var y := 1.0
	var r := 2.25
	for i in 6:
		var y1 := y + 1.9
		var r1 := r - 0.13
		b.lathe("plaster", t, [[r, y], [r1, y1]], 40, Color(1.10, 1.08, 1.02) if i % 2 == 0 else Color(0.80, 0.17, 0.12))
		y = y1
		r = r1
	b.lathe("cap", t, [[r, y - 0.35], [r + 0.15, y - 0.25], [r + 0.75, y], [r + 0.78, y + 0.12], [0.001, y + 0.12]], 40)
	for i in 20:
		var q := t * Transform3D(Basis(Vector3.UP, TAU * i / 20), Vector3.ZERO)
		b.tube("iron", [q * Vector3(0, y + 0.1, r + 0.68), q * Vector3(0, y + 1.1, r + 0.68)], 0.018, 0.018, 5)
	for k: float in [0.45, 0.8, 1.1]:
		b.lathe("iron", t, [[r + 0.66, y + k - 0.02], [r + 0.70, y + k], [r + 0.66, y + k + 0.02], [r + 0.64, y + k], [r + 0.66, y + k - 0.02]], 40)
	b.lathe("stone_wall", t, [[1.05, y], [1.05, y + 0.55]], 24)
	b.lathe("glass", t, [[1.0, y + 0.55], [1.0, y + 2.0]], 10)
	b.lathe("light", t, [[0.001, y + 0.7], [0.30, y + 0.85], [0.38, y + 1.25], [0.30, y + 1.65], [0.001, y + 1.8]], 18)
	for i in 10:
		var q := t * Transform3D(Basis(Vector3.UP, TAU * i / 10), Vector3.ZERO)
		b.tube("iron", [q * Vector3(0, y + 0.5, 1.0), q * Vector3(0, y + 2.05, 1.0)], 0.028, 0.028, 6)
	b.lathe("copper", t, [[1.22, y + 1.96], [1.25, y + 2.02], [1.05, y + 2.3], [0.62, y + 2.68], [0.16, y + 2.9], [0.12, y + 3.1], [0.19, y + 3.2], [0.12, y + 3.32], [0.02, y + 3.4], [0.012, y + 4.2], [0.001, y + 4.2]], 28)
	for a: Array in [[0.4, 3.6], [2.6, 5.6], [4.6, 7.6], [0.9, 9.4]]:
		var rr: float = 2.25 - 0.13 * (a[1] - 1.0) / 1.9
		var q := t * Transform3D(Basis(Vector3.UP, a[0]), Vector3.ZERO) * at(0, a[1], rr + 0.10)
		b.quad("dark", q * Vector3(-0.28, -0.45, -0.07), q * Vector3(0.28, -0.45, -0.07), q * Vector3(0.28, 0.45, -0.07), q * Vector3(-0.28, 0.45, -0.07), Rect2(0, 0, 1, 1))
		h.window(q * at(0, 0, 0.09), 0.56, 0.9, Color(0.3, 0.4, 0.45), false, false)
		b.box("cap", q * at(0, 0.54, 0.02), Vector3(0.86, 0.18, 0.3), 0.03)
	var d := t * Transform3D(Basis(Vector3.UP, PI / 2 - 0.35), Vector3.ZERO) * at(0, 1.1, 2.32)
	h.door(d, 0.95, 1.9, Color(0.20, 0.36, 0.42))
	for i in 5:
		b.box("cap", t * Transform3D(Basis(Vector3.UP, PI / 2), Vector3.ZERO) * at(0.6, 0.9 - 0.2 * i, 2.42 + 0.02 * i), Vector3(1.5 + 0.1 * i, 0.22, 0.2 + 0.06 * i), 0.02, b.shade())

func boat(t: Transform3D) -> void:
	for side in 2:
		var first := -1
		for j in 15:
			var k := j / 14.0 * 2.0 - 1.0
			var w := 0.68 * sqrt(maxf(0.0, 1.0 - pow(absf(k), 2.6))) - 0.03 * side
			var keel := 0.05 + 0.42 * pow(absf(k), 3.0) + 0.03 * side
			var top := 0.62 + 0.24 * k * k
			for i in 13:
				var a := PI * i / 12.0
				var p := Vector3(-cos(a) * maxf(w, 0.01), top - (top - keel) * pow(sin(a), 0.7), k * 1.75)
				var n := Vector3(-cos(a), -sin(a) * 0.8, 0).normalized() * (1.0 if side == 0 else -1.0)
				var v := b.point("planks", t * p, t.basis * n, Vector2(k * 1.75, i * 0.13) / 2.2, Color(1.1, 1.5, 1.7) if side == 0 else Color(1.5, 1.25, 1.0))
				first = v if first < 0 else first
		for j in 14:
			for i in 12:
				var v := first + j * 13 + i
				for tri: Array in [[v, v + 13, v + 1], [v + 1, v + 13, v + 14]]:
					b._way("planks", tri)
	for z: float in [-0.7, 0.15, 0.95]:
		b.box("planks", t * at(0, 0.48, z), Vector3(1.12, 0.04, 0.26), 0.01, Color(0.9, 0.78, 0.66))
	for z: float in [-0.9, 0.9]:
		b.box("beam", t * at(0, 0.0, z), Vector3(1.5, 0.14, 0.12), 0.02, Color(0.7, 0.6, 0.5))
		for x: float in [-0.55, 0.55]:
			b.box("beam", t * Transform3D(Basis(Vector3.BACK, -x * 0.6), Vector3(x, 0.16, z)), Vector3(0.1, 0.36, 0.1), 0.015, Color(0.7, 0.6, 0.5))
	b.tube("beam", [t * Vector3(0.25, 0.55, -1.5), t * Vector3(0.32, 0.72, 1.7)], 0.022, 0.022, 7, Color(1.1, 0.95, 0.8))

func gear(t: Transform3D, r: float, wide: float, m: String, col := Color.WHITE) -> void:      # a tooth wheel, its axle is z
	var q := t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -wide / 2))
	b.lathe(m, q, [[r * 0.80, 0], [r * 0.93, 0], [r * 0.93, wide], [r * 0.80, wide], [r * 0.80, 0]], 36, col)
	b.lathe(m, q, [[r * 0.10, -0.02], [r * 0.22, -0.02], [r * 0.22, wide + 0.02], [r * 0.10, wide + 0.02]], 18, col)
	var n := int(r * 26.0)
	for i in n:
		b.box(m, t * Transform3D(Basis(Vector3.BACK, TAU * i / n), Vector3.ZERO) * at(0, r * 0.96, 0), Vector3(r * TAU / n * 0.5, r * 0.12, wide), 0.006, col)
	for i in 6:
		b.box(m, t * Transform3D(Basis(Vector3.BACK, TAU * i / 6), Vector3.ZERO) * at(0, r * 0.52, 0), Vector3(r * 0.11, r * 0.64, wide * 0.6), 0.008, col)

func blade(t: Transform3D, n: int, r: float, m: String, col: Color) -> void:                 # a propeller, its axle is y
	b.lathe("brass", t, [[0.001, -0.16], [0.13, -0.13], [0.17, 0.0], [0.13, 0.15], [0.001, 0.24]], 20)
	for i in n:
		var q := t * Transform3D(Basis(Vector3.UP, TAU * i / n), Vector3.ZERO)
		var p := []
		for k in 9:
			var u := k / 8.0
			var wd := r * (0.05 + 0.10 * sin(PI * minf(1.0, u * 0.85 + 0.1)))
			var tw := lerpf(0.8, 0.25, u)
			p.append([q * Vector3(cos(tw) * -wd, sin(tw) * -wd, 0.1 + u * (r - 0.1)), q * Vector3(cos(tw) * wd, sin(tw) * wd, 0.1 + u * (r - 0.1))])
		for k in 8:
			for f in 2:
				var o := t.basis.y * (0.018 if f else -0.018)
				var c := [p[k][0] + o, p[k][1] + o, p[k + 1][1] + o, p[k + 1][0] + o]
				if f == 1:
					c = [c[1], c[0], c[3], c[2]]
				b.quad(m, c[0], c[1], c[2], c[3], Rect2(0, k * r / 8, r * 0.25, r / 8), col if k < 7 else Color(1.2, 0.85, 0.3))

func garland(a: Vector3, c: Vector3, sag: float) -> void:
	b.rope(a, c, sag, 0.012, "iron", 16)
	var n := int(a.distance_to(c) / 0.7)
	for i in range(1, n):
		var k := float(i) / n
		var p := a.lerp(c, k) - Vector3(0, sag * 4.0 * k * (1.0 - k), 0)
		b.lathe("iron", at(p.x, p.y - 0.07, p.z), [[0.022, 0], [0.022, 0.07]], 6)
		b.lathe("light", at(p.x, p.y - 0.17, p.z), [[0.001, 0], [0.035, 0.015], [0.048, 0.05], [0.03, 0.09], [0.018, 0.10]], 8)

func post(x: float, z: float, h: float) -> void:
	b.box("beam", at(x, h / 2 - 0.1, z), Vector3(0.15, h, 0.15), 0.02, Color(0.75, 0.62, 0.5))
	b.lathe("brass", at(x, h - 0.1, z), [[0.05, 0], [0.09, 0.07], [0.05, 0.14], [0.001, 0.16]], 12)

func sack(x: float, z: float, s: float) -> void:
	b.lathe("jute", at(x, 0.0, z, b.rng.randf() * 360, s), [[0.001, 0.0], [0.24, 0.0], [0.30, 0.10], [0.31, 0.28], [0.25, 0.45], [0.10, 0.55], [0.07, 0.58], [0.13, 0.66], [0.001, 0.62]], 14, Color(0.75, 0.62, 0.45) * b.shade())

func planks_pile(t: Transform3D) -> void:
	for j in 5:
		for i in 5 - j / 2:
			b.box("pine", t * at(-0.40 + i * 0.2 + 0.05 * (j % 2), 0.12 + j * 0.075, b.rng.randf_range(-0.12, 0.12)), Vector3(0.18, 0.06, 2.7), 0.006, Color(0.95, 0.85, 0.72) * b.shade(0.16))
	for z: float in [-0.9, 0.9]:
		b.box("beam", t * at(0, 0.04, z), Vector3(1.0, 0.09, 0.1), 0.01)

## The other islands: each one shows what people do there.
func others(name: String, parent: Node3D) -> void:
	var trees := []
	var apples := []
	match name:
		"Lighthouse":
			trees = [[-53.0, 9.0, 5.2, 31], [-35.0, -9.0, 5.8, 32]]
			boat(at(-51.6, 0.08, 6.9, 12))
			model("wine_barrel_01", at(-44.4, 0, -8.6, 30), parent)
			model("wine_barrel_01", at(-45.2, 0, -9.1, 80), parent)
			model("painted_wooden_bench", at(-41.0, 0, -8.9, 0, 1.15), parent)
			model("wooden_bucket_01", at(-49.6, 0, 5.4, 10), parent)
			for i in 14:                       # a coil of rope
				b.lathe("rope", at(-50.0, 0.05 + 0.028 * i, 3.0), [[0.24, -0.02], [0.28, 0.0], [0.24, 0.02], [0.20, 0.0], [0.24, -0.02]], 20, b.shade())
			for p: Vector2 in [Vector2(-36.6, -3.2), Vector2(-46.2, 1.6)]:
				lantern(at(p.x, 0, p.y))
		"Engine House":
			trees = [[35.0, -10.0, 5.6, 41]]
			b.lathe("brick", at(50.0, 0, -5.2), [[1.05, 5.0], [0.98, 7.5], [0.86, 12.4], [1.02, 12.5], [1.04, 12.9], [0.90, 13.0], [0.90, 13.3], [0.62, 13.3], [0.60, 12.0]], 32, Color(0.95, 0.9, 0.86))
			for y: float in [7.4, 9.4, 11.2]:
				b.lathe("iron", at(50.0, y, -5.2), [[0.99 - (y - 7.4) * 0.024, 0], [1.02 - (y - 7.4) * 0.024, 0.02], [1.02 - (y - 7.4) * 0.024, 0.12], [0.98 - (y - 7.4) * 0.024, 0.14]], 32)
			var bo := at(54.2, 1.25, -1.4) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)      # the boiler
			b.lathe("metal", bo, [[0.001, -2.25], [0.45, -2.2], [0.80, -2.0], [0.88, -1.8], [0.88, 1.8], [0.80, 2.0], [0.45, 2.2], [0.001, 2.25]], 32, Color(0.75, 0.85, 0.9))
			for y: float in [-1.7, -0.6, 0.6, 1.7]:
				b.lathe("brass", bo * at(0, y, 0), [[0.88, -0.05], [0.91, -0.04], [0.91, 0.04], [0.88, 0.05]], 32)
			for z: float in [-2.6, -0.2]:
				b.box("cap", at(54.2, 0.25, z), Vector3(1.5, 0.7, 0.4), 0.03)
			b.tube("copper", [Vector3(54.2, 2.0, -2.4), Vector3(54.2, 2.75, -2.4), Vector3(54.0, 3.0, -2.6), Vector3(51.6, 3.0, -4.0)], 0.11, 0.11, 12)
			b.tube("copper", [Vector3(54.2, 2.0, -0.4), Vector3(54.2, 3.3, -0.4), Vector3(54.0, 3.55, -0.7), Vector3(51.6, 3.55, -3.0)], 0.08, 0.08, 12)
			for i in 90:                       # coal
				var a := b.rng.randf() * TAU
				var d := sqrt(b.rng.randf()) * 0.95
				b.box("bark", Transform3D(Basis.from_euler(Vector3(b.rng.randf() * 3, b.rng.randf() * 3, b.rng.randf() * 3)), Vector3(52.6 + cos(a) * d, 0.05 + (0.95 - d) * 0.75 * b.rng.randf_range(0.8, 1.0), 5.4 + sin(a) * d)), Vector3(0.2, 0.17, 0.19) * b.rng.randf_range(0.7, 1.3), 0.03, Color(0.20, 0.20, 0.21) * b.shade(0.3))
			gear(at(45.6, 0.80, -1.62) * Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3.ZERO), 0.80, 0.09, "metal", Color(1.1, 0.75, 0.5))
			gear(at(46.9, 0.50, -1.68) * Transform3D(Basis(Vector3.RIGHT, -0.14), Vector3.ZERO), 0.50, 0.08, "brass")
			model("wine_barrel_01", at(41.0, 0, -10.0, 0), parent)
			model("wine_barrel_01", at(41.9, 0, -10.1, 50), parent)
			model("wooden_crate_02", at(40.0, 0.02, 10.1, 0), parent)
			for p: Vector2 in [Vector2(36.6, -3.4), Vector2(43.0, 5.6)]:
				lantern(at(p.x, 0, p.y))
		"Market":
			trees = [[-9.0, -33.0, 5.4, 51], [-9.0, -51.0, 5.8, 52]]
			stall(at(-4.5, 0, -40.6, 0), "green", apples)
			stall(at(5.2, 0, -38.6, 0), "red", apples)
			stall(at(8.9, 0, -44.5, -90), "yellow", apples)
			stall(at(-9.0, 0, -46.8, 90), "blue", apples)
			for p: Array in [[-6.4, -40.4, 1.0], [-6.5, -39.8, 0.85], [7.1, -38.5, 1.0], [-2.4, -49.6, 1.1], [-2.9, -50.1, 0.9]]:
				sack(p[0], p[1], p[2])
			for p: Vector2 in [Vector2(-3.4, -36.0), Vector2(3.4, -35.8), Vector2(-9.4, -42.6), Vector2(9.4, -41.4)]:
				post(p.x, p.y, 3.6)
			garland(Vector3(-3.4, 3.5, -36.0), Vector3(3.4, 3.5, -35.8), 0.18)
			garland(Vector3(-3.4, 3.5, -36.0), Vector3(-4.5, 4.6, -42.9), 0.25)
			garland(Vector3(3.4, 3.5, -35.8), Vector3(5.0, 4.5, -40.9), 0.2)
			garland(Vector3(-2.1, 4.6, -44.6), Vector3(3.1, 4.6, -44.6), 0.22)
			garland(Vector3(-9.4, 3.5, -42.6), Vector3(-7.0, 4.6, -43.4), 0.1)
			garland(Vector3(9.4, 3.5, -41.4), Vector3(7.0, 4.6, -42.4), 0.1)
			model("wine_barrel_01", at(0.4, 0, -51.0, 0), parent)
			model("wooden_crate_01", at(-1.1, 0.02, -50.9, 12), parent)
			model("potted_plant_02", at(2.5, 0.10, -41.5, 60, 0.85), parent)
			lantern(at(9.2, 0, -33.2))
		"Workshop":
			trees = [[-10.0, 53.0, 5.4, 61], [10.0, 53.0, 5.0, 62]]
			blade(at(-4.0, 1.02, 42.6, 90), 2, 1.7, "planks", Color(0.95, 0.72, 0.5))
			for x: float in [-5.0, -3.0]:       # it lies on two wooden stands
				b.box("beam", at(x, 0.80, 42.6), Vector3(0.14, 0.13, 1.0), 0.02, Color(0.8, 0.68, 0.56))
				for z: float in [-0.35, 0.35]:
					for l: float in [-1.0, 1.0]:
						b.box("beam", at(x, 0.40, 42.6 + z) * Transform3D(Basis(Vector3.BACK, 0.28 * l), Vector3(-0.12 * l, 0, 0)), Vector3(0.08, 0.84, 0.08), 0.012, Color(0.75, 0.63, 0.52))
			planks_pile(at(-10.1, 0, 43.0))
			b.box("planks", at(2.3, 0.86, 46.0), Vector3(2.2, 0.08, 0.78), 0.015, Color(0.95, 0.82, 0.68))      # the work table
			for x: float in [1.35, 3.25]:
				for z: float in [45.7, 46.3]:
					b.box("beam", at(x, 0.42, z), Vector3(0.11, 0.84, 0.11), 0.015, Color(0.75, 0.62, 0.5))
			gear(at(1.8, 0.93, 46.0) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), 0.22, 0.05, "brass")
			gear(at(2.25, 0.93, 45.85) * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), 0.13, 0.05, "iron")
			b.box("iron", at(2.75, 0.95, 46.05, 25), Vector3(0.16, 0.08, 0.08), 0.01)
			b.tube("beam", [at(2.75, 0.95, 46.05, 25) * Vector3(0, 0, 0), at(2.75, 0.95, 46.05, 25) * Vector3(0, -0.02, 0.36)], 0.018, 0.022, 7)
			gear(at(8.35, 0.95, 42.4, 90) * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3.ZERO), 0.95, 0.10, "metal", Color(1.0, 0.8, 0.6))
			model("wooden_ladder", at(-0.75, 1.1, 47.0, 90), parent)
			model("wine_barrel_01", at(-9.7, 0, 47.0, 0), parent)
			model("wooden_crate_02", at(-9.9, 0.02, 48.6, 90), parent)
			model("wooden_bucket_01", at(3.7, 0, 46.9, 0), parent)
			for p: Vector2 in [Vector2(3.0, 37.4), Vector2(1.4, 51.6)]:
				lantern(at(p.x, 0, p.y))
	flush("Things", parent)
	fruit(apples, parent)
	for p: Array in trees:
		tree(at(p[0], 0.05, p[1]), p[2], p[3])
		for i in 2:
			model("fern_02", at(p[0] + b.rng.randf_range(-0.7, 0.7), 0.02, p[1] + b.rng.randf_range(-0.7, 0.7), b.rng.randf() * 360, b.rng.randf_range(0.5, 0.8)), parent, "fern_02_" + "abc"[i])
	flush("Trees", parent)

func fruit(apples: Array, parent: Node3D) -> void:
	if apples.is_empty():
		return
	var list := []
	var cols := []
	for a: Array in apples:
		var v := b.rng.randf_range(0.85, 1.1)
		list.append(a[1])
		cols.append([Color(1.0, 0.85, 0.8), Color(0.75, 1.15, 0.35), Color(1.25, 0.85, 0.30), Color(0.95, 0.5, 0.45)][int(a[0])] * v)
	var ap: Node = load("res://assets/models/food_apple_01/food_apple_01.gltf").instantiate()
	var am: MeshInstance3D = ap.find_children("*", "MeshInstance3D")[0]
	var mat: StandardMaterial3D = am.mesh.surface_get_material(0).duplicate()
	mat.vertex_color_use_as_albedo = true
	many("Apples", am.mesh, mat, list, cols, parent, false, 26.0)
	ap.free()

func props(name: String, parent: Node3D) -> void:
	if name != "Town Square":
		others(name, parent)
		return
	var apples := []
	stall(at(-4.9, 0, 5.55, 90), "red", apples)
	stall(at(6.5, 0, -3.9, 0), "blue", apples)
	flush("Stalls", parent)
	fruit(apples, parent)
	model("wine_barrel_01", at(-4.45, 0, -6.6, 20), parent)
	model("wine_barrel_01", at(-4.5, 0, -7.45, 130), parent)
	model("wine_barrel_01", at(12.35, 0, -10.2, 70), parent)
	model("wine_barrel_01", at(-5.45, 0, 10.4, 200), parent)
	model("wooden_bucket_01", at(-4.0, 0, -6.05, 40), parent)
	model("painted_wooden_bench", at(-8.0, 0, -5.55, 0, 1.15), parent)
	model("painted_wooden_bench", at(6.55, 0, 8.9, -90, 1.15), parent)
	model("wooden_crate_02", at(9.9, 0.02, -5.45, 90), parent)
	model("wooden_crate_01", at(9.8, 0.46, -5.5, 5), parent)
	model("potted_plant_02", at(-5.5, 0.10, -5.6, 0, 0.95), parent)
	model("potted_plant_02", at(6.6, 0.10, 6.3, 120, 0.9), parent)
	model("potted_plant_02", at(6.0, 0.10, -5.55, 200, 0.85), parent)
	model("wooden_ladder", at(-11.35, 1.1, -8.4, 90), parent)
	for p: Array in [[-13.0, -13.0, 5.6, 11], [13.0, -13.0, 6.4, 5], [-13.0, 13.0, 6.0, 8], [13.0, 13.1, 5.4, 21]]:
		tree(at(p[0], 0.05, p[1]), p[2], p[3])
		for i in 3:
			model("fern_02", at(p[0] + b.rng.randf_range(-0.7, 0.7), 0.02, p[1] + b.rng.randf_range(-0.7, 0.7), b.rng.randf() * 360, b.rng.randf_range(0.5, 0.8)), parent, "fern_02_" + "abc"[i])
	flush("Trees", parent)
	b.rng.seed = 99
	for i in 26:                                       # rocks that look out of the edge
		var a := TAU * i / 26 + b.rng.randf_range(-0.1, 0.1)
		var e := _edge(Harbor.ISLANDS[name], a)
		if absf(cos(a) * e) < 3.0 or absf(sin(a) * e) < 3.0:
			continue
		model("rock_moss_set_01", at(cos(a) * (e - 0.45), -0.12, sin(a) * (e - 0.45), b.rng.randf() * 360, b.rng.randf_range(0.28, 0.55)), parent, "rock_moss_set_01_rock0%d" % (1 + i % 6))

func _init() -> void:
	_n1.frequency = 0.02
	_n1.fractal_octaves = 4
	DirAccess.make_dir_recursive_absolute(OUT)
	if not ResourceLoader.exists(OUT + "noise.png") or OS.get_cmdline_user_args().has("--noise"):
		var f := FastNoiseLite.new()
		f.frequency = 0.012
		f.fractal_octaves = 5
		var im := f.get_seamless_image(512, 512, false, false, 0.2, true)
		im.convert(Image.FORMAT_L8)
		im.save_png(OUT + "noise.png")
		var puff := PackedByteArray()                 # round heaps on heaps, like the tops of clouds
		puff.resize(512 * 512)
		var lay := []
		for i in 4:
			var c := FastNoiseLite.new()
			c.noise_type = FastNoiseLite.TYPE_CELLULAR
			c.seed = 20 + i
			c.frequency = 0.010 * pow(2.1, i)
			c.fractal_type = FastNoiseLite.FRACTAL_NONE
			c.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
			c.cellular_jitter = 0.95
			lay.append(c.get_seamless_image(512, 512, false, false, 0.15, true))
		for y in 512:
			for x in 512:
				var h := 0.0
				for i in 4:
					var d: float = lay[i].get_pixel(x, y).r
					h += (1.0 - d * d) * [0.52, 0.27, 0.14, 0.07][i]
				puff[y * 512 + x] = int(clampf(h, 0.0, 1.0) * 255.0)
		Image.create_from_data(512, 512, false, Image.FORMAT_L8, puff).save_png(OUT + "puffs.png")
		print("noise made; run --import and bake again")
		quit()
		return
	town.name = "Town"
	_materials()
	var t0 := Time.get_ticks_msec()
	crate()
	_alone("cabin", cabin)
	_alone("lift", lift)
	var lamps := []
	var plants := []
	var styles := [[0, 4, Vector2(0.3, 1)], [2, 1, Vector2(-1, 0.2)], [1, 3, Vector2(0.2, -1)], [3, 5, Vector2(-1, 0.1)], [2, 5, Vector2(0.2, 1)], [1, 2, Vector2(-0.2, 1)], [0, 2, Vector2(0.2, 1)], [2, 3, Vector2(-0.1, 1)], [0, 0, Vector2(0.1, -1)], [3, 1, Vector2(-1, 0)]]
	for name: String in Harbor.ISLANDS:
		var r: Rect2 = Harbor.ISLANDS[name]
		var g := Node3D.new()
		g.name = name.replace(" ", "")
		town.add_child(g)
		g.owner = town
		b.rng.seed = name.hash()
		island(name, r, 17.0 if name == "Town Square" else 13.0)
		flush("Ground", g)
		for i in Harbor.BLOCKS.size():
			if r.encloses(Harbor.BLOCKS[i]):
				var h := House.new(b)
				if name == "Lighthouse":
					lighthouse(Harbor.BLOCKS[i].get_center(), h)
					lamps.append_array(h.lamps)
					continue
				h.make(Harbor.BLOCKS[i], [5.4, 5.2, 5.5, 5.1][i % 4], styles[i][0], styles[i][1], styles[i][2])
				lamps.append_array(h.lamps)
				plants.append_array(h.plants)
		flush("Houses", g)
		b.rng.seed = 5
		var c := r.get_center()
		var x0 := r.position.x - 0.30
		var x1 := r.end.x + 0.30
		var z0 := r.position.y - 0.30
		var z1 := r.end.y + 0.30
		var gap := {"n": false, "s": false, "w": false, "e": false}
		for q: Rect2 in Harbor.BRIDGES:
			if r.intersects(q):
				var d := q.get_center() - c
				gap["e" if d.x > 5 else "w" if d.x < -5 else "s" if d.y > 5 else "n"] = true
		for side: String in gap:
			var hz := side in ["n", "s"]
			var fixed: float = {"n": z0, "s": z1, "w": x0, "e": x1}[side]
			var lo := x0 if hz else z0
			var hi := x1 if hz else z1
			var parts: Array = [[lo, -2.45], [2.45, hi]] if gap[side] else [[lo, hi]]
			for p: Array in parts:
				low_wall(Vector2(p[0], fixed) if hz else Vector2(fixed, p[0]), Vector2(p[1], fixed) if hz else Vector2(fixed, p[1]))
			if gap[side]:
				for s: float in [-2.45, 2.45]:
					pillar(s if hz else fixed, fixed if hz else s)
		for s: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
			pillar(s.x, s.y)
		flush("Walls", g)
		if name == "Town Square":
			bell()
			flush("Bell", g)
			for p: Vector2 in [Vector2(-4.2, -4.4), Vector2(4.1, 4.3), Vector2(5.7, 11.9), Vector2(4.4, -9.4)]:
				lantern(at(p.x, 0, p.y))
			flush("Lamps", g)
		b.rng.seed = 77
		for s: Array in Harbor.STATIONS:
			if s[1] == name:
				var d: Vector2 = c - s[2]
				if s[0] == "bridge":                       # the levers look to the way over the bridge
					d = Vector2(0, -signf(s[2].y - c.y)) if absf(s[2].x - c.x) > absf(s[2].y - c.y) else Vector2(-signf(s[2].x - c.x), 0)
				station(s[0], at(s[2].x, 0, s[2].y, rad_to_deg(atan2(d.x, d.y))))
		for ride: Array in Harbor.RIDES:
			for i in [1, 2]:
				if r.has_point(ride[i]):
					var d: Vector2 = ride[3 - i] - ride[i]
					pad(at(ride[i].x, 0, ride[i].y, rad_to_deg(atan2(-d.x, -d.y))), ride[0] == "Wind lift")
		flush("Machines", g)
		props(name, g)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var big := 1.25 if name == "Town Square" else 1.0
				var m := Vector3(c.x + sx * (r.size.x / 2 + 2.6), -2.4, c.y + sz * (r.size.y / 2 + 2.6))
				var to := Vector3(-sx, 0, -sz).normalized()
				var wide := to.cross(Vector3.UP)
				for k: float in [-1.0, 1.0]:                # steel arms hold the engine
					var from := m + to * 1.72 * big + wide * k * 0.85 * big
					b.tube("metal", [from, from + to * 6.0 * big - wide * k * 0.3], 0.13, 0.13, 10, Color(0.8, 0.85, 0.9))
					b.tube("iron", [from + Vector3(0, -0.25, 0), from + to * 5.0 * big + Vector3(0, -2.2, 0)], 0.07, 0.07, 8)
				b.tube("copper", [m + to * 1.8 * big, m + to * 3.0 * big + Vector3(0, 0.35, 0), m + to * 6.0 * big + Vector3(0, 0.3, 0)], 0.09, 0.09, 8)
				flush("Arms", g)
				fan(name, c.x + sx * (r.size.x / 2 + 2.6), c.y + sz * (r.size.y / 2 + 2.6), 1.25 if name == "Town Square" else 1.0)
		if grass.has(name):
			many("Grass", _blades(), mats["blades"], grass[name][0], grass[name][1], g, false, 42.0)
	var one: Vector2 = Harbor.RIDES[0][1]                 # the cable of the cable car, on poles above the two platforms
	var two: Vector2 = Harbor.RIDES[0][2]
	b.rope(Vector3(one.x, 3.86, one.y), Vector3(two.x, 3.86, two.y), 0.02, 0.026, "iron", 24)
	flush("Cable")
	for t: Transform3D in lamps:
		b.box("iron", t * at(0, 0.02, 0.01), Vector3(0.10, 0.34, 0.025), 0.008)
		b.tube("iron", [t * Vector3(0, 0.12, 0.02), t * Vector3(0, 0.22, 0.10), t * Vector3(0, 0.25, 0.22), t * Vector3(0, 0.20, 0.30), t * Vector3(0, 0.13, 0.30)], 0.014, 0.012, 7)
		b.tube("iron", [t * Vector3(0, -0.10, 0.02), t * Vector3(0, 0.02, 0.10), t * Vector3(0, 0.20, 0.14)], 0.010, 0.010, 6)
		var q := t * at(0, 0, 0.30)
		b.lathe("iron", q, [[0.13, 0.03], [0.135, 0.045], [0.09, 0.09], [0.03, 0.13], [0.001, 0.15]], 12)
		b.lathe("glass", q, [[0.06, -0.20], [0.10, 0.03]], 6)
		b.lathe("iron", q, [[0.001, -0.24], [0.045, -0.23], [0.075, -0.20], [0.06, -0.19], [0.001, -0.19]], 12)
		b.lathe("light", q, [[0.001, -0.17], [0.022, -0.15], [0.03, -0.10], [0.018, -0.05], [0.001, -0.03]], 10)
		for i in 6:
			b.tube("iron", [q * Transform3D(Basis(Vector3.UP, TAU * i / 6), Vector3.ZERO) * Vector3(0, -0.20, 0.064), q * Transform3D(Basis(Vector3.UP, TAU * i / 6), Vector3.ZERO) * Vector3(0, 0.03, 0.104)], 0.006, 0.006, 4)
	flush("DoorLamps")
	var cols := []
	b.rng.seed = 12
	for i in plants.size():
		cols.append([Color(0.80, 0.08, 0.07), Color(0.95, 0.35, 0.45), Color(0.98, 0.95, 0.9), Color(0.55, 0.2, 0.6)][int(plants[i].origin.x * 0.37 + plants[i].origin.z * 0.61 + 100.0) % 4] * b.rng.randf_range(0.85, 1.1))
	many("Flowers", _flower(true), mats["petals"], plants, cols, town, false, 45.0)
	var white := []
	for p in plants:
		var v := b.rng.randf_range(0.8, 1.2)
		white.append(Color(v, v, v))
	many("FlowerLeaves", _flower(false), mats["petals"], plants, white, town, false, 45.0)
	for i in Harbor.BRIDGES.size():
		b.rng.seed = 40 + i
		bridge(Harbor.BRIDGES[i])
		flush("Bridge%d" % i)
	var tris := 0
	for m in town.find_children("*", "MeshInstance3D"):
		for s in m.mesh.get_surface_count():
			tris += m.mesh.surface_get_array_index_len(s) / 3 if m.mesh is ArrayMesh else 0
	var ps := PackedScene.new()
	ps.pack(town)
	print("saved ", ResourceSaver.save(ps, OUT + "town.scn", ResourceSaver.FLAG_COMPRESS), "  triangles ", tris, "  grass ", grass["Town Square"][0].size(), "  ", Time.get_ticks_msec() - t0, " ms")
	quit()
