class_name Level
extends Node3D
## The magic world under the Black Mine: four areas joined in one long cave, with puzzles, gates,
## shrines (checkpoints), monster encounters, three bosses and the portal home.

signal toast(text: String, secs: float)
signal boss_started(b: Boss)
signal boss_ended
signal fade(to_black: bool)
signal story_started(id: String)
signal story_line(who: String, text: String)
signal story_ended
signal note_opened(title: String, text: String)
signal finished

class ClimbZone:
	var base: Vector3
	var top: Vector3
	var wall_normal: Vector3
	var i := 0
	func bottom_point(_p: Vector3) -> Vector3:
		return base
	func top_point(_p: Vector3) -> Vector3:
		return top

# [length, turn degrees, rise, half width, height, roughness, area, mark]
const SEG := [
	[7, 0, 0, 5.5, 6.0, 0.8, 0, "start"],
	[8, 10, 0, 3.0, 3.8, 1.0, 0],
	[10, -20, -0.5, 2.8, 3.5, 1.0, 0, "tut1"],
	[10, 15, 0, 3.2, 3.8, 1.0, 0, "tut_combat"],
	[8, 0, 0, 6.5, 7.0, 0.9, 0],
	[8, -10, 0, 6.5, 7.5, 0.9, 0, "hall1"],
	[5, 0, 0, 3.8, 8.0, 1.0, 0, "cliff1"],
	[1.2, 0, 3.6, 3.8, 5.0, 0.8, 0],
	[5, 0, 0, 3.2, 4.0, 1.0, 0],
	[7, 20, 0, 3.0, 3.8, 1.0, 0, "drop1"],
	[1.2, 0, -4.0, 6.0, 8.5, 0.8, 0],
	[8, 0, 0, 7.0, 8.0, 0.9, 0, "hall2"],
	[6, 0, 0, 4.5, 5.0, 1.0, 0, "pit_shrine"],
	[4, 0, 0, 3.0, 4.0, 1.0, 0, "pit_in_door"],
	[8, 12, 0, 8.5, 9.0, 0.9, 0],
	[10, -12, 0, 9.5, 10.0, 0.9, 0, "pit"],
	[8, 0, 0, 8.5, 9.0, 0.9, 0],
	[4, 0, 0, 3.0, 4.0, 1.0, 0, "pit_out_door"],
	[8, -15, 0, 6.5, 7.0, 0.9, 0, "lamps"],
	[5, 0, 0, 3.0, 3.8, 1.0, 0, "gate1"],
	[8, 10, 0, 3.0, 3.8, 1.0, 0, "shrine1"],
	[8, -10, -1, 3.0, 4.0, 1.0, 0, "foreman_door"],
	[6, 0, 0, 10.0, 10.0, 0.8, 0],
	[10, 0, 0, 11.0, 11.0, 0.8, 0, "foreman"],
	[8, 0, 0, 9.0, 9.0, 0.8, 0],
	[4, 0, 0, 3.0, 4.0, 1.0, 1, "gate2"],
	[10, 25, -1.5, 3.2, 4.5, 1.1, 1],
	[10, -10, 0, 5.5, 8.0, 1.1, 1, "weep1"],
	[10, -20, 0, 5.0, 7.0, 1.1, 1],
	[6, 0, 0, 4.5, 5.0, 1.0, 1, "flood_shrine"],
	[4, 0, 0, 3.0, 4.0, 1.0, 1, "flood_in_door"],
	[8, -14, 0, 8.5, 9.0, 0.9, 1],
	[10, 14, 0, 9.5, 10.0, 0.9, 1, "flood"],
	[8, 0, 0, 8.5, 9.0, 0.9, 1],
	[4, 0, 0, 3.0, 4.0, 1.0, 1, "flood_out_door"],
	[6, 0, 0, 4.0, 9.0, 1.0, 1, "boost"],
	[4, 0, 0, 3.0, 4.0, 1.0, 1, "gate3"],
	[10, 20, 0, 7.5, 9.0, 1.0, 1, "runes"],
	[6, 0, 0, 6.5, 8.0, 1.0, 1],
	[4, 0, 0, 3.0, 4.0, 1.0, 1, "gate4"],
	[8, -15, 0, 3.0, 4.0, 1.0, 1, "shrine2"],
	[6, 0, 0, 3.0, 4.0, 1.0, 1, "weeper_door"],
	[6, 0, 0, 10.0, 10.0, 0.9, 1],
	[10, 0, 0, 11.0, 12.0, 0.9, 1, "weeper"],
	[8, 0, 0, 9.0, 10.0, 0.9, 1],
	[4, 0, 0, 3.0, 4.0, 1.0, 2, "gate5"],
	[10, -20, -1, 3.5, 4.5, 1.2, 2],
	[10, 15, 0, 6.0, 8.0, 1.2, 2, "bone1"],
	[6, 0, 0, 4.5, 5.0, 1.0, 2, "ossuary_shrine"],
	[4, 0, 0, 3.0, 4.0, 1.0, 2, "ossuary_in_door"],
	[8, 10, 0, 8.5, 9.0, 0.9, 2],
	[10, -10, 0, 9.5, 10.0, 0.9, 2, "ossuary"],
	[8, 0, 0, 8.5, 9.0, 0.9, 2],
	[4, 0, 0, 3.0, 4.0, 1.0, 2, "ossuary_out_door"],
	[5, 0, 0, 4.0, 8.5, 1.1, 2, "cliff2"],
	[1.2, 0, 3.8, 4.0, 5.5, 0.9, 2],
	[5, 0, 0, 3.5, 4.5, 1.1, 2],
	[6, -25, 0, 3.2, 4.0, 1.1, 2, "drop2"],
	[1.2, 0, -4.2, 6.5, 9.0, 0.9, 2],
	[10, 0, 0, 8.0, 9.0, 1.0, 2, "statues"],
	[6, 0, 0, 7.0, 8.0, 1.0, 2],
	[4, 0, 0, 3.0, 4.0, 1.0, 2, "gate6"],
	[8, 15, 0, 3.0, 4.0, 1.0, 3, "shrine3"],
	[10, -10, 0.5, 3.5, 5.0, 1.2, 3],
	[10, 10, 0, 6.5, 8.0, 1.0, 3, "veil1"],
	[6, 0, 0, 4.5, 5.0, 1.0, 3, "veil_trial_shrine"],
	[4, 0, 0, 3.0, 4.0, 1.0, 3, "veil_trial_in_door"],
	[8, -12, 0, 8.5, 9.0, 0.9, 3],
	[10, 12, 0, 9.5, 10.0, 0.9, 3, "veil_trial"],
	[8, 0, 0, 8.5, 9.0, 0.9, 3],
	[4, 0, 0, 3.0, 4.0, 1.0, 3, "veil_trial_out_door"],
	[10, -15, 0, 4.0, 5.0, 1.1, 3, "shrine4"],
	[6, 0, 0, 3.2, 4.5, 1.1, 3, "warden_door"],
	[6, 0, 0, 12.0, 12.0, 0.8, 3],
	[10, 0, 0, 13.0, 14.0, 0.8, 3, "warden"],
	[10, 0, 0, 11.0, 12.0, 0.8, 3, "portal"],
	[4, 0, 0, 3.0, 4.0, 1.0, 4, "exit_gate"],
	[9, 20, 1.0, 3.0, 4.0, 1.1, 4],
	[9, -25, 1.2, 3.2, 4.3, 1.1, 4, "exit_tunnel"],
	[9, 15, 1.0, 3.6, 4.8, 1.0, 4],
	[7, 0, 0.3, 4.6, 5.8, 0.9, 4, "cave_mouth"],
]
const THEMES := ["mine", "weep", "bone", "veil", "mine"]
const MUSIC := ["mine", "weep", "bone", "veil", "fight"]
const SHRINES := ["start", "pit_shrine", "shrine1", "flood_shrine", "shrine2", "ossuary_shrine", "shrine3", "veil_trial_shrine", "shrine4"]
const ARENAS := ["pit", "flood", "ossuary", "veil_trial"]

var cave: Cave
var dad: Hero
var son: Hero
var marks := {}               # mark name -> sample index
var climb_zones := []
var interactables := []
var gates := {}
var triggers := []
var encounters := {}          # id -> {monsters: [], on_clear: Callable}
var progress_i := 0
var area := -1
var boss: Boss = null
var boss_id := ""
var _hints := {}
var _stones := []
var _coins := []
var _hitstop := false
var _respawning := false
var _down_t := 0.0
var _story := []
var _story_t := 0.0
var _story_id := ""
var _lamp_order := []
var _rune_lit := {}
var _statues := []
var portal_node: Node3D
var cams := []
var env: Environment
var _son_lines_t := 30.0
var _collapse := false          # after the Warden: the cave falls apart until you get out
var _collapse_t := 4.0
var _escaped := false
var _exit_mix := 0.0
var outside_light: DirectionalLight3D
var _arena := {}               # arena id -> {waves, i}
var ping_from: Hero = null      # who called the other one (F)
var ping_t := 0.0
var _rocks := []               # solid wall rocks: {node, body, box}

# ================================================================== build
## Everything at once (tests). The game itself uses build_steps() behind the loading screen.
func build() -> void:
	for s in build_steps():
		s[1].call()

## The building work in pieces: [what the loading screen says, work].
func build_steps() -> Array:
	return [
		["Digging the tunnels…", _build_path],
		["", _build_rock],
		["Lighting the lanterns…", _build_environment],
		["Setting up the mine…", _build_props],
		["", _build_gates],
		["", _build_shrines],
		["", _build_climbs],
		["Hiding the puzzles…", _build_puzzles],
		["", _build_herbs],
		["", _build_outside],
		["", _build_triggers],
		["", _clear_rocks],
	]

func _build_path() -> void:
	add_to_group("level")
	process_mode = Node.PROCESS_MODE_PAUSABLE
	cave = Cave.new(11)
	var res := _nodes()
	var nodes: Array = res[0]
	var mark_nodes: Dictionary = res[1]
	cave.sample_path(nodes)
	for k in mark_nodes:
		marks[k] = cave.node_start[mark_nodes[k]]

func _nodes() -> Array:
	var nodes := []
	var mark_nodes := {}
	var p := Vector3.ZERO
	var heading := 0.0
	nodes.append({"p": p - Vector3(0, 0, -1.0), "w": 4.0, "h": 4.5, "r": 0.8, "area": 0})
	nodes.append({"p": p, "w": 4.5, "h": 5.0, "r": 0.8, "area": 0})
	for s in SEG:
		heading += deg_to_rad(s[1])
		var dir := Vector3(-sin(heading), 0, -cos(heading))
		p = p + dir * float(s[0]) + Vector3.UP * float(s[2])
		nodes.append({"p": p, "w": float(s[3]), "h": float(s[4]), "r": float(s[5]), "area": int(s[6])})
		if s.size() > 7:
			mark_nodes[s[7]] = nodes.size() - 1
	var last: Dictionary = nodes[nodes.size() - 1]
	var dir2 := Vector3(-sin(heading), 0, -cos(heading))
	nodes.append({"p": (last.p as Vector3) + dir2 * 1.5, "w": 5.4, "h": 6.6, "r": 0.8, "area": 4})   # the mouth opens wide
	return [nodes, mark_nodes]

func S(i: int) -> Dictionary:
	return cave.samples[clampi(i, 0, cave.samples.size() - 1)]

func M(name: String, offset := 0) -> int:
	return clampi(int(marks.get(name, 0)) + offset, 0, cave.samples.size() - 1)

func at(name: String, offset := 0, side := 0.0, up := 0.0) -> Vector3:
	var s := S(M(name, offset))
	return (s.c as Vector3) + (s.s as Vector3) * side + Vector3.UP * up

func yaw_at(i: int) -> float:
	var t: Vector3 = S(i).t
	return atan2(-t.x, -t.z)

func _build_rock() -> void:
	var n := cave.samples.size()
	var start := 0
	while start < n - 1:
		var a: int = S(start).area
		var end := start
		while end < n - 1 and int(S(end + 1).area) == a and end - start < 36:
			end += 1
		end = mini(end + 1, n - 1)
		var mat := Mats.cave(THEMES[a])
		var res := cave.build_mesh(start, end, mat)
		var mi := MeshInstance3D.new()
		mi.mesh = res.mesh
		mi.name = "Rock_%d" % start
		add_child(mi)
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shp := ConcavePolygonShape3D.new()
		shp.set_faces(res.faces)
		shp.backface_collision = true
		cs.shape = shp
		sb.add_child(cs)
		add_child(sb)
		start = end
	var cap1 := MeshInstance3D.new()
	cap1.mesh = cave.end_cap(0, Mats.cave("mine"), true)
	add_child(cap1)
	var csb := StaticBody3D.new()
	var ccs := CollisionShape3D.new()
	var cshp := ConcavePolygonShape3D.new()
	cshp.set_faces(cap1.mesh.get_faces())
	cshp.backface_collision = true
	ccs.shape = cshp
	csb.add_child(ccs)
	add_child(csb)
	# the far end stays open: that is the way out of the mountain

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.34, 0.38, 0.45)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.025, 0.03)
	env.fog_density = 0.02
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.1
	env.adjustment_saturation = 0.78
	we.environment = env
	add_child(we)
	apply_quality()
	Game.settings_changed.connect(apply_quality)

