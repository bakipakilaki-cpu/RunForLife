class_name Round
extends Node3D
## The town during a round, as this player sees it. My own figure moves at once; the host checks it and says what I see.

signal job_opened(job: Job)

var paused := false                 # a menu is open; the round goes on
var steer := Vector2.ZERO           # tests walk with this
var figures := {}
var job: Job
var job_station := -1

var _harbor := Harbor.new()
var _cam := Camera3D.new()
var _yaw := 0.0
var _pitch := -0.35
var _worn := {}                     # number -> what the figure wears now
var _clouds := {}
var _crates: Array[Node3D] = []
var _marks := {}                    # station -> label over it
var _gate: Node3D
var _cabin := {}
var _near := 1.0
var _signs := {}                    # label -> its English text

func _ready() -> void:
	add_child(_harbor)
	_cam.fov = 65
	add_child(_cam)
	_cam.make_current()
	var real := not Look.plain()
	for c: Vector2 in Harbor.CRATES:
		var b: Node3D = Harbor.box(Vector3(0.9, 0.9, 0.9), Vector3(c.x, 0.45, c.y), Color("a87b45")) if not real else (load("res://assets/world/crate.scn") as PackedScene).instantiate()
		b.position = Vector3(c.x, 0.45, c.y)
		b.rotation.y = 0.0 if not real else c.x * 1.7 + c.y
		add_child(b)
		_crates.append(b)
	if not real:
		add_child(Harbor.box(Vector3(0.3, 2.6, 0.3), Vector3(0, 1.3, 0), Color("8a4f28")))
		add_child(Harbor.box(Vector3(0.9, 0.8, 0.9), Vector3(0, 2.4, 0), Kit.BRASS))
	for r: Array in Harbor.RIDES:
		for i in [1, 2]:
			if not real:
				add_child(Harbor.box(Vector3(2.4, 0.12, 2.4), Vector3(r[i].x, 0.05, r[i].y), Color("2c7a86")))
			add_child(_sign(r[0], r[i], 2.6, Color.WHITE))
	for s in Harbor.STATIONS.size():
		var at: Vector2 = Harbor.STATIONS[s][2]
		var kind: String = Harbor.STATIONS[s][0]
		if not real:
			add_child(Harbor.box(Vector3(0.7, 1.0, 0.7), Vector3(at.x, 0.5, at.y), Color("b3362a") if kind in ["engine", "bridge"] else Color("d09a3a")))
		var l := _sign(Job.TITLES[kind], at, 2.2, Color("ffb3a6") if kind in ["engine", "bridge"] else Kit.LAMP)
		l.no_depth_test = true
		l.visible = false
		add_child(l)
		_marks[s] = l
	add_child(Ears.new(self))
	Net.view_changed.connect(_on_view)
	Net.refused.connect(func(_why: String) -> void: close_job(false))
	_on_view()

