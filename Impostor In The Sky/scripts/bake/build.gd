class_name Build
extends RefCounted
## Makes detailed shapes out of points: everything with the same material goes into one mesh. Sizes are in metres.

## material: [picture, metres that one picture covers, does the wood grain stand upright]
const SIZE := {"stone_wall": 2.6, "brick": 2.4, "plaster": 3.2, "beam": 1.6, "planks": 2.2, "boards": 2.0, "pine": 2.4, "tiles": 2.4, "slate": 4.6, "metal": 1.3, "brass": 1.0, "copper": 1.3, "iron": 1.0,
	"glass": 1.0, "dark": 1.0, "curtain": 0.8, "cap": 1.8, "rock": 5.0, "leather": 0.8, "bark": 1.3, "flags": 3.4}
const UPRIGHT := {"beam": true, "boards": true, "bark": true, "planks": false, "pine": false}

var parts := {}                     # material -> [points, normals, uvs, colors, indices]
var rng := RandomNumberGenerator.new()

func _part(m: String) -> Array:
	if not parts.has(m):
		parts[m] = [PackedVector3Array(), PackedVector3Array(), PackedVector2Array(), PackedColorArray(), PackedInt32Array()]
	return parts[m]

func point(m: String, p: Vector3, n: Vector3, uv: Vector2, c := Color.WHITE) -> int:
	var a := _part(m)
	a[0].append(p)
	a[1].append(n)
	a[2].append(uv)
	a[3].append(c)
	return a[0].size() - 1

func face(m: String, list: Array) -> void:
	_part(m)[4].append_array(PackedInt32Array(list))

## Four corners, seen from outside against the clock from bottom left.
func quad(m: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, col := Color.WHITE, n := Vector3.ZERO) -> void:
	if n == Vector3.ZERO:
		n = (b - a).cross(d - a).normalized()
	var s: float = SIZE.get(m, 1.0)
	var i := point(m, a, n, Vector2(uv.position.x, uv.end.y) / s, col)
	point(m, b, n, Vector2(uv.end.x, uv.end.y) / s, col)
	point(m, c, n, Vector2(uv.end.x, uv.position.y) / s, col)
	point(m, d, n, Vector2(uv.position.x, uv.position.y) / s, col)
	face(m, [i, i + 2, i + 1, i, i + 3, i + 2])

func shade(amount := 0.10) -> Color:
	var v := 1.0 + rng.randf_range(-amount, amount)
	return Color(v, v * rng.randf_range(0.98, 1.02), v * rng.randf_range(0.96, 1.03))

## A box with soft edges. The middle of the box is the origin of t.
func box(m: String, t: Transform3D, size: Vector3, edge := 0.0, col := Color.WHITE) -> void:
	var h := size / 2
	var e := minf(edge, minf(h.x, minf(h.y, h.z)) * 0.6)
	var off := Vector2(rng.randf(), rng.randf()) * 4.0
	var long := 0 if size.x >= size.y and size.x >= size.z else 1 if size.y >= size.z else 2
	var idx := {}
	var s: float = SIZE.get(m, 1.0)
	for ax in 3:
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		var turn := UPRIGHT.has(m) and ((long == u) == bool(UPRIGHT[m])) and long != ax
		for sg: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[ax] = sg
			var ids := []
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[ax] = h[ax] * sg
				p[u] = (h[u] - e) * q.x
				p[v] = (h[v] - e) * q.y
				var w := Vector2(p[u], p[v]) if u != 1 else Vector2(p[v], p[u])
				if turn != (u == 1):
					w = Vector2(w.y, w.x)
				if ax == 0 and not UPRIGHT.has(m):
					w = Vector2(p.z, -p.y)
				elif ax == 2 and not UPRIGHT.has(m):
					w = Vector2(p.x, -p.y)
				var i := point(m, t * p, (t.basis * n).normalized(), (w + off) / s, col)
				ids.append(i)
				idx[Vector3i(ax, int(sg), int(q.x) * 2 + int(q.y))] = i
			face(m, [ids[0], ids[2], ids[1], ids[0], ids[3], ids[2]] if sg > 0 else [ids[0], ids[1], ids[2], ids[0], ids[2], ids[3]])
	if e <= 0.0:
		return
	var at := func(ax: int, sg: Vector3i) -> int:      # the point of face ax at the corner sg
		return idx[Vector3i(ax, sg[ax], sg[(ax + 1) % 3] * 2 + sg[(ax + 2) % 3])]
	for ax in 3:                    # twelve soft edges
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		for su: int in [-1, 1]:
			for sv: int in [-1, 1]:
				var c0 := Vector3i.ZERO
				c0[ax] = -1
				c0[u] = su
				c0[v] = sv
				var c1 := c0
				c1[ax] = 1
				var l := [at.call(u, c0), at.call(v, c0), at.call(v, c1), at.call(u, c1)]
				_way(m, [l[0], l[1], l[2]])
				_way(m, [l[0], l[2], l[3]])
	for x: int in [-1, 1]:
		for y: int in [-1, 1]:
			for z: int in [-1, 1]:
				var c := Vector3i(x, y, z)
				_way(m, [at.call(0, c), at.call(1, c), at.call(2, c)])

## A triangle that turns itself so it can be seen from the side its points look to.
func _way(m: String, t: Array) -> void:
	var a := _part(m)
	var n: Vector3 = (a[0][t[1]] - a[0][t[0]]).cross(a[0][t[2]] - a[0][t[0]])
	if n.dot(a[1][t[0]] + a[1][t[1]] + a[1][t[2]]) > 0.0:
		t = [t[0], t[2], t[1]]
	face(m, t)