func apply_quality() -> void:
	var q := Game.quality()
	var br: float = Game.settings.brightness
	env.ambient_light_energy = 0.09 * br
	env.tonemap_exposure = 0.95 * br
	env.ssao_enabled = q >= 1
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.6
	env.ssil_enabled = q >= 2
	env.volumetric_fog_enabled = q >= 1
	env.volumetric_fog_density = 0.028
	env.volumetric_fog_albedo = Color(0.62, 0.66, 0.7)
	env.volumetric_fog_length = 40.0
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_ambient_inject = 0.04
	env.ssr_enabled = q >= 2
	env.ssr_max_steps = 48

# ------------------------------------------------------------------ props
func _build_props() -> void:
	var n := cave.samples.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var rock_ids := ["rock_07", "rock_09", "rock_face_01", "rock_face_02"]
	var last_lantern := -100.0
	var last_frame := -100.0
	var rails_from := -1
	var cliffs := []                             # foot of each climbing wall: no beams over the climbers' heads
	for id in ["cliff1", "cliff2"]:
		cliffs.append(S(M(id)).c)
	for i in range(2, n - 2):
		var s := S(i)
		var c: Vector3 = s.c
		var side: Vector3 = s.s
		var t: Vector3 = s.t
		var w: float = s.w
		var a: int = s.area
		var d: float = s.d
		# scattered rocks along the walls
		if rng.randf() < 0.22:
			var sgn := -1.0 if rng.randf() < 0.5 else 1.0
			var rid: String = rock_ids[rng.randi() % rock_ids.size()]
			var rpos: Vector3 = c + side * sgn * (w - rng.randf_range(0.4, 1.0)) + Vector3.UP * -0.05
			var rrot := rng.randf() * TAU
			_wall_rock(rid, rpos, rrot, rng.randf_range(0.6, 1.6), side * sgn)
		# partway up a climb or a drop, and right at a climbing wall, nothing stands on the floor
		var prev: Vector3 = S(i - 1).c
		var steep := absf(c.y - prev.y) > 0.5 * Vector2(c.x - prev.x, c.z - prev.z).length() + 0.05
		var by_cliff := false
		for f in cliffs:
			if Vector2(c.x - f.x, c.z - f.z).length() < 4.5:
				by_cliff = true
		match a:
			0:
				if w < 4.0 and d - last_frame > 4.0 and not by_cliff:
					last_frame = d
					Props.mine_frame(self, c, side, t, w, s.h)
				if d - last_lantern > 9.0:
					last_lantern = d
					var lp: Vector3 = c + side * (w * 0.55) + Vector3.UP * minf(s.h * 0.75, 3.0)
					Props.hanging_lantern(self, lp)
				# the rails run on level ground only: they end before a climb or a drop instead of going
				# straight through the rock
				if w < 4.0 and rails_from < 0 and not steep:
					rails_from = i
				elif (w >= 4.0 or i == n - 3 or steep) and rails_from >= 0:
					var end := i
					if steep:
						end = i - 1
						while end > rails_from and Vector2(prev.x - S(end).c.x, prev.z - S(end).c.z).length() < 1.6:
							end -= 1                  # leave the foot of the wall clear
					if end - rails_from > 4:
						Props.rails(self, S(rails_from).c + Vector3.UP * 0.02, (S(end).c as Vector3) + Vector3.UP * 0.02)
					rails_from = -1
				if rng.randf() < 0.05:
					var id: String = ["wooden_crate_01", "barrel_03", "wooden_bucket_01"][rng.randi() % 3]
					var bp: Vector3 = c + side * (w - 1.0) * (1 if rng.randf() < 0.5 else -1)
					var by := rng.randf() * TAU
					if not steep:                    # never hanging halfway up a climb or a drop
						Props.model(self, id, bp, by, 1.0, true)
			1:
				if rng.randf() < 0.12:
					var wp := cave.wall_point(i, rng.randf_range(15, 165))
					Props.crystal_cluster(self, wp[0], wp[1], Color(0.4, 0.8, 1.0), rng.randi_range(4, 9), rng.randf_range(0.7, 1.4), rng.randf() < 0.5)
				if rng.randf() < 0.05:
					Props.drips(self, c + Vector3.UP * (s.h - 0.6), Vector3(w * 0.6, 0.1, 0.5))
				if rng.randf() < 0.08:
					Props.mushrooms(self, c + side * (w - 0.8) * (1 if rng.randf() < 0.5 else -1))
				if rng.randf() < 0.15:
					var pw := MeshInstance3D.new()
					var pm := PlaneMesh.new()
					pm.size = Vector2(rng.randf_range(1.5, 3.5), rng.randf_range(1.5, 3.5))
					pw.mesh = pm
					pw.material_override = Mats.water()
					add_child(pw)
					pw.global_position = c + side * rng.randf_range(-w * 0.5, w * 0.5) + Vector3.UP * 0.07
					pw.rotation.y = rng.randf() * TAU
			2:
				if rng.randf() < 0.18:
					var bp: Vector3 = c + side * rng.randf_range(-w * 0.7, w * 0.7)
					var bn := rng.randi_range(2, 6)
					if not steep and not by_cliff:
						Props.bones_pile(self, bp, bn)
				if rng.randf() < 0.06:
					var rsgn := 1.0 if rng.randf() < 0.5 else -1.0
					_wall_rock("rock_face_02", c + side * (w - 0.3) * rsgn + Vector3.UP * 0.2, rng.randf() * TAU, 1.2, side * rsgn)
				if d - last_lantern > 14.0:
					last_lantern = d
					Props.fire(self, c + side * (w * 0.6) + Vector3.UP * 0.1, 0.9)
			3:
				if rng.randf() < 0.1:
					var wp := cave.wall_point(i, rng.randf_range(10, 170))
					Props.crystal_cluster(self, wp[0], wp[1], Color(0.55, 0.5, 1.0), rng.randi_range(4, 8), rng.randf_range(0.8, 1.6), rng.randf() < 0.4)
		if i % 24 == 0:
			Props.dust_motes(self, c + Vector3.UP * 1.8, Vector3(w * 0.8, 1.5, 6.0), Color(1.0, 0.9, 0.78, 0.35) if a != 3 else Color(0.7, 0.75, 1.0, 0.5))
	# set pieces
	Props.cart(self, at("tut1", 2, 0.4), yaw_at(M("tut1", 2)))
	Props.fire(self, at("start", 0, -2.5), 1.0)
	Props.bones_pile(self, at("hall1", 0, 3.0), 5)
	# weeper's lake
	var lake := MeshInstance3D.new()
	var lm := PlaneMesh.new()
	lm.size = Vector2(26, 34)
	lake.mesh = lm
	lake.material_override = Mats.water()
	add_child(lake)
	lake.global_position = at("weeper", 0, 0, 0.09)
	lake.rotation.y = yaw_at(M("weeper"))
	Props.light(self, at("weeper", 0, 0, 7.0), Color(0.45, 0.7, 1.0), 2.0, 20.0, true)
	Props.light(self, at("foreman", 0, 0, 6.0), Color(1.0, 0.55, 0.3), 1.6, 18.0, true)
	Props.light(self, at("warden", 0, 0, 8.0), Color(0.55, 0.45, 1.0), 1.4, 22.0, true)
	# the portal
	portal_node = Node3D.new()
	add_child(portal_node)
	portal_node.global_position = floor_at(at("portal", -5, 0, 0.0))
	portal_node.rotation.y = yaw_at(M("portal", -5))
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 2.2
	tm.outer_radius = 2.6
	tm.rings = 48
	ring.mesh = tm
	ring.material_override = Props.stone()
	portal_node.add_child(ring)
	ring.rotation.x = PI * 0.5
	ring.position.y = 2.6
	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 2.25
	dm.bottom_radius = 2.25
	dm.height = 0.02
	disc.mesh = dm
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.albedo_color = Color(0.4, 0.5, 1.0, 0.0)
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	disc.material_override = pmat
	disc.name = "Disc"
	portal_node.add_child(disc)
	disc.rotation.x = PI * 0.5
	disc.position.y = 2.6