func _sign(text: String, at: Vector2, y: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = tr(text)
	_signs[l] = text
	l.font_size = 34
	l.outline_size = 10
	l.modulate = color
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = Vector3(at.x, y, at.y)
	return l

## After the language changed.
func name_signs() -> void:
	for l: Label3D in _signs:
		l.text = tr(_signs[l])

func look_way() -> float:
	return _yaw

func _on_view() -> void:
	var v: Dictionary = Net.view
	if v.is_empty():
		return
	for s: int in _marks:
		_marks[s].visible = v.phase == "play" and wanted(s)
	if _gate and (v.bridge < 0 or _gate.get_meta("b") != v.bridge):
		_gate.queue_free()
		_gate = null
	if v.bridge >= 0 and not _gate:
		var g := Harbor.gate(v.bridge)
		_gate = Harbor.box(Vector3(g.size.x, 2.4, g.size.y), Vector3(g.get_center().x, 1.2, g.get_center().y), Color("b3362a"))
		if not Look.plain():               # a closed gate: strong boards in the warning color
			_gate.queue_free()
			_gate = Node3D.new()
			var wide := maxf(g.size.x, g.size.y)
			var red := StandardMaterial3D.new()
			red.albedo_texture = load("res://assets/real/green_metal_rust_c.jpg")
			red.albedo_color = Color(1.0, 0.30, 0.22)
			red.uv1_triplanar = true
			red.roughness = 0.6
			for k in 9:
				var bar := Harbor.box(Vector3(0.09, 2.3, 0.09), Vector3(-wide / 2 + wide * k / 8.0, 1.15, 0), Color.WHITE)
				bar.material_override = red
				_gate.add_child(bar)
			for y: float in [0.25, 1.2, 2.2]:
				var bar := Harbor.box(Vector3(wide, 0.12, 0.12), Vector3(0, y, 0), Color.WHITE)
				bar.material_override = red
				_gate.add_child(bar)
			_gate.position = Vector3(g.get_center().x, 0, g.get_center().y)
			_gate.rotation.y = 0.0 if g.size.x > g.size.y else PI / 2
		_gate.set_meta("b", v.bridge)
		add_child(_gate)
	if job and v.phase != "play":
		close_job(false)

func wanted(s: int) -> bool:
	var v: Dictionary = Net.view
	match Harbor.STATIONS[s][0]:
		"engine": return v.engine_off and v.alive
		"bridge": return v.bridge >= 0 and v.alive and (s - Harbor.FIRST_LEVER) / 2 == v.bridge
	return v.jobs.any(func(j: Dictionary) -> bool: return j.s == s and not j.done)

## What I can do right here: [{key, text, what, arg}]. The first one for a key wins.
func offers() -> Array:
	var v: Dictionary = Net.view
	var out := []
	if v.is_empty() or v.phase != "play" or not v.ride.is_empty():
		return out
	var at := Net.my_pos
	var t := Net.clock()
	if v.alive:
		for c: int in Net.clouds:
			if (Net.clouds[c] as Vector2).distance_to(at) <= RoundLogic.FIND_REACH and Harbor.clear(at, Net.clouds[c]):
				out.append({"key": "find", "text": Keys.hint("find") + ": " + tr("Tell everybody about the scarf of %s") % Net.name_of(c), "what": "find", "arg": 0})
				break
	if v.role == "impostor" and v.alive:
		var target := 0
		var far := RoundLogic.CATCH_REACH
		for n: int in Net.spots:
			var d: float = (Net.spots[n].pos as Vector2).distance_to(at)
			if d <= far and not Net.spots[n].ghost and not v.mates.has(n):
				far = d
				target = n
		if t < v.catch_at:
			out.append({"key": "", "text": tr("Next catch in %d s") % ceili(v.catch_at - t), "what": "", "arg": 0})
		elif target:
			out.append({"key": "catch", "text": Keys.hint("catch") + ": " + tr("Catch %s") % Net.name_of(target), "what": "catch", "arg": target})
	if not v.alive and v.wind:
		for c in v.crates.size():
			if (v.crates[c] as Vector2).distance_to(at) <= 4.0:
				out.append({"key": "catch", "text": Keys.hint("catch") + ": " + tr("Push the box with the wind (once)"), "what": "wind", "arg": c})
				break
	var best := -1
	var near := RoundLogic.REACH - 0.1
	for s in Harbor.STATIONS.size():
		var d: float = (Harbor.STATIONS[s][2] as Vector2).distance_to(at)
		if d < near and wanted(s):
			near = d
			best = s
	if best >= 0:
		out.append({"key": "use", "text": Keys.hint("use") + ": " + tr(Job.TITLES[Harbor.STATIONS[best][0]]), "what": "job", "arg": best})
	elif v.alive:
		for r: Array in Harbor.RIDES:
			for i in [1, 2]:
				if (r[i] as Vector2).distance_to(at) < RoundLogic.REACH - 0.1:
					out.append({"key": "use", "text": Keys.hint("use") + ": " + tr("Ride: %s") % tr(r[0]), "what": "ride", "arg": 0})
		if at.length() < RoundLogic.FIND_REACH and v.bell:
			var wait := ceili(v.bell_at - t)
			out.append({"key": "use" if wait <= 0 else "", "text": (Keys.hint("use") + ": " + tr("Ring the bell (once)")) if wait <= 0 else tr("The bell is ready in %d s") % wait, "what": "bell", "arg": 0})
	return out

func press(key: String) -> void:
	for o: Dictionary in offers():
		if o.key == key:
			if o.what == "job":
				open_job(o.arg)
			else:
				Net.do(o.what, o.arg)
			return

func open_job(s: int) -> void:
	if job:
		return
	job = Job.new()
	job.kind = Harbor.STATIONS[s][0]
	job.least = RoundLogic.LEAST.get(job.kind, RoundLogic.LEAST_JOB)
	job_station = s
	Net.do("job", s)
	job.finished.connect(func() -> void:
		Sound.play("job_done")
		Net.do("job_done", s)
		close_job(false))
	job.closed.connect(close_job.bind(true))
	job_opened.emit(job)

func close_job(tell: bool) -> void:
	if not job:
		return
	job.queue_free()
	job = null
	job_station = -1
	if tell:
		Net.do("job_stop", 0)
	job_opened.emit(null)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and not paused and not job and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= e.relative.x * 0.003 * Keys.turn
		_pitch = clampf(_pitch - e.relative.y * 0.003 * Keys.turn, -1.1, 0.25)
	if paused or job:
		return
	for k: String in ["use", "catch", "find"]:
		if e.is_action_pressed(k):
			get_viewport().set_input_as_handled()
			press(k)
			return

func _process(delta: float) -> void:
	var v: Dictionary = Net.view
	var walk: bool = not v.is_empty() and v.phase == "play" and v.ride.is_empty() and not job
	var m := steer
	if not paused and not job:
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		_yaw -= look.x * 2.6 * delta * Keys.turn
		_pitch = clampf(_pitch - look.y * 1.8 * delta * Keys.turn, -1.1, 0.25)
		m += Input.get_vector("go_left", "go_right", "go_forward", "go_back").rotated(-_yaw)
	m = m.limit_length(1.0) if walk else Vector2.ZERO
	Net.my_moving = m.length() > 0.1
	if Net.my_moving:
		if v.alive:
			Net.my_pos = Harbor.step(Net.my_pos, m * Net.speed() * delta, v.bridge)
		else:
			var w := RoundLogic.WORLD - 1.0
			Net.my_pos = (Net.my_pos + m * Net.speed() * RoundLogic.GHOST_SPEED * delta).clamp(Vector2(-w, -w), Vector2(w, w))
		Net.my_yaw = atan2(m.x, m.y)
	if not v.is_empty() and not v.ride.is_empty():
		Net.my_pos = (v.ride[0] as Vector2).lerp(v.ride[1], clampf((Net.clock() - v.ride[2]) / (v.ride[3] - v.ride[2]), 0.0, 1.0))
	_figures(v)
	_things(delta, v)
	var head := Vector3(Net.my_pos.x, 1.7, Net.my_pos.y)
	if figures.has(Net.me):
		head = figures[Net.me].position + Vector3(0, 1.7, 0)
	var back := Basis.from_euler(Vector3(_pitch, _yaw, 0)) * Vector3(0.5, 0.2, 5.0)
	var free := 1.0                 # the camera stays outside of the houses and above the ground
	for i in range(2, 21):
		var p := head + back * i / 20.0
		if p.y < 0.25 or (p.y < 9.0 and Harbor.BLOCKS.any(func(r: Rect2) -> bool: return r.grow(0.45).has_point(Vector2(p.x, p.z)))) or (p.y < 2.9 and Harbor.STALLS.any(func(k: int) -> bool: return Harbor.PROPS[k].grow(0.6).has_point(Vector2(p.x, p.z)))):
			free = (i - 1) / 20.0
			break
	_near = free if free < _near else lerpf(_near, free, 1.0 - exp(-5.0 * delta))
	_cam.position = head + back * _near
	_cam.rotation = Vector3(_pitch, _yaw, 0)

## A soft cloud with the scarf of the player on it.
func _puff(n: Node3D, scarf: int) -> void:
	var m := Figure._paint("puff", {"noise": load("res://assets/world/noise.png")})
	for i in 16:
		var a := i * 2.4
		var ball := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.40 - 0.012 * i
		s.height = s.radius * 1.7
		s.radial_segments = 24
		s.rings = 12
		s.material = m
		ball.mesh = s
		ball.position = Vector3(cos(a) * 0.055 * i, 0.28 + 0.16 * sin(i * 1.7), sin(a) * 0.055 * i)
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(ball)
	var cloth := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.10
	t.outer_radius = 0.24
	t.material = Figure._paint("cloth", {"weave_c": load("res://assets/real/wool_boucle_c.jpg"), "weave_n": load("res://assets/real/wool_boucle_n.jpg"), "dye": Figure.SCARF_DYES[scarf], "scale": 1.0, "wool": 1.0})
	cloth.mesh = t
	cloth.position.y = 0.62
	cloth.rotation = Vector3(0.25, 0.4, 0.12)
	n.add_child(cloth)

func _figures(v: Dictionary) -> void:
	var now := {}
	for n: int in Net.spots:
		if n != Net.me:
			now[n] = Net.spots[n]
	if not v.is_empty():
		now[Net.me] = {"pos": Net.my_pos, "yaw": Net.my_yaw, "moving": Net.my_moving, "ghost": not v.alive, "eyes": false, "busy": job != null}
	for n: int in figures.keys():
		if not now.has(n):
			figures[n].queue_free()
			figures.erase(n)
			_worn.erase(n)
			if _cabin.has(n):
				_cabin[n].queue_free()
				_cabin.erase(n)
	for n: int in now:
		var s: Dictionary = now[n]
		var looks: int = v.face_of if n == Net.me and v.get("face_of", 0) else n
		if not Net.cast.has(looks):
			continue
		if not figures.has(n):
			var f := Figure.new()
			f.position = Vector3(s.pos.x, 0, s.pos.y)
			add_child(f)
			figures[n] = f
		var f: Figure = figures[n]
		if _worn.get(n) != [looks, s.ghost]:
			_worn[n] = [looks, s.ghost]
			f.dress(Net.cast[looks], s.ghost)
		f.target = s.pos
		f.target_yaw = s.yaw
		f.moving = s.moving
		f.eyes(s.eyes)
		var rides: bool = not s.ghost and not Harbor.can_stand(s.pos) and Harbor.island_at(s.pos) == ""
		if rides and not _cabin.has(n):
			if Look.plain():
				_cabin[n] = Harbor.box(Vector3(1.8, 0.2, 1.8), Vector3(0, -0.1, 0), Color("b3362a"))
			else:
				var ends := Harbor.RIDES.map(func(r: Array) -> float: return Geometry2D.get_closest_point_to_segment(s.pos, r[1], r[2]).distance_to(s.pos))
				var which := 0 if ends[0] < ends[1] else 1
				_cabin[n] = (load(["res://assets/world/cabin.scn", "res://assets/world/lift.scn"][which]) as PackedScene).instantiate()
				var way: Vector2 = Harbor.RIDES[which][2] - Harbor.RIDES[which][1]
				_cabin[n].set_meta("way", atan2(-way.x, -way.y))
			f.add_child(_cabin[n])
		elif not rides and _cabin.has(n):
			_cabin[n].queue_free()
			_cabin.erase(n)
		if _cabin.has(n) and _cabin[n].has_meta("way"):      # the cabin keeps its direction when the player turns
			_cabin[n].global_rotation = Vector3(0, _cabin[n].get_meta("way"), 0)
			var fan := _cabin[n].get_node_or_null("Blades") as Node3D
			if fan:
				fan.rotation.y = fmod(Time.get_ticks_msec() * 0.018, TAU)

func _things(delta: float, v: Dictionary) -> void:
	for c: int in _clouds.keys():
		if not Net.clouds.has(c):
			_clouds[c].queue_free()
			_clouds.erase(c)
	for c: int in Net.clouds:
		if not _clouds.has(c) and Net.cast.has(c):
			var n := Node3D.new()
			n.position = Vector3(Net.clouds[c].x, 0, Net.clouds[c].y)
			if Look.plain():
				for p: Vector3 in [Vector3(0, 0.4, 0), Vector3(0.5, 0.3, 0.1), Vector3(-0.5, 0.3, -0.1), Vector3(0.1, 0.3, 0.5)]:
					n.add_child(Harbor.box(Vector3(0.8, 0.5, 0.7), p, Color("f4f7f6")))
				n.add_child(Harbor.box(Vector3(1.3, 0.1, 0.25), Vector3(0, 0.72, 0), Figure.SCARVES[int(Net.cast[c].scarf)]))
			else:
				_puff(n, int(Net.cast[c].scarf))
			add_child(n)
			_clouds[c] = n
	if v.is_empty():
		return
	for i in _crates.size():
		var to := Vector3(v.crates[i].x, 0.45, v.crates[i].y)
		_crates[i].position = _crates[i].position.lerp(to, 1.0 - exp(-3.0 * delta))
	var dark: bool = v.phase == "play" and Net.clock() < v.storm_end and v.alive
	_harbor.storm(1.0 if dark else 0.0, delta, 0.09 if v.role == "impostor" else 0.2)
