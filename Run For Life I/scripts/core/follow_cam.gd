class_name FollowCam
extends Node3D
## Over-the-shoulder third person camera with collision, lock-on and shake.
## Collision is checked every rendered frame (not only on physics ticks), from the hero's head out to the
## shoulder and from the shoulder back to the camera, so the view never ends up inside rock or timber.

const BLOCKERS := 1 | Props.SOLID   # the cave and gates (1), rocks and timbers (Props.SOLID)
const RADIUS := 0.22            # the camera keeps this far from any surface

var target: Node3D
var player := 0
var yaw := 0.0
var pitch := -0.18
var arm: Node3D                 # the shoulder point; the camera sits behind it
var cam: Camera3D
var shoulder := 0.55
var distance := 2.9
var height := 1.55
var hit_length := 2.9           # how far behind the shoulder the camera is right now
var lock_target: Node3D = null
var shake := 0.0
var cinematic := false
var _noise := FastNoiseLite.new()
var _t := 0.0
var _pos := Vector3.ZERO
var _side := 1.0                # how much of the shoulder offset fits beside the hero
var _query := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()

func _init() -> void:
	arm = Node3D.new()
	add_child(arm)
	var sph := SphereShape3D.new()
	sph.radius = RADIUS
	_query.shape = sph
	_query.collision_mask = BLOCKERS
	_ray.collision_mask = BLOCKERS
	cam = Camera3D.new()
	arm.add_child(cam)
	cam.near = 0.05
	cam.far = 160.0
	# soft fill light that follows the camera so the hero reads against the dark (no shadows)
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.75, 0.8, 0.9)
	fill.light_energy = 0.35
	fill.omni_range = 5.0
	fill.omni_attenuation = 1.6
	fill.light_specular = 0.2
	fill.light_volumetric_fog_energy = 0.0
	fill.position = Vector3(0.3, 0.4, 0.0)
	cam.add_child(fill)
	_noise.frequency = 1.6

func _ready() -> void:
	top_level = true
	process_mode = Node.PROCESS_MODE_PAUSABLE
	cam.fov = Game.settings.fov
	Game.settings_changed.connect(func(): cam.fov = Game.settings.fov)
	if target:
		_pos = target.global_position
		yaw = target.global_rotation.y

func snap_behind() -> void:
	if target:
		yaw = target.global_rotation.y
		_pos = target.global_position

func forward_flat() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func right_flat() -> Vector3:
	return Vector3(cos(yaw), 0, -sin(yaw))

func add_shake(a: float) -> void:
	if Game.settings.camera_shake:
		shake = maxf(shake, a)

func _process(delta: float) -> void:
	if cinematic or target == null:
		return
	_t += delta
	var look := Inputs.look(player, delta)
	yaw -= look.x
	pitch = clampf(pitch - look.y, -1.15, 0.75)
	if is_instance_valid(lock_target) and lock_target.visible:
		var to := lock_target.global_position - target.global_position
		var want := atan2(-to.x, -to.z)
		yaw = lerp_angle(yaw, want, 1.0 - exp(-6.0 * delta))
		var dist := Vector2(to.x, to.z).length()
		pitch = lerpf(pitch, clampf(-0.22 - 1.0 / maxf(dist, 1.0) * 0.4, -0.6, 0.1), 1.0 - exp(-3.0 * delta))
	elif lock_target != null:
		lock_target = null
	var tp := target.global_position
	_pos = _pos.lerp(tp, 1.0 - exp(-14.0 * delta))
	_pos.y = lerpf(_pos.y, tp.y, 1.0 - exp(-8.0 * delta))
	rotation = Vector3(pitch, yaw, 0)
	var space := target.get_world_3d().direct_space_state
	# 1. from the hero's own head out to the (slightly lagging) shoulder point: stop at walls beside him
	var head := tp + Vector3(0, height, 0)
	var want := _pos + Vector3(0, height, 0) + right_flat() * shoulder
	var side := _free(space, head, want)
	_side = side if side < _side else lerpf(_side, side, 1.0 - exp(-6.0 * delta))
	global_position = head + (want - head) * _side
	arm.position = Vector3.ZERO
	# 2. from the shoulder back to the camera: pull in at once when blocked, ease back out when clear
	var back := global_transform.basis.z * distance
	var reach := distance * _free(space, global_position, global_position + back)
	hit_length = reach if reach < hit_length else lerpf(hit_length, reach, 1.0 - exp(-8.0 * delta))
	cam.position = Vector3(0, 0, hit_length)
	var sx := 0.0
	var sy := 0.0
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 2.2)
		sx = _noise.get_noise_2d(_t * 40.0, 0.0) * shake * 0.12
		sy = _noise.get_noise_2d(0.0, _t * 40.0) * shake * 0.12
	cam.h_offset = sx
	cam.v_offset = sy

## How much of the way from `from` to `to` a small sphere can travel before touching rock (0..1).
func _free(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> float:
	var length := from.distance_to(to)
	if space == null or length < 0.001:
		return 1.0
	_query.transform = Transform3D(Basis.IDENTITY, from)
	_query.motion = to - from
	var r := space.cast_motion(_query)
	var f: float = r[0] if r.size() > 0 else 1.0
	# a sphere that starts out touching rock is not stopped by it; a thin ray down the middle always is
	_ray.from = from
	_ray.to = to + (to - from) / length * RADIUS
	var hit := space.intersect_ray(_ray)
	if not hit.is_empty():
		f = minf(f, maxf(0.0, (from.distance_to(hit.position) - RADIUS) / length))
	return f
