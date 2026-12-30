class_name House
extends RefCounted
## One old house: stone foot, walls with real window holes, beams, shutters, flowers, a tiled roof and a chimney.

var b: Build
var r: RandomNumberGenerator
var plants := []                    # places for flowers: Transform3D
var lamps := []                     # places for lamps at the doors

const PLASTER := [Color(1.12, 1.02, 0.84), Color(1.15, 0.90, 0.62), Color(1.10, 0.76, 0.62), Color(0.86, 0.95, 0.98), Color(0.92, 1.0, 0.84), Color(1.14, 1.10, 1.02)]
const PAINT := [Color(0.30, 0.48, 0.52), Color(0.55, 0.22, 0.17), Color(0.28, 0.40, 0.27), Color(0.32, 0.36, 0.50), Color(0.62, 0.50, 0.30)]

func _init(build: Build) -> void:
	b = build
	r = build.rng

## A wall from (0, 0) to (w, h) in t, looking to +z, with holes: [x0, x1, y0, y1].
func wall(m: String, t: Transform3D, y0: float, w: float, h: float, holes: Array, off: float, col: Color, deep := 0.24) -> void:
	var xs := [0.0, w]
	var ys := [y0, h]
	for o: Array in holes:
		for x: float in [o[0], o[1]]:
			xs.append(x)
		for y: float in [o[2], o[3]]:
			ys.append(clampf(y, y0, h))
	xs.sort()
	ys.sort()
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			var a := Vector2(xs[i], ys[j])
			var c := Vector2(xs[i + 1], ys[j + 1])
			if c.x - a.x < 0.001 or c.y - a.y < 0.001:
				continue
			var mid := (a + c) / 2
			if holes.any(func(o: Array) -> bool: return mid.x > o[0] and mid.x < o[1] and mid.y > o[2] and mid.y < o[3]):
				continue
			b.quad(m, t * Vector3(a.x, a.y, 0), t * Vector3(c.x, a.y, 0), t * Vector3(c.x, c.y, 0), t * Vector3(a.x, c.y, 0), Rect2(off + a.x, -c.y, c.x - a.x, c.y - a.y), col)
	for o: Array in holes:
		var l: float = maxf(o[2], y0)
		var u: float = minf(o[3], h)
		if u <= l:
			continue
		var p := [Vector3(o[0], l, 0), Vector3(o[1], l, 0), Vector3(o[1], u, 0), Vector3(o[0], u, 0)]
		for i in 4:
			if (i == 0 and l > o[2]) or (i == 2 and u < o[3]):
				continue
			var a: Vector3 = p[i]
			var c: Vector3 = p[(i + 1) % 4]
			b.quad(m, t * a, t * c, t * (c - Vector3(0, 0, deep)), t * (a - Vector3(0, 0, deep)), Rect2(0, 0, (c - a).length(), deep), col * Color(0.8, 0.8, 0.8))

