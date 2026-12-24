class_name Cave
extends RefCounted
## Builds the cave as one long winding tube: a flat-ish floor and a rough rock vault above it.
## Path nodes: {p: Vector3 floor centre, w: half width, h: height, r: roughness, area: int}

const RING_ARC := 30
const RING_FLOOR := 9

var samples := []        # [{c, t (dir), s (side), w, h, r, area, d}]
var node_start := []     # sample index where each path node begins
var _grid := {}
const CELL := 3.0
var noise := FastNoiseLite.new()
var detail := FastNoiseLite.new()
var spike := FastNoiseLite.new()
var step := 0.75

func _init(seed_ := 7) -> void:
	noise.seed = seed_
	noise.frequency = 0.11
	noise.fractal_octaves = 4
	detail.seed = seed_ + 1
	detail.frequency = 0.55
	detail.fractal_octaves = 2
	spike.seed = seed_ + 2
	spike.frequency = 0.35

static func _cr(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

func sample_path(nodes: Array) -> void:
	samples.clear()
	node_start.clear()
	var n := nodes.size()
	var dist := 0.0
	for i in range(n - 1):
		var a: Dictionary = nodes[i]
		var b: Dictionary = nodes[i + 1]
		var p0: Vector3 = nodes[max(i - 1, 0)].p
		var p3: Vector3 = nodes[min(i + 2, n - 1)].p
		var seg_len := (a.p as Vector3).distance_to(b.p)
		var count := maxi(2, int(ceil(seg_len / step)))
		node_start.append(samples.size())
		for k in range(count):
			var u := float(k) / count
			var c := _cr(Vector3(p0.x, 0, p0.z), Vector3(a.p.x, 0, a.p.z), Vector3(b.p.x, 0, b.p.z), Vector3(p3.x, 0, p3.z), u)
			var us := u * u * (3.0 - 2.0 * u)
			c.y = lerpf(a.p.y, b.p.y, us)
			samples.append({
				"c": c, "w": lerpf(a.w, b.w, us), "h": lerpf(a.h, b.h, us), "r": lerpf(a.get("r", 1.0), b.get("r", 1.0), us),
				"area": a.get("area", 0) if u < 0.5 else b.get("area", 0), "d": dist,
			})
			dist += step
	var last: Dictionary = nodes[n - 1]
	node_start.append(samples.size())
	samples.append({"c": last.p, "w": last.w, "h": last.h, "r": last.get("r", 1.0), "area": last.get("area", 0), "d": dist})
	# frames from horizontal tangents (rings stay vertical)
	for i in samples.size():
		var a: Vector3 = samples[max(i - 2, 0)].c
		var b: Vector3 = samples[min(i + 2, samples.size() - 1)].c
		var t := b - a
		t.y = 0
		if t.length() < 0.001:
			t = Vector3(0, 0, -1)
		t = t.normalized()
		samples[i]["t"] = t
		samples[i]["s"] = t.cross(Vector3.UP).normalized()
	# spatial grid for fast nearest-sample queries
	_grid.clear()
	for i in samples.size():
		var c: Vector3 = samples[i].c
		var rad: float = samples[i].w + 4.0
		var x0 := int(floor((c.x - rad) / CELL))
		var x1 := int(floor((c.x + rad) / CELL))
		var z0 := int(floor((c.z - rad) / CELL))
		var z1 := int(floor((c.z + rad) / CELL))
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var key := Vector2i(gx, gz)
				if not _grid.has(key):
					_grid[key] = PackedInt32Array()
				_grid[key].append(i)

func ring_points(s: Dictionary) -> Array:
	## returns [positions, inward normals] for one cross-section
	var c: Vector3 = s.c
	var side: Vector3 = s.s
	var w: float = s.w
	var h: float = s.h
	var rough: float = s.r
	var pts := []
	var nrm := []
	for j in range(RING_ARC + 1):
		var a := PI * float(j) / RING_ARC
		var lx := cos(a) * w
		var ly := sin(a) * h
		var inward := -(side * (cos(a) / w) + Vector3.UP * (sin(a) / h)).normalized()
		var p := c + side * lx + Vector3.UP * ly
		var n := noise.get_noise_3dv(p) * 0.75 + detail.get_noise_3dv(p) * 0.18
		var amp := minf(w, h) * 0.32 * rough
		var d := n * amp
		# stalactites hanging from the vault
		if sin(a) > 0.55:
			var sp := spike.get_noise_3dv(p * 1.6)
			if sp > 0.32:
				d -= (sp - 0.32) * 5.5 * rough * minf(h * 0.25, 1.4)
		# keep a walkable band near the floor
		var low := clampf(ly / 1.3, 0.0, 1.0)
		d *= lerpf(0.35, 1.0, low)
		pts.append(p - inward * d)
		nrm.append(inward)
	for j in range(1, RING_FLOOR + 1):
		var u := float(j) / (RING_FLOOR + 1)
		var lx := lerpf(-w, w, u)
		var p := c + side * lx
		var edge := pow(absf(lx) / w, 5.0)
		p.y += noise.get_noise_3dv(p * 1.7) * 0.07 * rough + detail.get_noise_3dv(p * 2.0) * 0.035 + edge * 0.55
		pts.append(p)
		nrm.append(Vector3.UP)
	return [pts, nrm]

func build_mesh(i0: int, i1: int, mat: Material) -> Dictionary:
	## Mesh + collision faces for samples i0..i1 (inclusive)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := []
	for i in range(i0, i1 + 1):
		rings.append(ring_points(samples[i]))
	var m := RING_ARC + 1 + RING_FLOOR
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for r in rings:
		for j in m:
			verts.append(r[0][j])
			normals.append(r[1][j])
	# smooth normals from geometry, oriented inward
	var acc := PackedVector3Array()
	acc.resize(verts.size())
	var idx := PackedInt32Array()
	for ri in range(rings.size() - 1):
		for j in m:
			var j2 := (j + 1) % m
			var a := ri * m + j
			var b := ri * m + j2
			var c := (ri + 1) * m + j
			var d := (ri + 1) * m + j2
			for tri in [[a, c, b], [b, c, d]]:
				var fa: Vector3 = verts[tri[0]]
				var fb: Vector3 = verts[tri[1]]
				var fc: Vector3 = verts[tri[2]]
				var fn := (fb - fa).cross(fc - fa)
				var want: Vector3 = normals[tri[0]] + normals[tri[1]] + normals[tri[2]]
				if fn.dot(want) > 0.0:
					# Godot front faces wind clockwise: flip so the face looks into the tube
					tri = [tri[0], tri[2], tri[1]]
					fn = -fn
				for v in tri:
					acc[v] += -fn
					idx.append(v)
	for v in verts.size():
		var n := acc[v]
		if n.length() < 1e-6:
			n = normals[v]
		normals[v] = n.normalized()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	var faces := PackedVector3Array()
	for k in idx:
		faces.append(verts[k])
	return {"mesh": mesh, "faces": faces}

func end_cap(i: int, mat: Material, reverse: bool) -> ArrayMesh:
	## Closes the tube at sample i with a rough rock wall.
	var r := ring_points(samples[i])
	var pts: Array = r[0]
	var c: Vector3 = samples[i].c + Vector3.UP * samples[i].h * 0.45
	var t: Vector3 = samples[i].t * (-1.0 if reverse else 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := c + t * 1.8
	for j in pts.size():
		var a: Vector3 = pts[j]
		var b: Vector3 = pts[(j + 1) % pts.size()]
		var fn := (b - a).cross(center - a)
		var tri := [a, b, center]
		if fn.dot(-t) > 0.0:
			tri = [a, center, b]
		for v in tri:
			st.set_normal(-t)
			st.add_vertex(v)
	st.generate_normals()
	st.set_material(mat)
	return st.commit()

# ------------------------------------------------------------------ queries
func nearest(pos: Vector3, _hint := -1) -> int:
	var key := Vector2i(int(floor(pos.x / CELL)), int(floor(pos.z / CELL)))
	var best := -1
	var bd := 1e12
	if _grid.has(key):
		for i in _grid[key]:
			var c: Vector3 = samples[i].c
			var d := Vector2(c.x - pos.x, c.z - pos.z).length_squared() + pow((c.y - pos.y) * 0.6, 2.0)
			if d < bd:
				bd = d
				best = i
	if best >= 0:
		return best
	for i in samples.size():
		var d := (samples[i].c as Vector3).distance_squared_to(pos)
		if d < bd:
			bd = d
			best = i
	return maxi(best, 0)

func wall_point(i: int, angle_deg: float) -> Array:
	## [position on the rock, inward normal] at an angle around the vault (0 = right foot, 90 = top, 180 = left foot)
	var r := ring_points(samples[clampi(i, 0, samples.size() - 1)])
	var j := clampi(int(round(angle_deg / 180.0 * RING_ARC)), 0, RING_ARC)
	return [r[0][j], r[1][j]]

func floor_y(pos: Vector3) -> float:
	return (samples[nearest(pos)].c as Vector3).y