## A rock against the tunnel wall. Big ones are solid for heroes, monsters and the camera, so they are first
## pushed back into the wall until the middle of the tunnel is free; pebbles stay as they are (you step over them).
func _wall_rock(id: String, pos: Vector3, rot: float, sc: float, out: Vector3) -> void:
	var n := Props.model(self, id, pos, rot, sc)
	if n == null:
		return
	var pts := Props.hull(id, n)
	if pts.size() < 4:
		return
	var ab := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		ab = ab.expand(p)
	if maxf(ab.size.x, maxf(ab.size.y, ab.size.z)) * sc < 0.6:
		return
	out.y = 0.0
	out = out.normalized()
	var rb := n.global_transform.basis
	var moved := 0.0
	var need := 1.0
	for _pass in 6:
		need = 0.0
		for p in pts:
			var wp: Vector3 = n.global_position + rb * p
			var smp := S(cave.nearest(wp))
			var up: float = wp.y - (smp.c as Vector3).y
			if up < 0.1 or up > 2.4:
				continue                       # under the floor, or above the heroes' heads
			var w: float = smp.w
			var keep := maxf(w * 0.55, w - 2.2)  # no closer to the middle than this
			var sv: Vector3 = smp.s
			var lat: float = (wp - (smp.c as Vector3)).dot(sv) * signf(out.dot(sv))
			need = maxf(need, keep - lat)
		if need <= 0.01 or moved > 8.0:
			break
		n.global_position += out * (need + 0.05)
		moved += need + 0.05
	if need > 0.01:
		n.queue_free()                         # would have to sink deep into the wall: leave it out
		return
	var sb := _solid_hull(n, pts)
	sb.name = "RockBody"
	sb.add_to_group("wall_rocks")
	var box := AABB(n.global_position + rb * pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(n.global_position + rb * p)
	_rocks.append({"node": n, "body": sb, "box": box})

## Takes away rocks that would hide or wall off something the heroes must reach (shrines, notes, herbs,
## levers, climbing roots). Runs once everything is built.
func _clear_rocks() -> void:
	var spots := []
	for it in interactables:
		spots.append([(it as Node3D).global_position, float(it.radius) * 0.6 + 0.4])
	for z in climb_zones:
		spots.append([z.base, 2.0])
		spots.append([z.top, 1.5])
	var keep := []
	for r in _rocks:
		var box: AABB = r.box
		var hit := false
		for sp in spots:
			var grown := box.grow(sp[1])
			if grown.has_point(sp[0] + Vector3.UP * 0.5):
				hit = true
				break
		if hit:
			(r.node as Node).queue_free()
			(r.body as Node).queue_free()
		else:
			keep.append(r)
	_rocks = keep

# ------------------------------------------------------------------ gates & shrines
func _build_gates() -> void:
	var ids := ["gate1", "foreman_door", "gate2", "gate3", "gate4", "weeper_door", "gate5", "gate6", "warden_door", "exit_gate"]
	for ar in ARENAS:
		ids.append(ar + "_in_door")
		ids.append(ar + "_out_door")
	for id in ids:
		var i := M(id)
		var s := S(i)
		var g := Gate.new()
		g.id = id
		add_child(g)
		g.global_position = s.c
		g.rotation.y = yaw_at(i)
		g.build(float(s.w) * 2.0 + 0.6, float(s.h) + 0.3)
		gates[id] = g
		if Game.solved.get(id, false) or id.ends_with("_door"):
			g.open_gate(true)

func _build_shrines() -> void:
	for id in SHRINES:
		var i := M(id, -2)
		var s := S(i)
		var pos: Vector3 = (s.c as Vector3) + (s.s as Vector3) * (float(s.w) - 1.3)
		var root := Node3D.new()
		add_child(root)
		root.global_position = pos
		Props.box(root, Vector3(0.9, 0.9, 0.7), pos + Vector3.UP * 0.45, Props.stone(), Vector3(0, yaw_at(i), 0), true)
		Props.crystal_cluster(root, pos + Vector3.UP * 0.9, Vector3.UP, Color(0.5, 0.9, 1.0), 7, 0.9, false)
		var l := Props.light(root, pos + Vector3.UP * 1.6, Color(0.5, 0.88, 1.0), 2.2, 9.0, true)
		Props.flicker(l, 2.2)
		var it := Interactable.new()
		it.prompt = "Rest at the shrine"
		it.radius = 2.4
		add_child(it)
		it.global_position = pos
		var sid: String = id
		it.on_use = func(_h: Hero): _use_shrine(sid)
		interactables.append(it)

func shrine_spawn(id: String) -> Array:
	var i := M(id, -1)
	var s := S(i)
	return [(s.c as Vector3) + Vector3.UP * 0.3, yaw_at(i)]

func _use_shrine(id: String) -> void:
	Game.checkpoint = id
	Game.area = int(S(M(id)).area)
	dad.heal_full()
	son.heal_full()
	if son.is_down():
		son.revive(1.0)
	Game.herbs = Game.herbs_max()
	Game.save_game()
	Audio.sfx("shrine", 0)
	toast.emit("The shrine remembers you. Game saved.", 3.0)
	get_tree().call_group("ui", "open_shop")

# ------------------------------------------------------------------ climbing
func _build_climbs() -> void:
	for id in ["cliff1", "cliff2"]:
		var i := M(id)
		var z := ClimbZone.new()
		var t: Vector3 = S(i).t
		z.i = i
		z.base = (S(i).c as Vector3) - t * 0.55 + Vector3.UP * 0.05
		var top_i: int = cave.node_start[cave.node_start.find(i) + 1]
		z.top = (S(top_i).c as Vector3) + t * 1.0 + Vector3.UP * 0.1
		z.wall_normal = -t
		climb_zones.append(z)
		# roots and an old stepladder mark the climbable rock: at the foot of the wall, one on each side of
		# the climbing line and never on it, so nobody climbs through them
		var foot: Vector3 = (S(i).c as Vector3) + t * 0.2
		var sd: Vector3 = S(i).s
		_climb_prop("wooden_ladder", foot + sd * 1.6, yaw_at(i) + PI, 1.0, z, sd, 1.4)
		_climb_prop("root_cluster_01", foot - sd * 1.8, yaw_at(i) + 0.4, 0.8, z, -sd, 0.9)
		Props.light(self, z.base + Vector3.UP * 2.0 - t * 0.6, Color(1.0, 0.7, 0.4), 0.8, 6.0, false)

## A prop at the foot of a climbing wall: stood on the floor, slid sideways (along away) until all of it is at
## least gap from the climbing line, where the climbers' bodies go, and made solid so nobody walks through it.
func _climb_prop(id: String, pos: Vector3, yaw: float, sc: float, z, away: Vector3, gap: float) -> void:
	var n := Props.model(self, id, floor_at(pos) - Vector3.UP * 0.05, yaw, sc)
	if n == null:
		return
	var pts := Props.hull(id, n)
	if pts.size() < 4:
		return
	var line: Vector3 = z.base
	for _pass in 4:
		var need := 0.0
		for p in pts:
			need = maxf(need, gap - (n.global_transform * p - line).dot(away))
		if need <= 0.01:
			break
		n.global_position += away * (need + 0.02)
	_solid_hull(n, pts)

## A solid body (heroes, monsters, the camera) the shape of a model's convex hull.
func _solid_hull(n: Node3D, pts: PackedVector3Array) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.name = "PropBody"
	sb.collision_layer = Props.SOLID
	var cs := CollisionShape3D.new()
	var shp := ConvexPolygonShape3D.new()
	var rb := n.global_transform.basis
	var world_pts := PackedVector3Array()
	for p in pts:
		world_pts.append(rb * p)
	shp.points = world_pts
	cs.shape = shp
	sb.add_child(cs)
	add_child(sb)
	sb.global_position = n.global_position
	return sb

func climb_zone_at(pos: Vector3, _fwd: Vector3):
	for z in climb_zones:
		var zb: Vector3 = z.base
		if Vector2(pos.x - zb.x, pos.z - zb.z).length() < 2.6 and absf(pos.y - zb.y) < 1.2:
			return z
	return null

func climb_zone_near(pos: Vector3, r: float):
	for z in climb_zones:
		if (z.base as Vector3).distance_to(pos) < r + 3.0:
			return z
	return null

# ------------------------------------------------------------------ puzzles
func _build_puzzles() -> void:
	_build_lamps()
	_build_boost()
	_build_runes()
	_build_statues()
	_build_notes()

func _build_notes() -> void:
	## the pages left behind (Game.NOTES): close to the cave wall, each with a faint glint
	for n in Game.NOTES:
		var a: Array = n.at
		var i := M(a[0], int(a[1]))
		var side: float = float(a[2]) * (float(S(i).w) - 1.1)
		_note(floor_at(at(a[0], int(a[1]), side)), n.title, n.text)

func _note(pos: Vector3, title: String, text: String) -> void:
	var paper := Props.box(self, Vector3(0.22, 0.01, 0.3), pos + Vector3.UP * 0.02, Mats.plain(Color(0.62, 0.56, 0.44), 0.95), Vector3(0, randf() * TAU, 0))
	var it := Interactable.new()
	it.prompt = "Read: " + title
	it.radius = 1.8
	add_child(it)
	it.global_position = pos
	it.on_use = func(_h: Hero):
		note_opened.emit(title, text)
		if not Game.notes_found.has(title):
			Game.notes_found.append(title)
	interactables.append(it)
	var glint := Props.light(self, pos + Vector3.UP * 0.4, Color(1.0, 0.85, 0.6), 0.5, 2.5, false)
	glint.name = "NoteGlint"

func _build_lamps() -> void:
	# The miners' note tells the order: cart, bones, water.
	var base := M("lamps")
	var spots := [
		{"id": "water", "pos": at("lamps", -6, -4.0), "clue": "water"},
		{"id": "cart", "pos": at("lamps", -2, 4.2), "clue": "cart"},
		{"id": "bones", "pos": at("lamps", 3, -4.6), "clue": "bones"},
	]
	Props.cart(self, (spots[1].pos as Vector3) + Vector3(0.0, 0, 1.4).rotated(Vector3.UP, yaw_at(base)), yaw_at(base) + 1.2)
	Props.bones_pile(self, (spots[2].pos as Vector3) + Vector3(0.8, 0, 0.6), 6)
	var pw := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.6, 2.0)
	pw.mesh = pm
	pw.material_override = Mats.water()
	add_child(pw)
	pw.global_position = (spots[0].pos as Vector3) + Vector3(0.6, 0.06, 0.8)
	for sp in spots:
		var p: Vector3 = sp.pos
		Props.cyl(self, 0.05, 1.5, p + Vector3.UP * 0.75, Props.iron())
		Props.cyl(self, 0.22, 0.12, p + Vector3.UP * 1.52, Props.iron())
		var it := Interactable.new()
		it.prompt = "Light the lamp"
		it.radius = 2.0
		it.who = "dad"
		add_child(it)
		it.global_position = p
		var sid: String = sp.id
		it.on_use = func(_h: Hero): _light_lamp(sid, p, it)
		it.set_meta("lamp_pos", p)
		interactables.append(it)
		if Game.solved.get("gate1", false):
			Props.fire(self, p + Vector3.UP * 1.62, 0.5)
			it.enabled = false

var _lamp_fires := []

func _light_lamp(id: String, p: Vector3, it: Interactable) -> void:
	if Game.solved.get("gate1", false):
		return
	it.enabled = false
	_lamp_order.append(id)
	var f := Props.fire(self, p + Vector3.UP * 1.62, 0.5)
	_lamp_fires.append([f, it])
	Audio.sfx3d("ignite", p + Vector3.UP * 1.5, 0)
	var want := ["cart", "bones", "water"]
	for k in _lamp_order.size():
		if _lamp_order[k] != want[k]:
			# wrong: the flames die and something laughs in the dark
			await get_tree().create_timer(0.8).timeout
			for pair in _lamp_fires:
				var light: OmniLight3D = pair[0]
				for ch in light.get_parent().get_children():
					if ch is GPUParticles3D and ch.global_position.distance_to(light.global_position) < 0.6:
						ch.queue_free()
				light.queue_free()
				(pair[1] as Interactable).enabled = true
			_lamp_fires.clear()
			_lamp_order.clear()
			Audio.sfx3d("whisper", p, 0)
			Game.say("Luka", ["That's not right. The flames went out.", "Wrong order, Dad. Did you read the note?"].pick_random())
			return
	if _lamp_order.size() == 3:
		solve("gate1")
		Game.say("Luka", "The gate! It's opening!")
		Game.set_objective("Go deeper into the mine.")

func _build_boost() -> void:
	var i := M("boost", -3)
	var s := S(i)
	var side: Vector3 = s.s
	var c: Vector3 = s.c
	var w: float = s.w
	var ledge_c := c + side * (w - 0.7) + Vector3.UP * 3.0
	Props.box(self, Vector3(2.0, 0.5, 2.6), ledge_c, Props.stone(), Vector3(0, yaw_at(i), 0), true)
	var lever_p := ledge_c + Vector3.UP * 0.25 + side * 0.4
	Props.cyl(self, 0.03, 2.5, lever_p + Vector3.UP * 1.25, Props.iron())
	var handle := Props.box(self, Vector3(0.08, 0.5, 0.08), lever_p + Vector3.UP * 0.6 - side * 0.2, Props.iron(), Vector3(0, yaw_at(i), 0.6))
	Props.light(self, ledge_c + Vector3.UP * 1.2, Color(1.0, 0.7, 0.4), 0.9, 5.0, false)
	var stand := c + side * (w - 2.3) + Vector3.UP * 0.1
	var boost := Interactable.new()
	boost.prompt = "Boost Luka up"
	boost.who = "dad"
	boost.radius = 2.5
	add_child(boost)
	boost.global_position = stand
	interactables.append(boost)
	var lever := Interactable.new()
	lever.prompt = "Pull the chain"
	lever.who = "son"
	lever.radius = 1.6
	lever.enabled = false
	add_child(lever)
	lever.global_position = lever_p
	interactables.append(lever)
	if Game.solved.get("gate3", false):
		boost.enabled = false
		return
	lever.on_use = func(h: Hero):
		lever.enabled = false
		h.rig.play("interact")
		var tw := create_tween()
		tw.tween_property(handle, "rotation:z", -0.6, 0.4)
		Audio.sfx3d("chain", lever_p, 2)
		solve("gate3")
		Game.say("Luka", "I did it, Dad!")
		Game.set_objective("Find a way through the Weeping Caves.")
		if h.bot:
			await get_tree().create_timer(1.0).timeout
			h.scripted_move([ledge_c + Vector3.UP * 0.3 - side * 0.9, {"p": stand - side * 0.8, "leap": true}], 2.5)
	boost.on_use = func(h: Hero):
		if son.is_down() or son.global_position.distance_to(stand) > 9.0:
			Game.say("Dad", "Luka, come here. I need you.")
			return
		boost.enabled = false
		h.state = "interact"
		h.state_t = 0.0
		h.rotation.y = atan2(-side.x, -side.z)
		h.rig.play("boost", 0.7)
		Game.say("Dad", "Up you go. Grab the chain.")
		var edge := ledge_c - side * 1.0                                 # front edge of the ledge
		var top_y := ledge_c.y + 0.25
		var under := Vector3(edge.x, son.global_position.y, edge.z) - side * 0.45
		son.scripted_move([stand + side * 0.3, under], 2.2, func():
			# standing in his father's hands, then pushed up the rock and over the edge
			son.state = "scripted"
			son.rotation.y = atan2(-side.x, -side.z)
			var from := son.global_position
			var hang := Vector3(under.x, top_y - 1.25, under.z)
			var tw := son.create_tween()
			tw.tween_interval(0.35)
			tw.tween_callback(func(): son.scripted_climb = true)
			tw.tween_method(func(u: float):
				son.global_position = from.lerp(hang, u)
				son.climb_phase = u * 2.5 * PI
				son.climb_moving = 1.0, 0.0, 1.0, 1.1)
			tw.tween_callback(func():
				son.scripted_climb = false
				son.climb_moving = 0.0
				son.rig.play("mantle"))
			tw.tween_property(son, "global_position", Vector3(hang.x, top_y + 0.08, hang.z) + side * 0.3, 0.45)
			tw.tween_property(son, "global_position", ledge_c + Vector3.UP * 0.3 - side * 0.3, 0.35)
			tw.tween_callback(func():
				son.state = "move"
				lever.enabled = true
				if son.bot:
					await get_tree().create_timer(0.6).timeout
					lever.interact(son)
				else:
					toast.emit("Luka: pull the chain (" + Inputs.label(son.player, "interact") + ")", 4.0)))
	Game.set_objective("")