func window(t: Transform3D, w: float, h: float, paint: Color, shutters: bool, flowers: bool) -> void:
	var z := -0.13
	for s: float in [-1.0, 1.0]:
		b.box("beam", t * Transform3D(Basis(), Vector3(s * (w / 2 - 0.035), 0, z)), Vector3(0.07, h, 0.09), 0.01, Color(1.6, 1.55, 1.45))
		b.box("beam", t * Transform3D(Basis(), Vector3(0, s * (h / 2 - 0.035), z)), Vector3(w, 0.07, 0.09), 0.01, Color(1.6, 1.55, 1.45))
	b.box("beam", t * Transform3D(Basis(), Vector3(0, 0, z)), Vector3(0.05, h, 0.06), 0.008, Color(1.6, 1.55, 1.45))
	for y: float in [-0.17, 0.17]:
		b.box("beam", t * Transform3D(Basis(), Vector3(0, y * h, z)), Vector3(w, 0.03, 0.04), 0.0, Color(1.6, 1.55, 1.45))
	b.quad("glass", t * Vector3(-w / 2, -h / 2, z), t * Vector3(w / 2, -h / 2, z), t * Vector3(w / 2, h / 2, z), t * Vector3(-w / 2, h / 2, z), Rect2(0, 0, 1, 1))
	b.quad("dark", t * Vector3(-w / 2, -h / 2, z - 0.35), t * Vector3(w / 2, -h / 2, z - 0.35), t * Vector3(w / 2, h / 2, z - 0.35), t * Vector3(-w / 2, h / 2, z - 0.35), Rect2(0, 0, 1, 1))
	for s: float in [-1.0, 1.0]:        # curtains
		var cw := w * r.randf_range(0.20, 0.34)
		var n := 8
		for i in n:
			var x0 := s * (w / 2 - cw * i / n)
			var x1 := s * (w / 2 - cw * (i + 1) / n)
			var z0 := z - 0.10 + 0.025 * (i % 2)
			var z1 := z - 0.10 + 0.025 * ((i + 1) % 2)
			var p := [t * Vector3(x0, -h / 2, z0), t * Vector3(x1, -h / 2, z1), t * Vector3(x1, h / 2, z1), t * Vector3(x0, h / 2, z0)]
			if s > 0:
				p = [p[1], p[0], p[3], p[2]]
			b.quad("curtain", p[0], p[1], p[2], p[3], Rect2(0, 0, 0.1, h))
	b.box("cap", t * Transform3D(Basis(), Vector3(0, -h / 2 - 0.05, 0.03)), Vector3(w + 0.26, 0.09, 0.24), 0.015, b.shade())
	if shutters:
		for s: float in [-1.0, 1.0]:
			var sw := w / 2
			var q := t * Transform3D(Basis(Vector3.UP, s * -0.07), Vector3(s * (w / 2 + sw / 2 + 0.03), 0, 0.045))
			for k: float in [-1.0, 1.0]:
				b.box("paint", q * Transform3D(Basis(), Vector3(k * (sw / 2 - 0.035), 0, 0)), Vector3(0.07, h + 0.06, 0.05), 0.008, paint)
				b.box("paint", q * Transform3D(Basis(), Vector3(0, k * (h / 2 - 0.01), 0)), Vector3(sw, 0.08, 0.05), 0.008, paint)
			b.box("paint", q, Vector3(sw, 0.07, 0.05), 0.0, paint)
			var n := int(h / 0.075)
			for i in n:
				b.box("paint", q * Transform3D(Basis(Vector3.RIGHT, 0.6), Vector3(0, -h / 2 + 0.06 + (h - 0.12) * (i + 0.5) / n, 0)), Vector3(sw - 0.12, 0.066, 0.012), 0.0, paint * b.shade(0.06))
	if flowers:
		b.box("planks", t * Transform3D(Basis(), Vector3(0, -h / 2 - 0.02, 0.24)), Vector3(w + 0.1, 0.19, 0.2), 0.012, Color(0.8, 0.7, 0.6))
		for i in int((w + 0.1) / 0.13):
			plants.append(t * Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.8, 1.25)), Vector3(-w / 2 + 0.03 + 0.13 * i, -h / 2 + 0.06, 0.25 + r.randf_range(-0.03, 0.05))))

func door(t: Transform3D, w: float, h: float, paint: Color) -> void:
	for s: float in [-1.0, 1.0]:
		b.box("beam", t * Transform3D(Basis(), Vector3(s * (w / 2 + 0.03), h / 2, 0.02)), Vector3(0.16, h + 0.1, 0.22), 0.018, Color(0.75, 0.65, 0.55))
	b.box("beam", t * Transform3D(Basis(), Vector3(0, h + 0.06, 0.03)), Vector3(w + 0.42, 0.2, 0.26), 0.02, Color(0.75, 0.65, 0.55))
	var n := 6
	for i in n:
		b.box("paint", t * Transform3D(Basis(), Vector3(-w / 2 + w * (i + 0.5) / n, h / 2, -0.12)), Vector3(w / n - 0.006, h, 0.06), 0.008, paint * b.shade(0.10))
	for y: float in [0.2, 0.78]:
		b.box("iron", t * Transform3D(Basis(), Vector3(-0.05, h * y, -0.08)), Vector3(w - 0.14, 0.05, 0.014), 0.004)
		for i in 5:
			b.lathe("iron", t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(-w / 2 + 0.12 + i * (w - 0.3) / 4, h * y, -0.073)), [[0.016, 0], [0.012, 0.010], [0.001, 0.014]], 8)
	b.lathe("brass", t * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(w / 2 - 0.13, h * 0.47, -0.09)), [[0.045, 0], [0.045, 0.012], [0.018, 0.018], [0.018, 0.05], [0.036, 0.06], [0.036, 0.085], [0.001, 0.1]], 14)
	b.box("cap", t * Transform3D(Basis(), Vector3(0, 0.05, 0.13)), Vector3(w + 0.5, 0.1, 0.5), 0.02, b.shade())
	lamps.append(t * Transform3D(Basis(), Vector3(w / 2 + 0.42, h * 0.92, 0.0)))

