class_name RenderBudget
extends Node
## Keeps the game fast without making it look worse where you are looking.
##  * Only the lamps closest to the camera draw shadows (each shadowed lamp draws the whole
##    neighbourhood again, up to six times a frame). Every lamp still shines.
##  * Fire, dust and blood particles never draw shadows.
##  * Hair strands, brows and eyes don't draw shadows (60 000 triangles per hero, invisible in a shadow).
##  * The video settings that cost the most follow the chosen quality.

const SHADOW_LAMPS := [1, 3, 5]          # Low, High, Ultra (the father's lantern counts as one)
const SHADOW_REACH := [0.0, 14.0, 20.0]  # metres from the camera where lamp shadows start to fade out
const NO_SHADOW_PARTS := ["hairstrands", "brows", "eye_", "lash"]

var level: Node3D
var _lights: Array[Light3D] = []
var _t := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # also during the warm-up, which pauses the game
	for n in level.find_children("*", "", true, false):
		_on_node_added(n)
	get_tree().node_added.connect(_on_node_added)
	Game.settings_changed.connect(_apply_quality)
	_apply_quality()

func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)

func _on_node_added(n: Node) -> void:
	if n is GPUParticles3D or n is CPUParticles3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif n is MeshInstance3D:
		var nm := String(n.name).to_lower()
		for part in NO_SHADOW_PARTS:
			if nm.contains(part):
				(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				break
	elif n is OmniLight3D or n is SpotLight3D:
		var l := n as Light3D
		if l.shadow_enabled and not _lights.has(l) and level.is_ancestor_of(l):
			_lights.append(l)
			l.shadow_enabled = false         # the budget turns it on when it is one of the closest
			_t = 0.0

func _is_lantern(l: Light3D) -> bool:
	return level.get("dad") != null and is_instance_valid(level.dad) and l == level.dad.get("lantern")

func _apply_quality() -> void:
	var q := clampi(Game.quality(), 0, 2)
	RenderingServer.positional_soft_shadow_filter_set_quality(
		[RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][q])
	var fog := 48 if q < 2 else 64
	RenderingServer.environment_set_volumetric_fog_volume_size(fog, fog)
	for l in _lights:
		if not is_instance_valid(l):
			continue
		var omni := l as OmniLight3D
		if omni:
			# a cube shadow draws six views, the dual paraboloid two: cubes only on Ultra and for the lantern
			var cube := q >= 2 or (q >= 1 and _is_lantern(l))
			omni.omni_shadow_mode = OmniLight3D.SHADOW_CUBE if cube else OmniLight3D.SHADOW_DUAL_PARABOLOID
		if not _is_lantern(l):
			l.distance_fade_enabled = true
			l.distance_fade_shadow = SHADOW_REACH[q]
	_t = 0.0

## Picks the shadowed lamps again right now (the warm-up moves the camera between frames).
func refresh() -> void:
	_t = 0.0
	_process(0.0)

func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	var eyes: Array[Vector3] = []
	for c in level.get("cams"):
		if is_instance_valid(c) and c.get("cam"):
			eyes.append((c.cam as Camera3D).global_position)
	if eyes.is_empty():
		return
	var q := clampi(Game.quality(), 0, 2)
	var scored := []
	for k in range(_lights.size() - 1, -1, -1):
		var l := _lights[k]
		if not is_instance_valid(l):
			_lights.remove_at(k)
			continue
		var d := INF
		for e in eyes:
			d = minf(d, l.global_position.distance_to(e))
		if _is_lantern(l):
			d = -1000.0                      # the lantern is always first
		elif not l.is_visible_in_tree() or l.light_energy < 0.05 or d > SHADOW_REACH[q] + l.distance_fade_length:
			l.shadow_enabled = false
			continue
		if l.shadow_enabled:
			d -= 4.0                         # keep the ones already on, so shadows don't flicker on and off
		scored.append([d, l])
	scored.sort_custom(func(a, b): return a[0] < b[0])
	var budget: int = SHADOW_LAMPS[q] * eyes.size()
	for k in scored.size():
		var on: bool = k < budget
		if scored[k][1].shadow_enabled != on:
			scored[k][1].shadow_enabled = on

## The 3D view of one player: anti-aliasing, upscaling and the shadow atlas, from the video settings.
static func configure_viewport(vp: SubViewport) -> void:
	var q := clampi(Game.quality(), 0, 2)
	var rs := clampf(float(Game.settings.render_scale), 0.5, 1.0)
	var upscale := rs < 0.99
	vp.scaling_3d_scale = rs
	if not upscale:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	elif q == 0:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL if _metalfx(RenderingDevice.SUPPORTS_METALFX_SPATIAL) else Viewport.SCALING_3D_MODE_FSR
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if _metalfx(RenderingDevice.SUPPORTS_METALFX_TEMPORAL) else Viewport.SCALING_3D_MODE_FSR2
	# a temporal upscaler already smooths the edges: MSAA on top of it only costs time
	var temporal := upscale and q >= 1
	vp.msaa_3d = Viewport.MSAA_2X if q >= 1 and not temporal else Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = q >= 2 and not temporal
	vp.positional_shadow_atlas_size = 4096 if q >= 1 else 2048

static func _metalfx(feature: int) -> bool:
	var rd := RenderingServer.get_rendering_device()
	return rd != null and rd.has_feature(feature)