func _build_runes() -> void:
	var specs := [
		{"id": "r1", "pos": at("runes", -6, -5.0), "high": false},
		{"id": "r2", "pos": at("runes", 2, 5.4), "high": false},
	]
	var hi := cave.wall_point(M("runes", -1), 45.0)
	specs.append({"id": "r3", "pos": (hi[0] as Vector3) + (hi[1] as Vector3) * 0.25, "high": true})
	for sp in specs:
		var p: Vector3 = sp.pos
		var root := Node3D.new()
		add_child(root)
		root.global_position = p
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 0.3, 0.32)
		mat.emission_enabled = true
		mat.emission = Color(0.4, 0.85, 1.0)
		mat.emission_energy_multiplier = 0.15
		if not sp.high:
			Props.box(root, Vector3(0.7, 1.7, 0.45), p + Vector3.UP * 0.85, Props.stone(), Vector3(0, randf(), 0), true)
			var glyph := Props.box(root, Vector3(0.36, 0.9, 0.48), p + Vector3.UP * 1.0, mat, Vector3(0, 0, 0))
			glyph.name = "Glyph"
		else:
			var disc := Props.cyl(root, 0.55, 0.25, p, mat, Vector3.ZERO, 16)
			disc.look_at(p + (hi[1] as Vector3), Vector3.UP)
			disc.rotate_object_local(Vector3.RIGHT, PI * 0.5)
			root.add_to_group("shoot_targets")
		root.set_meta("rune", sp.id)
		root.set_meta("mat", mat)
		var rid: String = sp.id
		if sp.high:
			root.set_meta("hit", func(): _light_rune(rid, root))
		else:
			var it := Interactable.new()
			it.prompt = "Touch the rune"
			it.radius = 1.9
			add_child(it)
			it.global_position = p
			it.on_use = func(_h: Hero):
				it.enabled = false
				_light_rune(rid, root)
			interactables.append(it)
		if Game.solved.get("gate4", false):
			mat.emission_energy_multiplier = 3.0

func _light_rune(id: String, root: Node3D) -> void:
	if _rune_lit.has(id) or Game.solved.get("gate4", false):
		return
	_rune_lit[id] = true
	var mat: StandardMaterial3D = root.get_meta("mat")
	var tw := create_tween()
	tw.tween_property(mat, "emission_energy_multiplier", 3.5, 0.6)
	Props.light(self, root.global_position + Vector3.UP * 1.2, Color(0.4, 0.85, 1.0), 1.5, 6.0, false)
	Audio.sfx3d("rune", root.global_position, 2)
	if root.is_in_group("shoot_targets"):
		root.remove_from_group("shoot_targets")
	if _rune_lit.size() == 1:
		start_encounter("enc_runes", [["drip", at("runes", -3, -3.0), "ceiling"], ["drip", at("runes", 0, 3.0), "ceiling"],
			["drip", at("runes", 3, 0.0), "ceiling"]])
		hint_once("high_rune", "The third rune is high on the wall. Ask Luka to hit it with his sling (" + Inputs.label(0, "command") + ").")
	if _rune_lit.size() == 3:
		solve("gate4")
		Game.say("Luka", "All three are glowing! Look, the gate!")
		Game.set_objective("Keep going. Something is crying up ahead.")

func _build_statues() -> void:
	var gate_p: Vector3 = (S(M("gate6")).c as Vector3)
	var offsets := [[-3, -4.5], [1, 4.8], [5, -3.8]]
	var start_rot := [1, 2, 3]
	for k in 3:
		var p := at("statues", offsets[k][0], offsets[k][1])
		var root := Node3D.new()
		add_child(root)
		root.global_position = p
		Props.box(root, Vector3(1.0, 0.4, 1.0), p + Vector3.UP * 0.2, Props.stone(), Vector3.ZERO, true)
		var body := Node3D.new()
		root.add_child(body)
		body.position = Vector3(0, 0.4, 0)
		var to_gate := gate_p - p
		var want := atan2(-to_gate.x, -to_gate.z)
		var steps: int = start_rot[k]
		body.rotation.y = want + steps * PI * 0.5
		Props.box(body, Vector3(0.6, 1.5, 0.5), body.global_position + Vector3.UP * 0.75, Props.stone())
		var head := Props.box(body, Vector3(0.42, 0.5, 0.42), body.global_position + Vector3.UP * 1.75, Props.stone())
		for e in [-0.1, 0.1]:
			var eye := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.04
			sm.height = 0.08
			eye.mesh = sm
			eye.material_override = Mats.glow(Color(1.0, 0.4, 0.2), 3.0)
			body.add_child(eye)
			eye.position = Vector3(e, 1.85, -0.22)
		var nose := MeshInstance3D.new()
		var nb := BoxMesh.new()
		nb.size = Vector3(0.08, 0.14, 0.12)
		nose.mesh = nb
		nose.material_override = Props.stone()
		body.add_child(nose)
		nose.position = Vector3(0, 1.72, -0.25)
		for ch in body.get_children():
			if ch is MeshInstance3D and ch != nose and not (ch.mesh is SphereMesh):
				ch.position = body.to_local(ch.global_position)
		var st := {"body": body, "steps": steps}
		_statues.append(st)
		var it := Interactable.new()
		it.prompt = "Turn the statue"
		it.radius = 2.0
		it.who = "dad"
		add_child(it)
		it.global_position = p
		it.on_use = func(h: Hero):
			if Game.solved.get("gate6", false):
				return
			st.steps = (int(st.steps) + 1) % 4
			Audio.sfx3d("stone_turn", p, 0)
			var tw := create_tween()
			tw.tween_property(body, "rotation:y", body.rotation.y + PI * 0.5, 0.8).set_trans(Tween.TRANS_SINE)
			h.state = "interact"
			h.state_t = 0.0
			_check_statues()
		interactables.append(it)
		if Game.solved.get("gate6", false):
			body.rotation.y = want
			st.steps = 0

func _check_statues() -> void:
	for st in _statues:
		if int(st.steps) != 0:
			return
	solve("gate6")
	Game.say("Luka", "They're all looking at the gate now. It's open!")
	Game.set_objective("Find the Veil Gate.")

func solve(id: String) -> void:
	Game.solved[id] = true
	if gates.has(id):
		gates[id].open_gate()
		for c in cams:
			c.add_shake(0.25)

# ------------------------------------------------------------------ triggers & encounters
func _trigger(mark: String, offset: int, id: String, fn: Callable, rearm := false) -> void:
	triggers.append({"i": M(mark, offset), "id": id, "fn": fn, "fired": false, "rearm": rearm})

func _build_triggers() -> void:
	var tut := Game.tutorial
	if tut:
		_trigger("start", -6, "t_move", func():
			toast.emit("Move: " + _lbl("move") + "     Camera: " + _lbl("look"), 6.0))
		_trigger("tut1", -6, "t_sprint", func():
			toast.emit("Sprint: " + Inputs.label(0, "sprint") + "     Dodge roll: " + Inputs.label(0, "dodge"), 6.0))
		_trigger("tut_combat", -2, "t_attack", func():
			toast.emit("Attack: " + Inputs.label(0, "attack") + "   Heavy: " + Inputs.label(0, "heavy") + "   Block: " + Inputs.label(0, "block") + " (tap just before a hit to parry)", 8.0))
		_trigger("cliff1", -4, "t_climb", func():
			toast.emit("Climb the roots: " + Inputs.label(0, "jump") + " at the wall, then push up", 6.0))
		_trigger("drop1", -3, "t_plunge", func():
			var extra := "  The mace hits hardest from high up!" if Game.weapon == "mace" else ""
			toast.emit("Jump down and press " + Inputs.label(0, "attack") + " in the air for a plunge attack." + extra, 7.0))
		_trigger("hall2", 4, "t_command", func():
			toast.emit("Tell Luka to shoot: " + Inputs.label(0, "command") + "     Lock on: " + Inputs.label(0, "lock_on"), 7.0))
		_trigger("lamps", -6, "t_interact", func():
			toast.emit("Interact: " + Inputs.label(0, "interact") + "     Hint (one per hour): " + Inputs.label(0, "hint"), 6.0))
	_trigger("start", 0, "o_start", func():
		Game.set_objective("Find a way out of the Black Mine.", "Follow the rails deeper into the mine.", at("hall1")))
	_trigger("tut_combat", 0, "enc_hall1", func():
		Game.say("Luka", "Dad... something's moving.")
		start_encounter("enc_hall1", [["ghoul", at("hall1", -4, -2.0), "idle"], ["ghoul", at("hall1", 2, 2.5), "idle"]]), true)
	_trigger("cliff1", -2, "o_cliff", func():
		Game.set_objective("Climb the rock wall.", "Look for the roots and the old ladder. Press jump next to the wall.", climb_zones[0].base))
	_trigger("drop1", -5, "enc_hall2", func():
		Game.say(Game.hero_info().name, "Down there. Stay behind me, Luka.")
		start_encounter("enc_hall2", [["ghoul", at("hall2", -6, -2.0), "idle"], ["ghoul", at("hall2", -2, 3.0), "idle"],
			["digger", at("hall2", 2, 0.0), "idle"], ["ghoul", at("hall2", 6, -3.0), "idle"]]), true)
	_trigger("lamps", -8, "o_lamps", func():
		Game.set_objective("Open the gate.", "The miner's note says: cart, then bones, then water.", at("lamps"))
		Game.say("Luka", "Three old lamps. Maybe we have to light them."))
	_trigger("shrine1", 4, "enc_tunnel", func():
		start_encounter("enc_tunnel", [["digger", at("foreman_door", -6, -1.0), "ground"], ["digger", at("foreman_door", -3, 1.0), "ground"]]), true)
	_trigger("foreman_door", 4, "boss_foreman", func(): start_boss("foreman", "foreman_door", "gate2"), true)
	_trigger("gate2", 2, "area1", func(): _enter_area(1))
	_trigger("weep1", -6, "enc_weep1", func():
		start_encounter("enc_weep1", [["drip", at("weep1", -2, -2.0), "ceiling"], ["drip", at("weep1", 0, 2.0), "ceiling"],
			["drip", at("weep1", 3, 0.0), "ceiling"], ["ghoul", at("weep1", 6, 0.0), "ground"], ["spitter", at("weep1", 9, 2.5), "ground"]]), true)
	_trigger("boost", -10, "o_boost", func():
		Game.set_objective("Get past the gate.", "There is a chain on the high ledge. Boost Luka up to it.", at("boost", -3))
		Game.say("Luka", "Dad, there's a chain up there! Lift me up!"))
	_trigger("runes", -6, "o_runes", func():
		Game.set_objective("Wake the three runes.", "Two runes stand on the floor. The third is high on the wall: Luka's sling can reach it.", at("runes")))
	_trigger("weeper_door", 4, "boss_weeper", func(): start_boss("weeper", "weeper_door", "gate5"), true)
	_trigger("gate5", 2, "area2", func(): _enter_area(2))
	_trigger("bone1", -6, "enc_bone1", func():
		start_encounter("enc_bone1", [["crawler", at("bone1", -2, -3.0), "ground"], ["crawler", at("bone1", 2, 3.0), "ground"],
			["crawler", at("bone1", 5, 0.0), "ceiling"], ["spitter", at("bone1", 8, -2.5), "ground"]]), true)
	_trigger("cliff2", -2, "o_cliff2", func():
		Game.set_objective("Climb up.", "Climb the roots at the rock wall.", climb_zones[1].base))
	_trigger("drop2", -4, "enc_statues", func():
		start_encounter("enc_statues", [["crawler", at("statues", -4, -3.0), "idle"], ["ghoul", at("statues", 0, 2.0), "idle"],
			["crawler", at("statues", 4, 3.0), "idle"], ["ghoul", at("statues", 6, -2.0), "idle"], ["spitter", at("statues", 9, 2.0), "idle"]]), true)
	_trigger("statues", -4, "o_statues", func():
		Game.set_objective("Open the bone gate.", "Turn every statue until all of them look at the gate.", at("statues"))
		Game.unlock_story("hollow")
		Game.say("Luka", "Dad, the statues. They should all look the same way. Toward the gate."))
	_trigger("shrine3", 2, "area3", func(): _enter_area(3))
	_trigger("veil1", -6, "enc_veil1", func():
		start_encounter("enc_veil1", [["shade", at("veil1", -2, -2.0), "ceiling"], ["shade", at("veil1", 2, 2.0), "ceiling"],
			["ghoul", at("veil1", 4, 0.0), "ground"], ["shade", at("veil1", 6, 0.0), "ceiling"]]), true)
	var waves := {
		"pit": [[["ghoul", -4, -3.0], ["ghoul", 4, 3.0], ["digger", 0, 0.0]],
			[["ghoul", -6, 2.0], ["ghoul", 0, -4.0], ["digger", 5, 3.0], ["digger", 6, -3.0]],
			[["ghoul", -5, -3.0], ["ghoul", -2, 4.0], ["ghoul", 3, -2.0], ["digger", 6, 0.0], ["digger", 7, 3.0]]],
		"flood": [[["drip", -4, -3.0], ["drip", 0, 3.0], ["drip", 4, -2.0], ["drip", 6, 2.0]],
			[["ghoul", -5, 0.0], ["ghoul", 4, 3.0], ["drip", 0, -4.0], ["drip", 2, 4.0], ["drip", 6, 0.0], ["spitter", 8, -4.0]],
			[["crawler", -4, 3.0], ["crawler", 5, -3.0], ["ghoul", 0, 0.0], ["ghoul", 6, 3.0]]],
		"ossuary": [[["crawler", -4, -3.0], ["crawler", 2, 4.0], ["crawler", 6, -2.0]],
			[["ghoul", -5, 3.0], ["ghoul", 0, -4.0], ["ghoul", 5, 2.0], ["crawler", 3, 0.0], ["crawler", 7, -3.0], ["spitter", 8, 4.0]],
			[["crawler", -6, 0.0], ["crawler", -2, 4.0], ["crawler", 2, -4.0], ["crawler", 6, 3.0], ["ghoul", 0, 0.0]]],
		"veil_trial": [[["shade", -4, -3.0], ["shade", 2, 3.0], ["shade", 6, -2.0]],
			[["ghoul", -5, 0.0], ["ghoul", 0, 4.0], ["ghoul", 5, -3.0], ["shade", 2, -1.0], ["shade", 7, 2.0], ["spitter", 8, -4.0], ["spitter", -7, 4.0]],
			[["shade", -6, 3.0], ["shade", -2, -4.0], ["shade", 3, 4.0], ["crawler", 5, -2.0], ["crawler", 7, 2.0], ["ghoul", 0, 0.0]]],
	}
	for ar in ARENAS:
		var aid: String = ar
		var wl: Array = waves[ar]
		_trigger(aid, -7, aid, func(): start_arena(aid, wl), true)
	_trigger("warden_door", 4, "boss_warden", func(): start_boss("warden", "warden_door", "exit_gate"), true)
	_trigger("exit_gate", 2, "area4", func(): _enter_area(4))
	_trigger("exit_tunnel", 0, "exit_air", func():
		Game.say("Luka", "I can feel cold air, Dad! Fresh air!"))