## style 0: stone below, beams above. 1: brick. 2: plaster with shutters. 3: wood above.
func make(rect: Rect2, h: float, style: int, seed_: int, look: Vector2) -> void:
	r.seed = seed_
	var c := rect.get_center()
	var turn := rect.size.x < rect.size.y
	var a := (rect.size.y if turn else rect.size.x) - 0.1
	var d := (rect.size.x if turn else rect.size.y) - 0.1
	var t := Transform3D(Basis(Vector3.UP, PI / 2 if turn else 0.0), Vector3(c.x, 0, c.y))
	var to := t.basis.inverse() * Vector3(look.x, 0, look.y)      # where the door looks
	var plaster: Color = PLASTER[seed_ % PLASTER.size()]
	var paint: Color = PAINT[(seed_ * 3 + 1) % PAINT.size()]
	var low: String = ["stone_wall", "brick", "plaster", "stone_wall"][style]
	var high: String = ["plaster", "brick", "plaster", "pine"][style]
	var lowc := plaster if style == 2 else Color(1.05, 1.0, 0.95)
	var highc := Color.WHITE if style == 1 else Color(0.62, 0.50, 0.42) if style == 3 else plaster
	var mid := 2.75
	var rise := d * (0.62 if style != 1 else 0.52)
	var four := [[t * Transform3D(Basis(), Vector3(-a / 2, 0, d / 2)), a, Vector3(0, 0, 1)], [t * Transform3D(Basis(Vector3.UP, PI), Vector3(a / 2, 0, -d / 2)), a, Vector3(0, 0, -1)],
		[t * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(a / 2, 0, d / 2)), d, Vector3(1, 0, 0)], [t * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-a / 2, 0, -d / 2)), d, Vector3(-1, 0, 0)]]
	var best := 0
	for i in 4:
		if (four[i][2] as Vector3).dot(to) > (four[best][2] as Vector3).dot(to):
			best = i
	var jut := 0.16 if style in [0, 3] else 0.0         # the upper floor stands out a little
	var off := 0.0
	for i in 4:
		var q: Transform3D = four[i][0]
		var w: float = four[i][1]
		var n := maxi(1, int(round(w / 1.9)))
		var lows := []
		var highs := []
		for k in n:
			var x := w * (k + 0.5) / n
			if i == best and k == n / 2:
				lows.append([x - 0.52, x + 0.52, -1.0, 2.15])
			else:
				lows.append([x - 0.42, x + 0.42, 0.95, 2.15])
			highs.append([x - 0.40, x + 0.40, mid + 0.85, mid + 2.0])
		wall(low, q, 0.0, w, mid, lows, off, lowc)
		var qq := q * Transform3D(Basis(), Vector3(-jut, 0, jut))
		var ww := w + jut * 2
		for o: Array in highs:
			o[0] += jut
			o[1] += jut
		wall(high, qq, mid, ww, h, highs, off + 3.0, highc)
		if i == best:
			_foot(q, w, lows[n / 2])
		else:
			b.box("cap", q * Transform3D(Basis(), Vector3(w / 2, 0.18, 0.03)), Vector3(w + 0.16, 0.42, 0.16), 0.03, Color(0.86, 0.84, 0.8))
		for k in n:
			var o: Array = lows[k]
			var x: float = (o[0] + o[1]) / 2
			if o[2] < 0.0:
				door(q * Transform3D(Basis(), Vector3(x, 0, 0)), 1.04, 2.15, paint)
			else:
				window(q * Transform3D(Basis(), Vector3(x, 1.55, 0)), 0.84, 1.2, paint, style in [1, 2], r.randf() < 0.55)
			o = highs[k]
			window(qq * Transform3D(Basis(), Vector3((o[0] + o[1]) / 2, mid + 1.425, 0)), 0.80, 1.15, paint, style in [1, 2], r.randf() < 0.45)
		if jut > 0.0:
			_timber(qq, ww, mid, h, highs, style == 0)
			for k in int(w / 0.55) + 1:             # ends of the floor beams
				b.box("beam", q * Transform3D(Basis(), Vector3(0.1 + k * (w - 0.2) / int(w / 0.55), mid - 0.10, jut * 0.6)), Vector3(0.13, 0.17, 0.34), 0.02, Color(0.62, 0.50, 0.42) * b.shade())
		elif style == 2:
			for s in 2:                              # corner stones
				for k in int(h / 0.36):
					var l := 0.42 if k % 2 == 0 else 0.26
					b.box("cap", q * Transform3D(Basis(), Vector3(l / 2 - 0.02 if s == 0 else w - l / 2 + 0.02, 0.4 + k * 0.36, 0.0)), Vector3(l, 0.34, 0.09), 0.02, b.shade(0.08))
			b.box("cap", q * Transform3D(Basis(), Vector3(w / 2, mid + 0.1, 0.03)), Vector3(w + 0.1, 0.14, 0.12), 0.03)
		else:
			for y: float in [mid, h - 0.24]:
				b.box("cap", q * Transform3D(Basis(), Vector3(w / 2, y, 0.03)), Vector3(w + 0.14, 0.16, 0.14), 0.03, Color(1.0, 0.95, 0.9))
		if style in [1, 2]:
			for k in n:
				for y: float in [2.15, mid + 2.0]:
					if y > 2.2 or lows[k][2] > 0.0:
						b.box("cap", q * Transform3D(Basis(), Vector3((lows[k][0] + lows[k][1]) / 2, y + 0.09, 0.02)), Vector3(1.12, 0.18, 0.08), 0.02, Color(1.0, 0.97, 0.92))
		off += w
	roof(t, a + jut * 2, d + jut * 2, h, rise, high, highc, style)

