class_name Warmup
extends CanvasLayer
## A short loading screen when a game starts. Behind it the graphics card gets to see every monster,
## every effect and the whole cave once, so the game doesn't freeze for a moment later, the first
## time a monster or a new part of the cave shows up. The first time on a computer this takes a few
## seconds; after that the prepared shaders come from the cache and it is over in a moment.

const STOPS := 24            # looks along the cave
const MAX_WAIT := 12.0       # seconds, in case something keeps a frame slow

var level: Level
var _cover: ColorRect
var _temp: Array[Node] = []

func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new()
	_cover.color = Color(0.01, 0.012, 0.016)
	_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_cover)
	var l := UIKit.label("Preparing the caves…", 20, UIKit.MUTED)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position.y -= 90.0
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cover.add_child(l)

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_keep_running):
		get_tree().node_added.disconnect(_keep_running)

func _keep_running(n: Node) -> void:
	# effects made during the warm-up must play although the game is paused, or they are never drawn
	if n is GPUParticles3D:
		n.process_mode = Node.PROCESS_MODE_ALWAYS

func run() -> void:
	var tree := get_tree()
	var cams: Array = level.cams
	if cams.is_empty() or level.cave == null:
		_finish()
		return
	var cam: Camera3D = cams[0].cam
	var saved := cam.global_transform
	var began := Time.get_ticks_msec()
	tree.paused = true
	tree.node_added.connect(_keep_running)
	var n: int = level.cave.samples.size()
	var budget := level.get_node_or_null("RenderBudget")
	# 1. one of every monster, boss and effect, right in front of the camera
	var i0 := clampi(4, 0, n - 1)
	var i1 := clampi(10, 0, n - 1)
	var eye: Vector3 = level.S(i0).c + Vector3.UP * 1.6
	_look(cam, eye, level.S(i1).c + Vector3.UP * 1.0)
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP).normalized()
	var spots := 0
	for type in Monster.TYPES.keys():
		var m := level.spawn_monster(type, _spot(eye, fwd, side, spots), "idle")
		_temp.append(m)
		spots += 1
	for type in Boss.BOSSES.keys():
		var cfg: Dictionary = Boss.BOSSES[type]
		var r := Rig.new()
		level.add_child(r)
		r.setup(cfg.model, cfg.kind, String(cfg.get("weapon", "")), cfg.h)
		r.global_position = level.floor_at(_spot(eye, fwd, side, spots))
		_temp.append(r)
		spots += 1
	var coin := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.06
	cm.height = 0.012
	coin.mesh = cm
	coin.material_override = Mats.plain(Color(0.85, 0.62, 0.25), 0.3, 1.0, Color(0.9, 0.6, 0.2), 0.4)
	level.add_child(coin)
	coin.global_position = eye + fwd * 2.0 - Vector3.UP * 0.4
	_temp.append(coin)
	var fx: Vector3 = eye + fwd * 3.0 - Vector3.UP * 0.8
	level.spawn_blood(fx)
	level.spawn_blood(fx + side, true)
	level.spawn_dust(fx - side)
	if budget:
		budget.refresh()
	await _settle(6)
	# 2. a quick look along the whole cave and out of its mouth
	for k in STOPS:
		var i := clampi(int(float(n - 1) * float(k) / float(STOPS - 1)), 0, n - 1)
		var a: Vector3 = level.S(i).c + Vector3.UP * 1.6
		var b: Vector3 = level.S(mini(i + 6, n - 1)).c + Vector3.UP * 1.2
		if a.distance_to(b) < 0.5:
			b = a - (level.S(i).t as Vector3) * 5.0
		_look(cam, a, b)
		if budget:
			budget.refresh()
		await _settle(2)
	for t in _temp:
		if is_instance_valid(t):
			t.queue_free()
	_temp.clear()
	cam.global_transform = saved
	tree.node_added.disconnect(_keep_running)
	tree.paused = false
	level.set_meta("warmup_ms", Time.get_ticks_msec() - began)
	_finish()

func _spot(eye: Vector3, fwd: Vector3, side: Vector3, k: int) -> Vector3:
	# two rows across the view, 4 and 7 metres away
	var row := k / 6
	var col := k % 6
	return eye + fwd * (4.0 + row * 3.0) + side * (float(col) - 2.5) * 1.3

func _look(cam: Camera3D, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	if from.distance_to(to) > 0.1:
		cam.look_at(to, Vector3.UP)

## Waits for at least `frames` frames, and longer while frames are still slow (shaders being prepared).
func _settle(frames: int) -> void:
	var start := Time.get_ticks_msec()
	var fast := 0
	var count := 0
	var last := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < int(MAX_WAIT * 1000.0):
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		count += 1
		fast = fast + 1 if now - last < 40 else 0
		last = now
		if count >= frames and fast >= 2:
			return

func _finish() -> void:
	var tw := create_tween()
	tw.tween_property(_cover, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)
