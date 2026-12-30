class_name Look
## How the town is lit and how much of it a computer has to draw.

const PREFS := "user://settings.cfg"
const DAY := "res://assets/sky/day.exr"
const SKY := 1.35
const SUN := 2.3
const TURN := 0.0                   # the sky picture is turned by this much, so the sun stands where the light comes from

static var level := -1              # 0 Low, 1 Normal, 2 High

## Tests without a screen skip the real town: nobody sees it, and eight copies of the game start faster.
static func plain() -> bool:
	return DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--look")

static func quality() -> int:
	if level < 0:
		var f := ConfigFile.new()
		f.load(PREFS)
		level = clampi(int(f.get_value("look", "level", _guess())), 0, 2)
	return level

## The first time the game decides by itself: computers without a graphics card of their own start with Low.
static func _guess() -> int:
	var type := RenderingServer.get_video_adapter_type()
	if RenderingServer.get_video_adapter_vendor().contains("Apple") or type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		return 1
	return 0 if type in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU] or not strong() else 1

static func _keep(key: String, value: Variant) -> void:
	var f := ConfigFile.new()
	f.load(PREFS)
	f.set_value("look", key, value)
	f.save(PREFS)

static func choose(q: int, tree: SceneTree) -> void:
	level = q
	_keep("level", q)
	apply(tree.root)
	tree.call_group("harbor", "again")

static func full() -> bool:
	var f := ConfigFile.new()
	f.load(PREFS)
	return bool(f.get_value("look", "full", false))

static func set_full(on: bool) -> void:
	_keep("full", on)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)

## What belongs to the whole window: sharpness, smooth edges and the size of the shadow picture.
static func apply(v: Viewport) -> void:
	var q := quality()
	v.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if strong() and q == 0 else Viewport.SCALING_3D_MODE_BILINEAR
	v.scaling_3d_scale = [0.67, 1.0, 1.0][q]
	v.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_4X, Viewport.MSAA_4X][q]
	v.mesh_lod_threshold = [4.0, 1.0, 0.7][q]
	v.anisotropic_filtering_level = [Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X][q]
	RenderingServer.directional_shadow_atlas_set_size([1536, 4096, 4096][q], q == 0)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])

static func strong() -> bool:       # the better way of drawing; old computers fall back to the simple one
	return RenderingServer.get_current_rendering_method() == "forward_plus"

static func environment() -> Environment:
	var e := Environment.new()
	var q := quality()
	var s := Sky.new()
	var p := PanoramaSkyMaterial.new()
	p.panorama = load(DAY)
	p.energy_multiplier = SKY
	s.sky_material = p
	s.radiance_size = Sky.RADIANCE_SIZE_128 if q == 0 else Sky.RADIANCE_SIZE_256
	e.sky = s
	e.background_mode = Environment.BG_SKY
	e.sky_rotation.y = TURN
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = 1.25
	e.tonemap_white = 6.0
	e.fog_enabled = true
	e.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	e.fog_density = 0.0011
	e.fog_light_color = Color("b4c4d6")
	e.fog_sky_affect = 0.0
	e.fog_sun_scatter = 0.15
	e.glow_enabled = q > 0
	e.glow_intensity = 0.35
	e.glow_strength = 0.9
	e.glow_bloom = 0.03
	e.glow_hdr_threshold = 1.2
	e.adjustment_enabled = true
	e.adjustment_contrast = 1.06
	e.adjustment_saturation = 0.95
	if strong():                       # this way of drawing makes everything paler
		e.tonemap_exposure = 1.12
		e.adjustment_contrast = 1.14
		e.adjustment_saturation = 1.06
		e.ssao_enabled = q > 0
		e.ssao_radius = 1.4
		e.ssao_intensity = 2.6
		e.ssao_power = 1.4
		e.ssil_enabled = q > 1
		e.ssil_intensity = 0.8
	return e

## Where the sun stands: the same place as in the sky picture.
static func sun_way() -> Vector3:
	return Vector3(-0.375, 0.743, 0.554).normalized()

static func sun() -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.basis = Basis.looking_at(-sun_way(), Vector3.UP)
	l.light_color = Color(1.0, 0.93, 0.82)
	l.light_energy = SUN
	l.light_angular_distance = 0.5 if quality() > 0 else 0.0
	l.shadow_enabled = true
	l.shadow_bias = 0.03
	l.shadow_normal_bias = 1.0
	l.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][quality()]
	l.directional_shadow_max_distance = [35.0, 60.0, 90.0][quality()]
	l.directional_shadow_blend_splits = quality() > 1
	return l

## The endless storm, deep under the islands: a round field of cloud hills, fine in the middle and rough far away.
static func storm() -> MeshInstance3D:
	var rings: int = [60, 110, 160][quality()]
	var n: int = [120, 200, 300][quality()]
	var pts := PackedVector3Array()
	var ids := PackedInt32Array()
	for j in rings + 1:
		var d := 1700.0 * pow(float(j) / rings, 2.3)
		for i in n:
			pts.append(Vector3(cos(TAU * i / n) * d, 0, sin(TAU * i / n) * d))
	for j in rings:
		for i in n:
			var q := j * n + i
			var w := j * n + (i + 1) % n
			ids.append_array(PackedInt32Array([q, q + n, w, w, q + n, w + n]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pts
	a[Mesh.ARRAY_INDEX] = ids
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var s := ShaderMaterial.new()
	s.shader = load("res://assets/shaders/storm.gdshader")
	s.set_shader_parameter("noise", load("res://assets/world/noise.png"))
	s.set_shader_parameter("heaps", load("res://assets/world/puffs.png"))
	s.set_shader_parameter("sky", load(DAY))
	s.set_shader_parameter("sky_light", SKY)
	s.set_shader_parameter("sun_dir", sun_way())
	s.set_shader_parameter("fine", 0.0 if quality() == 0 else 1.0)
	s.set_shader_parameter("deep", 0.62 if strong() else 0.74)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = s
	m.position.y = -52.0
	m.custom_aabb = AABB(Vector3(-1700, -30, -1700), Vector3(3400, 60, 3400))
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