func _foot(q: Transform3D, w: float, hole: Array) -> void:
	for p: Array in [[-0.08, hole[0] - 0.1], [hole[1] + 0.1, w + 0.08]]:
		if p[1] - p[0] > 0.1:
			b.box("cap", q * Transform3D(Basis(), Vector3((p[0] + p[1]) / 2, 0.18, 0.03)), Vector3(p[1] - p[0], 0.42, 0.16), 0.03, Color(0.86, 0.84, 0.8))

func _timber(q: Transform3D, w: float, y0: float, y1: float, holes: Array, cross: bool) -> void:
	var col := func() -> Color: return Color(0.56, 0.44, 0.36) * b.shade(0.14)
	var beam := func(x0: float, ya: float, x1: float, yb: float, k := 0.17, z := 0.02) -> void:
		var v := Vector2(x1 - x0, yb - ya)
		b.box("beam", q * Transform3D(Basis(Vector3.BACK, v.angle() + r.randf_range(-0.004, 0.004)), Vector3((x0 + x1) / 2, (ya + yb) / 2, z)), Vector3(v.length(), k + r.randf_range(-0.015, 0.02), 0.11), 0.022, col.call())
	for y: float in [y0 + 0.08, y1 - 0.20]:
		beam.call(-0.06, y, w + 0.06, y, 0.2, 0.035)
	if not cross:
		for x: float in [0.06, w - 0.06]:
			beam.call(x, y0, x, y1, 0.2, 0.03)
		return
	beam.call(0.0, holes[0][2] - 0.16, w, holes[0][2] - 0.16, 0.14)
	var xs := [0.07, w - 0.07]
	for o: Array in holes:
		xs.append(o[0] - 0.09)
		xs.append(o[1] + 0.09)
	xs.sort()
	for x: float in xs:
		beam.call(x, y0 + 0.1, x, y1 - 0.1)
	for i in xs.size() - 1:
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		if i % 2 == 1:                               # under and over a window
			beam.call(x0, holes[0][3] + 0.1, x1, holes[0][3] + 0.1, 0.13)
			beam.call(x0, y0 + 0.18, x1, holes[0][2] - 0.22, 0.11, 0.008)
			beam.call(x1, y0 + 0.18, x0, holes[0][2] - 0.22, 0.11, 0.004)
		elif x1 - x0 > 0.35:
			if i < xs.size() / 2:
				beam.call(x0 + 0.04, y0 + 0.2, x1 - 0.04, holes[0][3], 0.12, 0.01)
			else:
				beam.call(x1 - 0.04, y0 + 0.2, x0 + 0.04, holes[0][3], 0.12, 0.01)

