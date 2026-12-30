class_name Harbor
extends Node3D
## Sky Harbor in gray boxes: five islands, bridges, and simple houses. can_stand() is the one truth about where a
## player may be; the host uses it to check everybody.

const ISLANDS := {
	"Town Square": Rect2(-14, -14, 28, 28), "Lighthouse": Rect2(-54, -10, 20, 20), "Engine House": Rect2(34, -11, 22, 22),
	"Market": Rect2(-10, -52, 20, 20), "Workshop": Rect2(-11, 34, 22, 20),
}
const BRIDGES := [Rect2(-35, -2, 22, 4), Rect2(13, -2, 22, 4), Rect2(-2, -33, 4, 20), Rect2(-2, 13, 4, 22)]
const BLOCKS := [Rect2(-11, -11, 6, 5), Rect2(6, -11, 5, 5), Rect2(-11, 7, 5, 4), Rect2(7, 6, 5, 6), Rect2(-50, -7, 5, 5),
	Rect2(44, -8, 8, 6), Rect2(-7, -48, 5, 5), Rect2(3, -47, 4, 6), Rect2(-8, 45, 7, 5), Rect2(4, 40, 4, 4)]
const BODY := 0.35
const BELL := Vector2.ZERO
const GATE := 1.2                   # half the length of a closed piece of bridge

## Two ways that are not bridges: [name, one end, other end, seconds]
const RIDES := [["Cable car", Vector2(-44, 7), Vector2(-8.5, -41), 6.0], ["Wind lift", Vector2(9.5, 46), Vector2(46, 8), 6.0]]

## The places where jobs are done: [kind, island, place]. "engine" and "bridge" are repairs, not jobs.
const STATIONS := [
	["valves", "Engine House", Vector2(38, -7)], ["feed", "Engine House", Vector2(50, 3)],
	["sail", "Town Square", Vector2(3.5, 11)], ["sail", "Market", Vector2(8, -36)],
	["cable", "Lighthouse", Vector2(-38, 7)], ["cable", "Town Square", Vector2(-12, -4)],
	["lift", "Workshop", Vector2(6, 51)], ["lamp", "Lighthouse", Vector2(-42, -5)],
	["boxes", "Market", Vector2(-7, -36)], ["boxes", "Workshop", Vector2(-8, 39)],
	["radio", "Town Square", Vector2(12, -4.5)], ["radio", "Workshop", Vector2(8.5, 36.5)],
	["engine", "Engine House", Vector2(38, 7)],
	["bridge", "Town Square", Vector2(-12.7, 3.4)], ["bridge", "Lighthouse", Vector2(-35.3, 3.4)],
	["bridge", "Town Square", Vector2(12.7, 3.4)], ["bridge", "Engine House", Vector2(35.3, 3.4)],
	["bridge", "Town Square", Vector2(3.4, -12.7)], ["bridge", "Market", Vector2(3.4, -33.3)],
	["bridge", "Town Square", Vector2(-3.4, 12.7)], ["bridge", "Workshop", Vector2(-3.4, 35.3)],
]
const FIRST_LEVER := 13             # two levers for each bridge, in the order of BRIDGES
const BRIDGE_TO := ["Lighthouse", "Engine House", "Market", "Workshop"]
const JOBS := ["valves", "sail", "cable", "feed", "lift", "lamp", "boxes", "radio"]
const CRATES := [Vector2(-4, -9), Vector2(5, 5), Vector2(-9, 3), Vector2(-40, 2), Vector2(-48, 4), Vector2(42, 2), Vector2(53, -9), Vector2(0, -38), Vector2(8, -50), Vector2(0, 41), Vector2(9, 40)]

## The closed piece of a bridge.
static func gate(b: int) -> Rect2:
	var c: Vector2 = BRIDGES[b].get_center()
	var half := Vector2(GATE, 2) if BRIDGES[b].size.x > BRIDGES[b].size.y else Vector2(2, GATE)
	return Rect2(c - half, half * 2)