func _lbl(what: String) -> String:
	if Inputs.is_pad(0):
		return "Left stick" if what == "move" else "Right stick"
	return "W A S D" if what == "move" else "Mouse"

func start_encounter(id: String, spawns: Array) -> void:
	if Game.solved.get(id, false) or encounters.has(id):
		return
	var list := []
	for sp in spawns:
		var m := spawn_monster(sp[0], sp[1], sp[2])
		list.append(m)
	encounters[id] = {"monsters": list}
	Audio.music("fight", 1.0)

func spawn_monster(type: String, pos: Vector3, mode: String) -> Monster:
	var m := Monster.new()
	add_child(m)
	m.setup(type, self)
	m.global_position = floor_at(pos)
	m.home = m.global_position
	m.rotation.y = randf() * TAU
	m.died.connect(_on_monster_died)
	if mode == "ground":
		m.emerge(false)
	elif mode == "ceiling":
		m.emerge(true)
	elif mode == "alert":
		m.state = "chase"
	return m

func _on_monster_died(m: Monster) -> void:
	Game.count("kills")
	for id in encounters.keys():
		var e: Dictionary = encounters[id]
		if e.monsters.has(m):
			var all_dead := true
			for o in e.monsters:
				if is_instance_valid(o) and o.alive():
					all_dead = false
			if all_dead:
				Game.solved[id] = true
				encounters.erase(id)
				var cut := String(id).find("_wave")
				if cut > 0 and _arena.has(String(id).substr(0, cut)):
					_next_wave(String(id).substr(0, cut))
					return
				if boss == null:
					Audio.music(MUSIC[maxi(area, 0)], 3.0)
				if randf() < 0.6:
					son_after_fight_line()

func start_boss(type: String, door: String, exit_gate: String) -> void:
	if Game.solved.get("boss_" + type, false) or boss != null:
		return
	if gates.has(door):
		gates[door].close_gate()
	var center_mark: String = type
	var c := at(center_mark)
	boss = Boss.new()
	add_child(boss)
	boss.setup_boss(type, self, c, float(S(M(center_mark)).w) - 1.0)
	boss.global_position = floor_at(at(center_mark, 4))
	boss.rotation.y = yaw_at(M(center_mark)) + PI
	boss.set_meta("exit", exit_gate)
	boss.set_meta("door", door)
	boss_id = type
	boss.state = "custom"
	boss.rig.play("scream")
	Audio.music("boss", 0.5)
	Audio.sfx3d(type + "_alert", boss.global_position + Vector3.UP * 2.0, 6, 1.0, 80)
	boss_started.emit(boss)
	for cm in cams:
		cm.add_shake(0.6)
	var intro := {"foreman": ["Luka", "Dad... he's huge. He's still holding his pickaxe."],
		"weeper": ["Luka", "Dad, she's crying... why is she crying?"],
		"warden": ["Luka", "That's him. The man the portal took first."]}
	Game.say(intro[type][0], intro[type][1])
	await get_tree().create_timer(2.2).timeout
	if is_instance_valid(boss):
		boss.state = "chase"

func boss_summon(b: Boss, type: String, n: int) -> void:
	for k in n:
		var ang := TAU * k / n + randf() * 0.5
		var p := b.arena_center + Vector3(cos(ang), 0, sin(ang)) * b.arena_radius * 0.7
		var mode := "ceiling" if type in ["drip", "shade"] else "ground"
		var m := spawn_monster(type, p, mode)
		m.aggro_range = 60.0
		var key := "boss_minions"
		if not encounters.has(key):
			encounters[key] = {"monsters": []}
		encounters[key].monsters.append(m)

func boss_defeated(b: Boss) -> void:
	var type := b.boss_type
	Game.solved["boss_" + type] = true
	Game.unlock_story(type)
	var exit_gate: String = b.get_meta("exit", "")
	var door: String = b.get_meta("door", "")
	boss = null
	boss_ended.emit()
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Monster and e.alive() and e.global_position.distance_to(b.global_position) < 40.0:
			e.take_hit(9999.0, dad, e.global_position, true, true)
	encounters.erase("boss_minions")
	Audio.music("calm", 3.0)
	await get_tree().create_timer(2.5).timeout
	if door != "" and gates.has(door):
		gates[door].open_gate()
	if exit_gate != "":
		solve(exit_gate)
	match type:
		"foreman":
			play_story("foreman")
			Game.set_objective("Go through the gate into the Weeping Caves.")
		"weeper":
			play_story("weeper")
			Game.set_objective("Go on into the Bone Hollow.")
		"warden":
			Game.checkpoint = "portal"
			Game.save_game()
			_close_portal()
			play_story("warden")
			Game.set_objective("Escape the cave!", "The mountain is collapsing. Follow the cold air past the portal. Don't stop.", at("cave_mouth"))
			while in_story():
				await get_tree().process_frame
			Game.say("Luka", "Dad, the whole cave is shaking! It's falling apart!")
			await get_tree().create_timer(2.6).timeout
			Game.say(Game.hero_info().name, "Run, Luka! Don't look back. Follow the cold air!")
			start_collapse()

func _enter_area(a: int) -> void:
	if a == area:
		return
	area = a
	Game.area = a
	if encounters.is_empty() and boss == null:
		Audio.music(MUSIC[a], 3.0)
	toast.emit(tr(Game.AREAS[a]).to_upper(), 4.0)

func _finish_game() -> void:
	Game.solved["finished"] = true
	Game.unlock_story("ending")
	Game.save_game()
	fade.emit(true)
	await get_tree().create_timer(1.5).timeout
	play_story("ending", true)

# ------------------------------------------------------------------ story
func play_story(id: String, ending := false) -> void:
	var st := Game.story(id)
	if st.is_empty():
		return
	Game.unlock_story(id)
	if not Game.watch_story and not ending:
		return
	_story = st.lines.duplicate()
	_story_id = id
	_story_t = 0.0
	set_meta("story_ending", ending)
	for h in [dad, son]:
		if h.state == "move":
			h.state = "cutscene"
			h.velocity = Vector3.ZERO
	story_started.emit(id)
	_next_story_line()

func _next_story_line() -> void:
	Audio.stop_voice()
	if _story.is_empty():
		_end_story()
		return
	var line: Array = _story.pop_front()
	var who: String = line[0]
	var text: String = line[1]
	_story_t = clampf(1.5 + text.length() * 0.06, 3.0, 8.0)
	story_line.emit(who, text)
	Audio.speak(who, text)
	_story_t = maxf(_story_t, Audio.voice_length() + 0.6)

func skip_story() -> void:
	_story.clear()
	_next_story_line()

func _end_story() -> void:
	_story_id = ""
	for h in [dad, son]:
		if h.state == "cutscene":
			h.state = "move"
	story_ended.emit()
	if get_meta("story_ending", false):
		set_meta("story_ending", false)
		finished.emit()

func in_story() -> bool:
	return _story_id != ""

# ================================================================== runtime
func _physics_process(delta: float) -> void:
	if dad == null:
		return
	if in_story():
		_story_t -= delta
		var skip := Inputs.just_pressed(0, "jump") or Inputs.just_pressed(0, "attack") or (Game.coop and Inputs.just_pressed(1, "jump"))
		if _story_t <= 0.0 or skip:
			if Inputs.just_pressed(0, "interact"):
				skip_story()
			else:
				_next_story_line()
	var i := cave.nearest(dad.global_position)
	if absi(i - progress_i) < 60:
		progress_i = maxi(progress_i, i)
	for t in triggers:
		if not t.fired and progress_i >= int(t.i):
			t.fired = true
			(t.fn as Callable).call()
	_update_stones(delta)
	_update_globs(delta)
	_update_coins(delta)
	_check_defeat(delta)
	_son_lines_t -= delta
	for h in heroes():
		_contain(h)
	ping_t = maxf(0.0, ping_t - delta)
	_update_exit(delta)

func _check_defeat(delta: float) -> void:
	if _respawning:
		return
	var dad_down := dad.is_down()
	var son_down := son.is_down()
	_down_t = _down_t + delta if dad_down else 0.0
	if (dad_down and son_down) or _down_t > 16.0:
		respawn()

func respawn() -> void:
	_respawning = true
	Game.count("falls")
	fade.emit(true)
	Audio.sfx("death_sting", 0)
	await get_tree().create_timer(1.6).timeout
	# reset the fight that was going on
	for id in encounters.keys():
		for m in encounters[id].monsters:
			if is_instance_valid(m):
				m.queue_free()
	encounters.clear()
	if is_instance_valid(boss):
		var door: String = boss.get_meta("door", "")
		if gates.has(door):
			gates[door].open_gate(true)
		boss.queue_free()
		boss = null
		boss_ended.emit()
	for aid in _arena.keys():
		for d in [aid + "_in_door", aid + "_out_door"]:
			if gates.has(d):
				gates[d].open_gate(true)
		for k in 6:
			Game.solved.erase(aid + "_wave%d" % k)
	_arena.clear()
	for t in triggers:
		if t.rearm and not Game.solved.get(t.id, false):
			t.fired = false
	var sp := shrine_spawn(Game.checkpoint)
	progress_i = M(Game.checkpoint, -2)
	for t in triggers:
		if int(t.i) < progress_i and not t.rearm:
			t.fired = true
	place_heroes(sp[0], sp[1])
	dad.revive(1.0)
	son.revive(1.0)
	dad.heal_full()
	son.heal_full()
	_down_t = 0.0
	Audio.music(MUSIC[maxi(area, 0)], 2.0)
	fade.emit(false)
	_respawning = false
	Game.say("Luka", ["We're back at the shrine... Let's try again, Dad.", "I'm scared, Dad. But I'm with you."].pick_random())

func place_heroes(pos: Vector3, yaw: float) -> void:
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var side := fwd.cross(Vector3.UP)
	dad.global_position = pos
	dad.rotation.y = yaw
	dad.velocity = Vector3.ZERO
	son.global_position = pos - fwd * 1.5 + side * 0.8
	son.rotation.y = yaw
	son.velocity = Vector3.ZERO
	for h in [dad, son]:
		h.safe_pos = h.global_position
		if h.state in ["climb", "scripted"]:
			h.state = "move"
	if son.bot_brain:
		son.bot_brain.reset()
	for c in cams:
		c.snap_behind()