func roof(t: Transform3D, a: float, d: float, h: float, rise: float, m: String, col: Color, style: int) -> void:
	var over := 0.55
	var side := 0.45
	var tile := "slate" if style in [1, 3] else "tiles"
	var k := rise / (d / 2)
	var slope := Vector2(d / 2 + over, rise + over * k).length()
	var ang := atan2(rise, d / 2)
	for s: float in [-1.0, 1.0]:                     # the two sides of the roof
		var q := t * Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3(0, h + rise + 0.10, 0)) * Transform3D(Basis(Vector3.RIGHT, ang), Vector3.ZERO)
		var l := a / 2 + side
		var tc := Color(0.92, 0.86, 0.82) if tile == "tiles" else Color(0.95, 0.95, 1.02)
		var rows := 10
		var cols := 14
		var first := -1
		for j in rows + 1:                           # an old roof is never quite flat
			for i in cols + 1:
				var x := lerpf(-l, l, float(i) / cols)
				var z := slope * j / rows
				var sag := -0.05 * sin(PI * j / rows) * sin(PI * i / cols) + r.randf_range(-0.008, 0.008)
				var p := b.point(tile, q * Vector3(x, sag, z), (q.basis * Vector3.UP), Vector2(x + 20.0, z + 0.02) / Build.SIZE[tile], tc)
				first = p if first < 0 else first
		for j in rows:
			for i in cols:
				var p := first + j * (cols + 1) + i
				b.face(tile, [p, p + 1, p + cols + 2, p, p + cols + 2, p + cols + 1])
		b.box("beam", q * Transform3D(Basis(), Vector3(0, -0.09, slope / 2)), Vector3(l * 2 - 0.05, 0.05, slope - 0.05), 0.0, Color(0.55, 0.45, 0.38))
		for x: float in [-l, l]:                     # boards on the ends
			b.box("beam", q * Transform3D(Basis(), Vector3(x, -0.07, slope / 2 - 0.02)), Vector3(0.06, 0.24, slope + 0.05), 0.012, Color(0.60, 0.50, 0.42))
		for i in int(l * 2 / 0.6) + 1:               # the ends of the rafters
			b.box("beam", q * Transform3D(Basis(), Vector3(-l + 0.12 + i * (l * 2 - 0.24) / int(l * 2 / 0.6), -0.19, slope - 0.36)), Vector3(0.09, 0.14, 0.7), 0.012, Color(0.6, 0.5, 0.42))
		if tile == "tiles":                          # round tiles on the lower edge
			for i in int(l * 2 / 0.185):
				b.half("clay" if tile == "tiles" else tile, q * Transform3D(Basis(), Vector3(-l + 0.09 + i * 0.185, -0.02, slope - 0.22)), 0.084, 0.092, 0.28, 6, Color(0.95, 0.85, 0.8) * b.shade(0.16))
		var ey := h - over * k - 0.02
		var g := t * Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, ey, d / 2 + over + 0.05))
		b.half("copper", g * Transform3D(Basis(Vector3.BACK, PI) * Basis(Vector3.UP, PI / 2), Vector3(l, 0.06, 0)), 0.075, 0.075, l * 2, 8)
		b.lathe("copper", g * Transform3D(Basis(Vector3.BACK, PI) * Basis(Vector3.UP, PI / 2), Vector3(l, 0.06, 0)) * Transform3D(Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT), Vector3.ZERO), [[0.066, l * 2], [0.066, 0]], 8, Color(0.6, 0.6, 0.6), PI)
		b.tube("copper", [g * Vector3(-a / 2 + 0.05, 0.0, 0), g * Vector3(-a / 2 + 0.05, -0.16, -0.05), g * Vector3(-a / 2 + 0.05, -0.42, -over - 0.0), g * Vector3(-a / 2 + 0.05, -0.65, -over + 0.02), g * Vector3(-a / 2 + 0.05, -ey + 0.25, -over + 0.02), g * Vector3(-a / 2 + 0.05, -ey + 0.12, -over + 0.12)], 0.04, 0.04, 8)
	for i in int((a + side * 2) / 0.32):             # the top of the roof
		b.half("clay", t * Transform3D(Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, 0.05), Vector3(-a / 2 - side + i * 0.32, h + rise + 0.06, 0)), 0.13, 0.145, 0.37, 8, (Color(0.95, 0.85, 0.8) if tile == "tiles" else Color(0.55, 0.52, 0.55)) * b.shade(0.12))
	for s: float in [-1.0, 1.0]:                     # the pointed walls
		var q := t * Transform3D(Basis(Vector3.UP, PI / 2 * s), Vector3(s * a / 2, h, 0))
		var i := b.point(m, q * Vector3(-d / 2, 0, 0), q.basis.z, Vector2(0, 0), col)
		b.point(m, q * Vector3(d / 2, 0, 0), q.basis.z, Vector2(d, 0) / Build.SIZE.get(m, 1.0), col)
		b.point(m, q * Vector3(0, rise, 0), q.basis.z, Vector2(d / 2, -rise) / Build.SIZE.get(m, 1.0), col)
		b.face(m, [i, i + 2, i + 1])
		if style in [0, 3]:
			for x: float in [-0.27, 0.0, 0.27]:
				if x != 0.0:
					var top := rise * (1.0 - absf(x) * 2.0)
					b.box("beam", q * Transform3D(Basis(), Vector3(x * d, top / 2, 0.02)), Vector3(0.15, top, 0.1), 0.02, Color(0.56, 0.44, 0.36) * b.shade())
			b.box("beam", q * Transform3D(Basis(), Vector3(0, 0.02, 0.03)), Vector3(d, 0.18, 0.12), 0.02, Color(0.56, 0.44, 0.36))
		b.quad("dark", q * Vector3(-0.31, rise * 0.4 - 0.4, 0.006), q * Vector3(0.31, rise * 0.4 - 0.4, 0.006), q * Vector3(0.31, rise * 0.4 + 0.4, 0.006), q * Vector3(-0.31, rise * 0.4 + 0.4, 0.006), Rect2(0, 0, 1, 1))
		window(q * Transform3D(Basis(), Vector3(0, rise * 0.40, 0.14)), 0.62, 0.8, PAINT[1], false, false)
		b.box("beam", q * Transform3D(Basis(), Vector3(0, rise * 0.40 + 0.46, 0.06)), Vector3(0.9, 0.12, 0.16), 0.02, Color(0.56, 0.44, 0.36))
	var cx := a * (0.28 if r.randf() < 0.5 else -0.28)
	var cy := h + rise * 0.55
	var ct := t * Transform3D(Basis(), Vector3(cx, cy, d * 0.16))
	b.box("brick", ct * Transform3D(Basis(), Vector3(0, rise * 0.32, 0)), Vector3(0.72, rise * 0.64 + 1.0, 0.56), 0.012, Color(0.92, 0.88, 0.85))
	for i in 3:
		b.box("brick", ct * Transform3D(Basis(), Vector3(0, rise * 0.64 + 0.42 + i * 0.075, 0)), Vector3(0.78 + 0.07 * i, 0.075, 0.62 + 0.07 * i), 0.012, Color(0.85, 0.82, 0.8) * b.shade(0.08))
	b.box("cap", ct * Transform3D(Basis(), Vector3(0, rise * 0.64 + 0.68, 0)), Vector3(1.0, 0.09, 0.84), 0.02, Color(0.7, 0.7, 0.7))
	for x: float in [-0.18, 0.18]:
		b.lathe("clay", ct * Transform3D(Basis(), Vector3(x, rise * 0.64 + 0.7, 0)), [[0.13, 0], [0.115, 0.05], [0.10, 0.32], [0.125, 0.36], [0.125, 0.41], [0.085, 0.41], [0.08, 0.1]], 14, Color(0.9, 0.75, 0.68))