## Nothing solid between two places?
static func clear(a: Vector2, b: Vector2) -> bool:
	var steps := int(a.distance_to(b) / 0.3) + 1
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		for r: Rect2 in BLOCKS:
			if r.has_point(p):
				return false
	return true

static func can_stand(p: Vector2, closed := -1) -> bool:
	if closed >= 0 and gate(closed).has_point(p):
		return false
	for b: Rect2 in BLOCKS:
		if b.grow(BODY).has_point(p):
			return false
	for r: Rect2 in ISLANDS.values():
		if r.grow(-BODY).has_point(p):
			return true
	for r: Rect2 in BRIDGES:
		var long := r.grow_individual(1.0, -BODY, 1.0, -BODY) if r.size.x > r.size.y else r.grow_individual(-BODY, 1.0, -BODY, 1.0)
		if long.has_point(p):
			return true
	return false

## One step, sliding along walls and edges.
static func step(from: Vector2, move: Vector2, closed := -1) -> Vector2:
	for t: Vector2 in [from + move, from + Vector2(move.x, 0), from + Vector2(0, move.y)]:
		if can_stand(t, closed):
			return t
	return from

static func island_at(p: Vector2) -> String:
	for n: String in ISLANDS:
		if ISLANDS[n].has_point(p):
			return n
	return ""

static func box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	var s := StandardMaterial3D.new()
	s.albedo_color = color
	s.roughness = 1.0
	if color.a < 1.0:
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b.material = s
	m.mesh = b
	m.position = at
	return m

static func sky() -> WorldEnvironment:
	var e := WorldEnvironment.new()
	e.environment = Environment.new()
	e.environment.background_mode = Environment.BG_COLOR
	e.environment.background_color = Color("93d2f0")
	e.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.environment.ambient_light_color = Color("dfeaf2")
	e.environment.ambient_light_energy = 0.7
	return e

static func sun() -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = Vector3(-50, -35, 0)
	l.light_energy = 0.9
	return l

var _sky: WorldEnvironment
var _dark := 0.0

## The storm comes over the islands: 0 is a clear day, 1 is a small circle of light.
func storm(to: float, delta: float, thick: float) -> void:
	_dark = move_toward(_dark, to, delta)
	var e := _sky.environment
	e.fog_enabled = _dark > 0.0
	e.fog_density = thick * _dark
	e.fog_light_color = Color("303752")
	e.background_color = Color("93d2f0").lerp(Color("303752"), _dark)

func _ready() -> void:
	_sky = sky()
	add_child(_sky)
	add_child(sun())
	add_child(box(Vector3(600, 1, 600), Vector3(0, -30, 0), Color("303752")))      # the storm
	var i := 0
	for n: String in ISLANDS:
		var r: Rect2 = ISLANDS[n]
		var c := r.get_center()
		add_child(box(Vector3(r.size.x, 1, r.size.y), Vector3(c.x, -0.5, c.y), Color.from_hsv(0.0, 0.0, 0.62 + 0.05 * i)))
		add_child(box(Vector3(r.size.x * 0.6, 5, r.size.y * 0.6), Vector3(c.x, -3.5, c.y), Color("6d6a68")))
		var l := Label3D.new()
		l.text = tr(n)
		l.font_size = 220
		l.outline_size = 40
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = Vector3(c.x, 9, c.y)
		add_child(l)
		i += 1
	for r: Rect2 in BRIDGES:
		add_child(box(Vector3(r.size.x, 0.3, r.size.y), Vector3(r.get_center().x, -0.14, r.get_center().y), Color("a8683a")))
	for r: Rect2 in BLOCKS:
		add_child(box(Vector3(r.size.x, 3.4, r.size.y), Vector3(r.get_center().x, 1.7, r.get_center().y), Color("8f9498")))