func start_at_checkpoint() -> void:
	var cp := Game.checkpoint
	var sp := shrine_spawn(cp)
	progress_i = M(cp, -2)
	for t in triggers:
		if int(t.i) < progress_i:
			t.fired = true
			if String(t.id).begins_with("o_"):
				t.fired = false     # re-run objective triggers so the HUD has text
	area = int(S(progress_i).area)
	place_heroes(sp[0], sp[1])
	Audio.music(MUSIC[area], 2.0)
	if Game.solved.get("boss_warden", false) and not Game.solved.get("finished", false):
		_close_portal(true)
		Game.set_objective("Escape the cave!", "The mountain is collapsing. Follow the cold air past the portal.", at("cave_mouth"))
		start_collapse()
	if cp == "start" and Game.watch_story:
		play_story("intro")
	if cp == "start" and Game.ng > 0:
		toast.emit(tr("NEW GAME+ %d") % Game.ng + "   ·   " + tr("The Veil remembers you. The monsters are stronger."), 6.0)

# ------------------------------------------------------------------ queries used by actors
func heroes() -> Array:
	return [dad, son]

func enemies() -> Array:
	return get_tree().get_nodes_in_group("enemies")

func nearest_enemy(pos: Vector3, r: float):
	var best = null
	var bd := r
	for e in enemies():
		if not e.alive():
			continue
		var d: float = e.global_position.distance_to(pos)
		if d < bd:
			bd = d
			best = e
	return best

func kill_y(pos: Vector3) -> float:
	return float(S(cave.nearest(pos)).c.y) - 7.0

func floor_at(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.5, p - Vector3.UP * 6.0, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r.is_empty():
		return p
	return r.position + Vector3.UP * 0.05

func clamp_to_floor(p: Vector3, center: Vector3, radius: float) -> Vector3:
	var d := p - center
	d.y = 0
	if d.length() > radius * 0.8:
		d = d.normalized() * radius * 0.8
	return floor_at(center + d)

func path_waypoint(from: Vector3, to: Vector3) -> Vector3:
	var a := cave.nearest(from)
	var b := cave.nearest(to)
	if absi(a - b) <= 2:
		return to
	var q := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.6, to + Vector3.UP * 0.6, 1)
	if get_world_3d().direct_space_state.intersect_ray(q).is_empty() and absi(a - b) < 14:
		return to
	var k := a + (5 if b > a else -5)
	if (b > a and k > b) or (b < a and k < b):
		k = b
	return S(k).c

func path_point_behind(pos: Vector3, dist: float) -> Vector3:
	var i := cave.nearest(pos)
	var k := maxi(0, i - int(dist / cave.step))
	return floor_at(S(k).c)

func interactable_near(h: Hero):
	var best = null
	var bd := 99.0
	for it in interactables:
		if not is_instance_valid(it) or not it.usable_by(h):
			continue
		var d: Vector3 = (it.global_position - h.global_position)
		var flat := Vector2(d.x, d.z).length()
		if flat < it.radius and absf(d.y) < 2.5 and flat < bd:
			bd = flat
			best = it
	return best

func shoot_target_near(pos: Vector3, fwd: Vector3):
	var best = null
	var bd := 30.0
	for t in get_tree().get_nodes_in_group("shoot_targets"):
		var to: Vector3 = t.global_position - pos
		var flat := Vector3(to.x, 0, to.z)
		if to.length() < bd and (flat.length() < 0.5 or fwd.angle_to(flat.normalized()) < deg_to_rad(60)):
			bd = to.length()
			best = t
	return best

func hint_once(id: String, text: String) -> void:
	if _hints.has(id) or not Game.settings.hints:
		return
	_hints[id] = true
	toast.emit(text, 7.0)

func son_idle_line() -> void:
	if in_story() or _son_lines_t > 0.0:
		return
	_son_lines_t = 45.0
	var lines := [
		["Dad, do you think Mom knows where we are?", "Stay close, Luka. I'm right here."],
		["I keep hearing whispers. They say my name.", "Don't listen to them. Listen to me."],
		["It's so cold down here.", "We'll be home soon. I promise."],
		["Dad... are we going to die here?", "No. Not while I'm breathing."],
		["Something touched my shoulder. There was nobody there.", "Keep your sling ready, son."],
	]
	var l: Array = lines.pick_random()
	Game.say("Luka", l[0])
	var who := dad.hero_name()
	get_tree().create_timer(3.5).timeout.connect(func(): Game.say(who, l[1]))

func ping(from: Hero) -> void:
	ping_from = from
	ping_t = 6.0

func son_after_fight_line() -> void:
	Game.say("Luka", ["Is it dead? Is it really dead?", "You got it, Dad!", "I hit it! Did you see? I hit it!", "Dad, are you hurt?"].pick_random())

# ------------------------------------------------------------------ effects
func hitstop(t: float) -> void:
	if _hitstop:
		return
	_hitstop = true
	Engine.time_scale = 0.06
	await get_tree().create_timer(t, true, false, true).timeout
	Engine.time_scale = 1.0
	_hitstop = false

func _burst(pos: Vector3, color: Color, amount: int, speed: float, size: float, gravity: float, life: float, additive := false) -> void:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 75.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -gravity, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.damping_min = 1.0
	pm.damping_max = 3.0
	var grad := GradientTexture1D.new()
	var g := Gradient.new()
	g.set_color(0, color)
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	grad.gradient = g
	pm.color_ramp = grad
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if additive else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = Props.soft_dot()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	p.draw_pass_1 = q
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(life + 0.5).timeout.connect(p.queue_free)

func spawn_blood(pos: Vector3, ghost := false) -> void:
	if ghost:
		_burst(pos, Color(0.5, 0.75, 1.0, 0.8), 18, 2.0, 0.08, -0.5, 0.9, true)
	else:
		_burst(pos, Color(0.22, 0.02, 0.015, 1.0), 26, 3.6, 0.045, 9.0, 0.7)

func spawn_dust(pos: Vector3, s := 1.0) -> void:
	_burst(pos + Vector3.UP * 0.1, Color(0.32, 0.29, 0.25, 0.55), int(24 * s), 2.2 * s, 0.35 * s, 0.4, 1.4)

func float_number(_pos: Vector3, _dmg: float) -> void:
	pass   # no floating numbers: it would break the mood

func shockwave(pos: Vector3, r: float, dmg: float, from: Node3D) -> void:
	spawn_dust(pos, 2.2)
	Audio.sfx3d("slam", pos, 6, 0.8, 60)
	for c in cams:
		c.add_shake(0.7)
	for h in heroes():
		var d: float = h.global_position.distance_to(pos)
		if d < r and h.is_on_floor():
			h.take_damage(dmg * (1.0 - d / r * 0.5), from, 7.0)

func slam_ring(pos: Vector3) -> void:
	## the father's charged ground slam: dust, a ring of light on the floor and a heavy thud
	spawn_dust(pos, 2.0)
	Audio.sfx3d("slam", pos, 4, 0.9, 50)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	ring.mesh = tm
	ring.material_override = Mats.glow(Color(1.0, 0.7, 0.35), 3.0)
	add_child(ring)
	ring.global_position = pos + Vector3.UP * 0.1
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3(4.2, 1, 4.2), 0.35).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ring.queue_free)

# ------------------------------------------------------------------ the spitters' acid
var _globs := []

func spawn_glob(from: Vector3, target: Node3D, owner_: Node3D, dmg: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.26
	mi.mesh = sm
	mi.material_override = Mats.glow(Color(0.5, 1.0, 0.25), 3.0)
	add_child(mi)
	mi.global_position = from
	var l := OmniLight3D.new()
	l.light_color = Color(0.5, 1.0, 0.3)
	l.light_energy = 0.9
	l.omni_range = 3.0
	mi.add_child(l)
	# a lobbed arc that leads the target a little: you can see it coming and dodge
	var aim := target.global_position + Vector3.UP * 0.9
	var flight := clampf(from.distance_to(aim) / 13.0, 0.35, 1.3)
	if target is CharacterBody3D:
		var v: Vector3 = (target as CharacterBody3D).velocity
		aim += Vector3(v.x, 0, v.z) * flight * 0.5
	var vel := (aim - from) / flight + Vector3.UP * 0.5 * 9.0 * flight
	_globs.append({"node": mi, "vel": vel, "owner": owner_, "dmg": dmg, "t": 0.0})
	Audio.sfx3d("drip_attack", from, 0, 0.7)

func _update_globs(delta: float) -> void:
	for g in _globs.duplicate():
		var n: Node3D = g.node
		g.t += delta
		var v: Vector3 = g.vel
		v.y -= 9.0 * delta
		g.vel = v
		var from := n.global_position
		var to := from + v * delta
		var hit := false
		for h in heroes():
			if h.is_down():
				continue
			var c: Vector3 = h.global_position + Vector3.UP * (0.7 if h.is_son else 0.9)
			if Geometry3D.get_closest_point_to_segment(c, from, to).distance_to(c) < 0.6:
				h.take_damage(g.dmg, g.owner if is_instance_valid(g.owner) else null, 1.5)
				hit = true
				break
		if not hit:
			var q := PhysicsRayQueryParameters3D.create(from, to, 1)
			hit = not get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		n.global_position = to
		if hit or g.t > 3.0:
			_burst(to, Color(0.45, 0.95, 0.25, 0.9), 16, 2.5, 0.07, 6.0, 0.6, true)
			Audio.sfx3d("drip_hurt", to, -6, 0.6)
			n.queue_free()
			_globs.erase(g)

func rockfall(center: Vector3, radius: float, n: int) -> void:
	for k in n:
		var target := center + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(0.0, radius * 0.85)
		if k < 2:
			target = heroes()[k].global_position
		target = floor_at(target)
		var mark := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.2
		cm.bottom_radius = 1.2
		cm.height = 0.01
		mark.mesh = cm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0, 0, 0, 0.55)
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mark.material_override = mm
		add_child(mark)
		mark.global_position = target + Vector3.UP * 0.03
		var rock := Props.model(self, ["rock_07", "rock_09"][k % 2], target + Vector3.UP * 9.0, randf() * TAU, randf_range(0.7, 1.1))
		var delay := 0.6 + k * 0.18
		var tw := create_tween()
		tw.tween_interval(delay)
		if rock:
			tw.tween_property(rock, "global_position", target, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			mark.queue_free()
			spawn_dust(target, 1.2)
			Audio.sfx3d("rock_impact", target, 2)
			for h in heroes():
				if h.global_position.distance_to(target) < 1.5:
					h.take_damage(14.0, null, 0.0))
		if rock:
			tw.tween_interval(6.0)
			tw.tween_property(rock, "global_position", target - Vector3.UP * 1.5, 2.0)
			tw.tween_callback(rock.queue_free)

func veil_pulse(pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	ring.mesh = tm
	ring.material_override = Mats.glow(Color(0.5, 0.6, 1.0), 4.0)
	add_child(ring)
	ring.global_position = pos + Vector3.UP * 0.3
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3(8, 1, 8), 0.8)
	tw.tween_callback(func():
		for h in heroes():
			var d: float = h.global_position.distance_to(pos)
			if d < 8.0 and d > 2.0 and h.is_on_floor():
				h.take_damage(16.0, null, 0.0)
		ring.queue_free())