## A round thing: [[radius, height], ...] turned around the y axis of t.
func lathe(m: String, t: Transform3D, profile: Array, n := 20, col := Color.WHITE, around := TAU) -> void:
	var s: float = SIZE.get(m, 1.0)
	var len := 0.0
	var first := -1
	for j in profile.size():
		var p := Vector2(profile[j][0], profile[j][1])
		if j:
			len += p.distance_to(Vector2(profile[j - 1][0], profile[j - 1][1]))
		var d := (Vector2(profile[mini(j + 1, profile.size() - 1)][0], profile[mini(j + 1, profile.size() - 1)][1]) - Vector2(profile[maxi(j - 1, 0)][0], profile[maxi(j - 1, 0)][1])).normalized()
		for i in n + 1:
			var a := around * i / n
			var k := point(m, t * Vector3(sin(a) * p.x, p.y, cos(a) * p.x), (t.basis * Vector3(sin(a) * d.y, -d.x, cos(a) * d.y)).normalized(), Vector2(maxf(p.x, 0.12) * a, -len) / s, col)
			if first < 0:
				first = k
	for j in profile.size() - 1:
		for i in n:
			var q := first + j * (n + 1) + i
			face(m, [q, q + n + 1, q + 1, q + 1, q + n + 1, q + n + 2])

## A bent stick or rope along points.
func tube(m: String, pts: Array, r0: float, r1 := -1.0, n := 8, col := Color.WHITE) -> void:
	if r1 < 0.0:
		r1 = r0
	var s: float = SIZE.get(m, 1.0)
	var first := -1
	var len := 0.0
	var side := Vector3.RIGHT
	for j in pts.size():
		var d: Vector3 = (pts[mini(j + 1, pts.size() - 1)] - pts[maxi(j - 1, 0)]).normalized()
		side = (side - d * side.dot(d))
		side = side.normalized() if side.length() > 0.05 else d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := d.cross(side)
		var r := lerpf(r0, r1, float(j) / (pts.size() - 1))
		if j:
			len += (pts[j] - pts[j - 1]).length()
		for i in n + 1:
			var a := TAU * i / n
			var o := side * cos(a) + up * sin(a)
			var k := point(m, pts[j] + o * r, o, Vector2(ceilf(TAU * r0 / s) * i / n if m == "bark" else TAU * r0 * i / n / s, -len / s), col)
			if first < 0:
				first = k
	for j in pts.size() - 1:
		for i in n:
			var q := first + j * (n + 1) + i
			face(m, [q, q + n + 1, q + 1, q + 1, q + n + 1, q + n + 2])

## Half a pipe that lies along z of t with its back up: roof tiles. Turned over it is a gutter.
func half(m: String, t: Transform3D, r0: float, r1: float, l: float, n := 7, col := Color.WHITE) -> void:
	lathe(m, t * Transform3D(Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT), Vector3.ZERO), [[r0, 0], [r1, l]], n, col, PI)

func rope(a: Vector3, b: Vector3, sag: float, r := 0.02, m := "beam", n := 12) -> void:
	var p := []
	for i in n + 1:
		var k := float(i) / n
		p.append(a.lerp(b, k) - Vector3(0, sag * 4.0 * k * (1.0 - k), 0))
	tube(m, p, r, r, 6)

func mesh(m: String) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var p: Array = parts[m]
	a[Mesh.ARRAY_VERTEX] = p[0]
	a[Mesh.ARRAY_NORMAL] = p[1]
	a[Mesh.ARRAY_TEX_UV] = p[2]
	a[Mesh.ARRAY_COLOR] = p[3]
	a[Mesh.ARRAY_INDEX] = p[4]
	a[Mesh.ARRAY_TANGENT] = _tangents(p)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	if m not in ["clay", "awning_red", "awning_blue", "awning_green", "awning_yellow", "leaves"]:      # thin things break when they are made simpler
		im.generate_lods(25.0, 60.0, [])
	return im.get_mesh()

## Which way the picture runs at every point. Soft edges join points of different faces, so they do not count.
func _tangents(p: Array) -> PackedFloat32Array:
	var pts: PackedVector3Array = p[0]
	var nn: PackedVector3Array = p[1]
	var uv: PackedVector2Array = p[2]
	var ids: PackedInt32Array = p[4]
	var ts := PackedVector3Array()
	var bs := PackedVector3Array()
	ts.resize(pts.size())
	bs.resize(pts.size())
	for i in range(0, ids.size(), 3):
		var i0 := ids[i]
		var i1 := ids[i + 1]
		var i2 := ids[i + 2]
		var e1 := pts[i1] - pts[i0]
		var e2 := pts[i2] - pts[i0]
		var f := e2.cross(e1)
		var fl := f.length()
		if fl < 1e-10 or f.dot(nn[i0]) < 0.8 * fl or f.dot(nn[i1]) < 0.8 * fl or f.dot(nn[i2]) < 0.8 * fl:
			continue
		var u1 := uv[i1] - uv[i0]
		var u2 := uv[i2] - uv[i0]
		var det := u1.x * u2.y - u2.x * u1.y
		if absf(det) < 1e-12:
			continue
		var t := (e1 * u2.y - e2 * u1.y) * signf(det)
		var bt := (e2 * u1.x - e1 * u2.x) * signf(det)
		for k in 3:
			ts[ids[i + k]] += t
			bs[ids[i + k]] += bt
	var out := PackedFloat32Array()
	out.resize(pts.size() * 4)
	for i in pts.size():
		var n := nn[i]
		var t := ts[i] - n * n.dot(ts[i])
		if t.length_squared() < 1e-14:
			t = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT)
		t = t.normalized()
		out[i * 4] = t.x
		out[i * 4 + 1] = t.y
		out[i * 4 + 2] = t.z
		out[i * 4 + 3] = 1.0 if n.cross(t).dot(bs[i]) < 0.0 else -1.0
	return out