# ------------------------------------------------------------------ stones & coins
func spawn_stone(from: Vector3, aim: Vector3, owner_: Hero, dmg: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	mi.mesh = sm
	var fire := owner_ != null and owner_.is_son and Game.has_skill("fire_stones")
	var col := Color(1.0, 0.55, 0.2) if fire else Color(0.55, 0.9, 1.0)
	mi.material_override = Mats.glow(col, 4.0)
	add_child(mi)
	mi.global_position = from
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.8
	l.omni_range = 3.0
	mi.add_child(l)
	var dir := (aim - from).normalized()
	_stones.append({"node": mi, "vel": dir * 30.0, "owner": owner_, "dmg": dmg, "t": 0.0, "fire": fire})

func _update_stones(delta: float) -> void:
	for s in _stones.duplicate():
		var n: Node3D = s.node
		s.t += delta
		var v: Vector3 = s.vel
		v.y -= 2.0 * delta
		s.vel = v
		var from := n.global_position
		var to := from + v * delta
		var done := false
		for e in enemies():
			if not e.alive():
				continue
			var c: Vector3 = e.global_position + Vector3.UP * e.aim_height()
			if Geometry3D.get_closest_point_to_segment(c, from, to).distance_to(c) < e.radius + 0.3:
				e.take_hit(s.dmg, s.owner, to, false, true)
				if s.fire and e.alive() and e.has_method("ignite"):
					e.ignite(s.owner, 5.0 * Game.son_damage_mult())
				done = true
				break
		if not done:
			for t in get_tree().get_nodes_in_group("shoot_targets"):
				var c: Vector3 = t.global_position
				if Geometry3D.get_closest_point_to_segment(c, from, to).distance_to(c) < 0.9:
					var cb: Callable = t.get_meta("hit")
					cb.call()
					done = true
					break
		if not done:
			var q := PhysicsRayQueryParameters3D.create(from, to, 1)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				done = true
				Audio.sfx3d("stone_hit", to, -6)
		n.global_position = to
		if done or s.t > 2.0:
			n.queue_free()
			_stones.erase(s)

func drop_coins(pos: Vector3, n: int) -> void:
	var mat := Mats.plain(Color(0.85, 0.62, 0.25), 0.3, 1.0, Color(0.9, 0.6, 0.2), 0.4)
	for k in n:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.06
		cm.height = 0.012
		cm.radial_segments = 12
		mi.mesh = cm
		mi.material_override = mat
		add_child(mi)
		mi.global_position = pos + Vector3.UP * 0.8
		var vel := Vector3(randf_range(-2, 2), randf_range(3, 5), randf_range(-2, 2))
		_coins.append({"node": mi, "vel": vel, "t": 0.0})

func _update_coins(delta: float) -> void:
	for c in _coins.duplicate():
		var n: Node3D = c.node
		c.t += delta
		var v: Vector3 = c.vel
		var target: Hero = null
		var bd := 4.5
		for h in heroes():
			var d: float = (h.global_position + Vector3.UP * 0.9).distance_to(n.global_position)
			if d < bd and not h.is_down():
				bd = d
				target = h
		if target and c.t > 0.6:
			v = v.lerp((target.global_position + Vector3.UP * 0.9 - n.global_position).normalized() * 9.0, 1.0 - exp(-8.0 * delta))
		else:
			v.y -= 12.0 * delta
			var fy := floor_at(n.global_position).y
			if n.global_position.y + v.y * delta < fy + 0.02:
				v = Vector3(v.x * 0.5, absf(v.y) * 0.3, v.z * 0.5)
		c.vel = v
		n.global_position += v * delta
		n.rotate_y(delta * 6.0)
		if target and bd < 0.7:
			Game.add_coins(1)
			Audio.sfx("coin", -10, randf_range(0.95, 1.1))
			n.queue_free()
			_coins.erase(c)
		elif c.t > 25.0:
			n.queue_free()
			_coins.erase(c)

func hint_marker(target: Vector3) -> void:
	var p := floor_at(target)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.25
	cm.height = 6.0
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.95, 0.7, 0.3, 0.25)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mi.material_override = m
	add_child(mi)
	mi.global_position = p + Vector3.UP * 3.0
	var l := Props.light(self, p + Vector3.UP * 1.0, Color(0.95, 0.7, 0.3), 1.5, 6.0, false)
	var tw := create_tween()
	tw.tween_interval(18.0)
	tw.tween_property(m, "albedo_color:a", 0.0, 2.0)
	tw.tween_callback(func():
		mi.queue_free()
		l.queue_free())


# ------------------------------------------------------------------ solid rock
func _contain(h: Hero) -> void:
	## Safety net under the collision: nobody ever ends up inside or behind the rock.
	## If a body gets outside the cave shell (or on top of the vault) it is put back where it last stood.
	if h.state in ["scripted", "carried"] or _escaped:
		return
	var i := cave.nearest(h.global_position)
	var s := S(i)
	var d := h.global_position - (s.c as Vector3)
	var along := d.dot(s.t)
	if i >= cave.samples.size() - 1 and along > -0.5:
		return                                   # stepping out of the cave mouth
	var w: float = s.w
	var hh: float = s.h
	var margin := 0.4 + 0.1 * minf(w, hh) * float(s.r)
	var lat := d.dot(s.s)
	var e := pow(lat / (w + margin), 2.0) + pow(maxf(d.y, 0.0) / (hh + margin), 2.0)
	if e > 1.0 or (i == 0 and along < -0.8):
		var back: Vector3 = h.safe_pos if h.safe_pos != Vector3.ZERO else floor_at(s.c)
		h.global_position = back + Vector3.UP * 0.2
		h.velocity = Vector3.ZERO
		if h.state == "climb":
			h.state = "move"

func climb_route(z, radius: float) -> PackedVector3Array:
	## Points from the foot of the wall to the hanging spot under the edge, always just in front of the
	## real rock face: rays at foot, waist and head height find the nearest rock at each step.
	var pts := PackedVector3Array()
	var base: Vector3 = z.base
	var top: Vector3 = z.top
	var into := -(z.wall_normal as Vector3)
	into.y = 0.0
	into = into.normalized()
	var space := get_world_3d().direct_space_state
	var y0 := base.y
	var y1 := top.y - 1.3
	var steps := 12
	var prev_off := -1e9
	for k in steps + 1:
		var y := lerpf(y0, y1, float(k) / steps)
		var near := 1e9
		for hgt in [0.15, 0.9, 1.6]:
			var from := Vector3(base.x, y + hgt, base.z) - into * 1.2
			var q := PhysicsRayQueryParameters3D.create(from, from + into * 5.0, 1)
			var r := space.intersect_ray(q)
			if not r.is_empty():
				near = minf(near, ((r.position as Vector3) - from).dot(into))
		if near > 1e8:
			near = 1.2 + 0.5
		var off := near - 1.2 - radius - 0.1          # distance along "into" from the base, body just off the rock
		off = maxf(off, prev_off)                      # never move back toward the rock as we go up
		prev_off = off
		pts.append(Vector3(base.x, y, base.z) + into * off)
	return pts

# ------------------------------------------------------------------ the way out
func _close_portal(instant := false) -> void:
	## The Warden held the portal open. With him gone it flares once and dies.
	if not is_instance_valid(portal_node) or not portal_node.has_node("Disc"):
		return
	var disc: MeshInstance3D = portal_node.get_node("Disc")
	var mat: StandardMaterial3D = disc.material_override
	if instant:
		disc.visible = false
		return
	Audio.sfx3d("portal", portal_node.global_position, 4, 0.7, 80)
	var l := Props.light(self, portal_node.global_position + Vector3.UP * 2.6, Color(0.6, 0.7, 1.0), 0.0, 22.0, false)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.95, 0.8)
	tw.parallel().tween_property(l, "light_energy", 6.0, 0.8)
	tw.tween_property(mat, "albedo_color:a", 0.0, 1.6)
	tw.parallel().tween_property(l, "light_energy", 0.0, 1.6)
	tw.tween_callback(func():
		disc.visible = false
		l.queue_free())
	for c in cams:
		c.add_shake(0.5)

func start_collapse() -> void:
	if _collapse or _escaped:
		return
	_collapse = true
	_collapse_t = 2.5
	Audio.music("fight", 1.5)

func _update_exit(delta: float) -> void:
	if dad == null:
		return
	var n := cave.samples.size()
	var e: Vector3 = S(n - 1).c
	var t: Vector3 = S(n - 1).t
	# daylight seeps in: fog turns from black to cold grey morning mist near the mouth
	var a := M("exit_tunnel", -6)
	var k := clampf(float(cave.nearest(dad.global_position) - a) / float(maxi(1, n - 1 - a)), 0.0, 1.0)
	if (dad.global_position - e).dot(t) > 0.0:
		k = 1.0
	_exit_mix = lerpf(_exit_mix, k, 1.0 - exp(-2.0 * delta))
	if _exit_mix > 0.002 and env:
		var m := pow(_exit_mix, 1.6)
		env.fog_light_color = Color(0.02, 0.025, 0.03).lerp(Color(0.40, 0.44, 0.50), m)
		env.fog_density = lerpf(0.02, 0.012, m)
		env.ambient_light_energy = lerpf(1.0, 1.7, m)
	# the mountain falls apart behind them
	if _collapse and not _escaped and not in_story():
		_collapse_t -= delta
		if randf() < delta * 1.5:
			for c in cams:
				c.add_shake(randf_range(0.08, 0.25))
		if _collapse_t <= 0.0:
			_collapse_t = randf_range(1.6, 2.6) * (1.25 if Game.difficulty == 0 else 1.0)
			var ahead := dad.global_position - dad.global_transform.basis.z * 2.0
			rockfall(ahead, 3.0, 2 + Game.difficulty)
			Audio.sfx3d("rock_impact", dad.global_position + Vector3.UP * 4.0, -2, 0.6, 60)
			for c in cams:
				c.add_shake(0.35)
	# out in the open air: that is the end of the nightmare
	if not _escaped and Game.solved.get("boss_warden", false) and (dad.global_position - e).dot(t) > 1.5:
		_escape()

func _escape() -> void:
	_escaped = true
	_collapse = false
	Game.set_objective("")
	var n := cave.samples.size()
	var e: Vector3 = S(n - 1).c
	var t: Vector3 = S(n - 1).t
	var side: Vector3 = S(n - 1).s
	for h in heroes():
		if h.is_down():
			h.revive(1.0)
	Inputs.frozen = true
	dad.scripted_move([_out_ground(e + t * 9.0 + side * 0.7), _out_ground(e + t * 15.0 + side * 0.5)], 2.0)
	son.scripted_move([_out_ground(e + t * 8.4 - side * 0.9), _out_ground(e + t * 14.6 - side * 0.6)], 2.1)
	for c in cams:
		c.snap_behind()
	rockfall(e - t * 4.0, 2.5, 4)
	Audio.music("calm", 3.0)
	Game.say("Luka", "Daylight! Dad, it's daylight! We're out!")
	await get_tree().create_timer(4.0).timeout
	Inputs.frozen = false
	_finish_game()

# ------------------------------------------------------------------ outside: a cold grey dawn in the mountains
const OUT_LAYER := 1 << 10

func _out_frame() -> Array:
	var n := cave.samples.size()
	return [S(n - 1).c, S(n - 1).t, S(n - 1).s]

func _out_height(x: float, f: float) -> float:
	## ground height relative to the cave floor at the mouth. x: sideways, f: forward from the mouth.
	var ax := absf(x)
	var y := -0.12
	y -= smoothstep(10.0, 70.0, f) * 9.0                                            # the slope down into the valley
	y += smoothstep(9.0, 40.0, ax) * (ax - 9.0) * 0.32                              # valley sides
	y += (1.0 - smoothstep(0.0, 9.0, f)) * smoothstep(4.8, 8.5, ax) * 11.0          # the mountainside around the mouth
	y += noise_h(x, f) * (0.15 + smoothstep(6.0, 30.0, ax + f * 0.3) * 2.2)
	return y

func noise_h(x: float, f: float) -> float:
	return cave.noise.get_noise_2d(x * 0.9 + 400.0, f * 0.9) * 1.0 + cave.detail.get_noise_2d(x * 3.0, f * 3.0 + 77.0) * 0.25

func _out_ground(p: Vector3) -> Vector3:
	var fr := _out_frame()
	var e: Vector3 = fr[0]
	var d := p - e
	return Vector3(p.x, e.y + _out_height(d.dot(fr[2]), d.dot(fr[1])) + 0.05, p.z)

func _build_outside() -> void:
	var fr := _out_frame()
	var e: Vector3 = fr[0]
	var t: Vector3 = fr[1]
	var sd: Vector3 = fr[2]
	var root := Node3D.new()
	root.name = "Outside"
	add_child(root)
	# --- ground (with collision)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 56
	var nf := 52
	var xs := []
	var fs := []
	for i in nx + 1:
		var u := float(i) / nx * 2.0 - 1.0
		xs.append(signf(u) * pow(absf(u), 1.6) * 110.0)
	for j in nf + 1:
		var v := float(j) / nf
		fs.append(-3.0 + pow(v, 1.5) * 118.0)
	var grid := []
	for j in nf + 1:
		var row := []
		for i in nx + 1:
			var x: float = xs[i]
			var f: float = fs[j]
			row.append(e + sd * x + t * f + Vector3.UP * _out_height(x, f))
		grid.append(row)
	var faces := PackedVector3Array()
	for j in nf:
		for i in nx:
			var a: Vector3 = grid[j][i]
			var b: Vector3 = grid[j][i + 1]
			var c: Vector3 = grid[j + 1][i]
			var d: Vector3 = grid[j + 1][i + 1]
			for tri in [[a, c, b], [b, c, d]]:
				var fnrm: Vector3 = ((tri[1] as Vector3) - tri[0]).cross((tri[2] as Vector3) - tri[0])
				if fnrm.y < 0.0:
					tri = [tri[0], tri[2], tri[1]]
				for vtx in tri:
					st.set_uv(Vector2((vtx as Vector3).x, (vtx as Vector3).z) * 0.25)
					st.add_vertex(vtx)
					faces.append(vtx)
	st.generate_normals()
	var gm := MeshInstance3D.new()
	gm.mesh = st.commit()
	gm.material_override = _ground_material()
	gm.layers = 1 | OUT_LAYER
	root.add_child(gm)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shp := ConcavePolygonShape3D.new()
	shp.set_faces(faces)
	cs.shape = shp
	sb.add_child(cs)
	root.add_child(sb)
	# invisible fence a little way out, in case anyone turns around before the end
	for k in [[Vector3(0, 0, 22), Vector3(40, 8, 1)], [Vector3(-12, 0, 10), Vector3(1, 8, 26)], [Vector3(12, 0, 10), Vector3(1, 8, 26)]]:
		var wb := StaticBody3D.new()
		var wc := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = k[1]
		wc.shape = bx
		wb.add_child(wc)
		root.add_child(wb)
		var o: Vector3 = k[0]
		wb.global_position = _out_ground(e + sd * o.x + t * o.z) + Vector3.UP * 3.0
		wb.rotation.y = yaw_at(cave.samples.size() - 1)
	# --- pines down the slope and across the valley
	var pine := _pine_mesh()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = pine
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var xf := []
	for k in 900:
		var x := rng.randf_range(-105.0, 105.0)
		var f := rng.randf_range(10.0, 112.0)
		if absf(x) < 7.0 + f * 0.08 and f < 60.0:
			continue                                 # keep the path down the slope open
		if f < 14.0 and absf(x) < 14.0:
			continue
		var p := e + sd * x + t * f + Vector3.UP * (_out_height(x, f) - 0.2)
		var sc := rng.randf_range(0.7, 1.5)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.25), sc)), p))
		if xf.size() >= 520:
			break
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.layers = 1 | OUT_LAYER
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	# a few boulders by the mouth
	for k in 6:
		var x := rng.randf_range(-9.0, 9.0)
		var f := rng.randf_range(4.0, 16.0)
		if absf(x) < 2.5:
			x += 4.0 * signf(x + 0.01)
		var rk := Props.model(root, ["rock_07", "rock_09"][k % 2], e + sd * x + t * f + Vector3.UP * (_out_height(x, f) - 0.1), rng.randf() * TAU, rng.randf_range(0.8, 1.6))
		if rk:
			for mi in rk.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).layers = 1 | OUT_LAYER
	# --- sky, far mountains and low cloud, painted on a dome
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 125.0
	sm.height = 250.0
	sm.radial_segments = 48
	sm.rings = 24
	dome.mesh = sm
	var sh := Shader.new()
	sh.code = SKY_SHADER
	var smat := ShaderMaterial.new()
	smat.shader = sh
	smat.set_shader_parameter("sun_dir", (t + sd * 0.35 + Vector3.UP * 0.12).normalized())
	smat.set_shader_parameter("fwd", t)
	dome.material_override = smat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dome)
	dome.global_position = e + t * 8.0
	# --- light: a low, cold sun behind the clouds (outside only) and daylight spilling into the tunnel
	outside_light = DirectionalLight3D.new()
	outside_light.light_color = Color(1.0, 0.88, 0.76)
	outside_light.light_energy = 1.1
	outside_light.light_cull_mask = OUT_LAYER
	outside_light.shadow_enabled = false
	root.add_child(outside_light)
	outside_light.look_at_from_position(e, e - (t + sd * 0.35 + Vector3.UP * 0.35), Vector3.UP)
	var spot := SpotLight3D.new()
	spot.light_color = Color(0.72, 0.8, 0.95)
	spot.light_energy = 3.0
	spot.spot_range = 34.0
	spot.spot_angle = 38.0
	spot.shadow_enabled = false
	root.add_child(spot)
	spot.look_at_from_position(e + t * 7.0 + Vector3.UP * 3.5, e - t * 20.0, Vector3.UP)
	var omni := Props.light(root, e + Vector3.UP * 3.0 + t * 1.0, Color(0.7, 0.78, 0.92), 1.6, 14.0, false)
	omni.light_cull_mask = 0xFFFFF

func _ground_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func _pine_mesh() -> ArrayMesh:
	## A dark fir: a thin trunk and drooping tiers of needles, about 9 m tall.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk := Color(0.09, 0.07, 0.05)
	var needle := Color(0.05, 0.085, 0.06)
	var seg := 7
	var cone := func(y0: float, y1: float, r0: float, r1: float, col: Color, droop: float):
		for k in seg:
			var a0 := TAU * k / seg
			var a1 := TAU * (k + 1) / seg
			var p00 := Vector3(cos(a0) * r0, y0 - droop, sin(a0) * r0)
			var p01 := Vector3(cos(a1) * r0, y0 - droop, sin(a1) * r0)
			var p10 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			for v in [p00, p10, p01, p01, p10, p11]:
				st.set_color(col.lightened(randf() * 0.05))
				st.add_vertex(v)
	cone.call(0.0, 9.5, 0.22, 0.05, trunk, 0.0)
	var tiers := 7
	for k in tiers:
		var y := 1.6 + k * 1.05
		var r := 2.3 * (1.0 - float(k) / (tiers + 0.6))
		cone.call(y, y + 1.9, r, 0.08, needle, 0.45)
	st.generate_normals()
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mat)
	return m

const GROUND_SHADER := """
shader_type spatial;
render_mode cull_disabled;
varying vec3 wpos;
varying vec3 wnrm;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { s += vn(p) * a; p *= 2.03; a *= 0.5; } return s; }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float n = fbm(wpos.xz * 0.35);
	float n2 = fbm(wpos.xz * 2.7);
	vec3 grass = mix(vec3(0.075, 0.09, 0.055), vec3(0.13, 0.13, 0.08), n) * (0.75 + 0.5 * n2);
	vec3 mud = vec3(0.07, 0.06, 0.05) * (0.8 + 0.4 * n2);
	vec3 rock = mix(vec3(0.12, 0.12, 0.13), vec3(0.2, 0.2, 0.21), fbm(wpos.xy * 0.6 + wpos.zy * 0.6)) * (0.8 + 0.4 * n2);
	float flat_ = smoothstep(0.55, 0.8, wnrm.y);
	vec3 col = mix(rock, mix(mud, grass, smoothstep(0.35, 0.6, n)), flat_);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.75, flat_);
	SPECULAR = 0.25;
}
"""

const SKY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, depth_draw_never;
uniform vec3 sun_dir = vec3(0.0, 0.1, -1.0);
uniform vec3 fwd = vec3(0.0, 0.0, -1.0);
varying vec3 dir;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 6; i++) { s += vn(p) * a; p *= 2.07; a *= 0.5; } return s; }
void vertex() { dir = normalize((MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz); }
void fragment() {
	vec3 d = normalize(dir);
	float el = d.y;
	float az = atan(d.x, d.z);
	// cold grey dawn: pale and warm at the horizon, slate blue above
	vec3 horizon = vec3(0.62, 0.6, 0.6);
	vec3 low = vec3(0.47, 0.5, 0.55);
	vec3 high = vec3(0.2, 0.25, 0.32);
	vec3 col = mix(horizon, low, smoothstep(0.0, 0.12, el));
	col = mix(col, high, smoothstep(0.12, 0.7, el));
	float sd = max(dot(d, normalize(sun_dir)), 0.0);
	col += vec3(1.0, 0.72, 0.5) * (pow(sd, 6.0) * 0.35 + pow(sd, 60.0) * 0.6);
	// heavy low clouds
	vec2 cp = d.xz / max(el + 0.15, 0.05) * 1.6;
	float c = smoothstep(0.42, 0.75, fbm(cp + vec2(3.0, 1.0)));
	vec3 ccol = mix(vec3(0.33, 0.34, 0.37), vec3(0.78, 0.66, 0.58), pow(sd, 3.0) * 0.8);
	col = mix(col, ccol, c * smoothstep(0.02, 0.2, el) * 0.85);
	// two ranges of mountains, the far one lost in mist
	float r1 = 0.035 + fbm(vec2(az * 3.0, 1.0)) * 0.11;
	float r2 = 0.005 + fbm(vec2(az * 5.0 + 9.0, 4.0)) * 0.075;
	col = mix(col, mix(horizon, vec3(0.36, 0.39, 0.44), 0.55), step(el, r1) * 0.9);
	col = mix(col, vec3(0.2, 0.23, 0.26), step(el, r2) * 0.95);
	col = mix(col, vec3(0.16, 0.18, 0.2), step(el, -0.01));
	ALBEDO = col;
}
"""


# ------------------------------------------------------------------ ambush arenas: the doors close, survive three waves
func start_arena(id: String, waves: Array) -> void:
	if Game.solved.get(id, false) or _arena.has(id):
		return
	_arena[id] = {"waves": waves, "i": -1}
	# don't leave the boy outside
	if son.global_position.distance_to(dad.global_position) > 6.0 or cave.nearest(son.global_position) < M(id + "_in_door", 2):
		son.global_position = floor_at(dad.global_position + dad.global_transform.basis.z * 1.5)
	for d in [id + "_in_door", id + "_out_door"]:
		if gates.has(d):
			gates[d].close_gate()
	for c in cams:
		c.add_shake(0.4)
	Audio.music("fight", 0.5)
	toast.emit("The doors slam shut. Survive.", 3.5)
	Game.say("Luka", ["Dad, the doors! We're trapped!", "They closed us in, Dad! Something's coming!"].pick_random())
	await get_tree().create_timer(2.5).timeout
	if _arena.has(id):
		_next_wave(id)

func _next_wave(id: String) -> void:
	var a: Dictionary = _arena[id]
	a.i = int(a.i) + 1
	var waves: Array = a.waves
	if int(a.i) >= waves.size():
		_arena.erase(id)
		Game.solved[id] = true
		for d in [id + "_in_door", id + "_out_door"]:
			if gates.has(d):
				gates[d].open_gate()
		drop_coins(at(id), 18 + Game.difficulty * 6)
		_spawn_herb(at(id, 0, 1.5), "herb_" + id)
		toast.emit("You survived. The doors open.", 3.5)
		Audio.music(MUSIC[maxi(area, 0)], 3.0)
		Game.say(Game.hero_info().name, ["It's over. Breathe, Luka.", "We're still alive. Keep moving."].pick_random())
		return
	if int(a.i) > 0:
		await get_tree().create_timer(2.5).timeout
		if not _arena.has(id):
			return
	toast.emit(tr("Wave %d / %d") % [int(a.i) + 1, waves.size()], 2.5)
	var spawns := []
	var list: Array = waves[int(a.i)]
	if Game.difficulty == 2:
		list = list + [list[0]]               # hard: one more of them
	for sp in list:
		var type: String = sp[0]
		var mode := "ceiling" if type in ["drip", "shade"] else ("ground" if randf() < 0.6 else "alert")
		spawns.append([type, at(id, int(sp[1]), float(sp[2])), mode])
	start_encounter(id + "_wave%d" % int(a.i), spawns)
	for m in encounters[id + "_wave%d" % int(a.i)].monsters:
		(m as Monster).aggro_range = 60.0

# ------------------------------------------------------------------ healing herbs hidden in the dark
func _build_herbs() -> void:
	var spots := [["hall1", 4, -1.0], ["drop1", -3, 1.0], ["shrine1", -6, 1.0], ["weep1", 4, -1.0], ["runes", 6, 1.0],
		["bone1", 3, -1.0], ["statues", 6, 1.0], ["veil1", 4, -1.0], ["warden_door", -4, 1.0]]
	for k in spots.size():
		var sp: Array = spots[k]
		var i := M(sp[0], sp[1])
		var w: float = S(i).w
		_spawn_herb(floor_at(at(sp[0], sp[1], float(sp[2]) * (w - 0.9))), "herb_%d" % k)

func _spawn_herb(pos: Vector3, id: String) -> void:
	if Game.solved.get(id, false):
		return
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.2, 0.32, 0.16)
	leaf.emission_enabled = true
	leaf.emission = Color(0.35, 0.75, 0.3)
	leaf.emission_energy_multiplier = 0.35
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	for k in 7:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.09, randf_range(0.25, 0.4))
		qm.center_offset = Vector3(0, qm.size.y * 0.5, 0)
		mi.mesh = qm
		mi.material_override = leaf
		root.add_child(mi)
		mi.rotation = Vector3(randf_range(-0.5, 0.5), TAU * k / 7.0, randf_range(-0.3, 0.3))
	var l := Props.light(root, pos + Vector3.UP * 0.4, Color(0.5, 0.9, 0.45), 0.35, 2.5, false)
	Props.flicker(l, 0.35)
	var it := Interactable.new()
	it.prompt = "Pick the healing herbs"
	it.radius = 1.6
	add_child(it)
	it.global_position = pos
	it.on_use = func(h: Hero):
		Game.herbs = mini(Game.herbs + 1, Game.herbs_max() + 2)
		Game.solved[id] = true
		it.enabled = false
		root.queue_free()
		Audio.sfx("upgrade", -10, 1.4)
		toast.emit(tr("Healing herbs (%d). Use them with %s.") % [Game.herbs, Game.T(Inputs.label(h.player, "heal"))], 3.0)
	interactables.append(it)
