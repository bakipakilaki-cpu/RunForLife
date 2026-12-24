extends Node
## Material library. Characters come from Blender with plainly named materials;
## dress() swaps each one for a realistic material (scanned textures, skin with subsurface scattering, hair cards).

const TEX := "res://assets/polyhaven/textures/%s/%s.jpg"
var _cache := {}
var _tex := {}
var pores: NoiseTexture2D
var mottle: NoiseTexture2D
var macro: NoiseTexture2D
var hair_tex: Texture2D

func _ready() -> void:
	pores = NoiseTexture2D.new()
	pores.width = 512
	pores.height = 512
	pores.seamless = true
	pores.as_normal_map = true
	pores.bump_strength = 2.2
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_CELLULAR
	n.frequency = 0.09
	n.fractal_octaves = 2
	pores.noise = n
	mottle = NoiseTexture2D.new()
	mottle.width = 512
	mottle.height = 512
	mottle.seamless = true
	var n2 := FastNoiseLite.new()
	n2.frequency = 0.012
	n2.fractal_octaves = 5
	mottle.noise = n2
	var g := Gradient.new()
	g.set_color(0, Color(0.55, 0.5, 0.48))
	g.set_color(1, Color(1.15, 1.08, 1.0))
	mottle.color_ramp = g
	macro = NoiseTexture2D.new()
	macro.width = 256
	macro.height = 256
	macro.seamless = true
	var n3 := FastNoiseLite.new()
	n3.frequency = 0.03
	n3.fractal_octaves = 4
	macro.noise = n3
	if ResourceLoader.exists("res://assets/characters/hair_strands.png"):
		hair_tex = load("res://assets/characters/hair_strands.png")

func tex(id: String, kind: String) -> Texture2D:
	var key := id + "/" + kind
	if not _tex.has(key):
		var path := TEX % [id, kind]
		_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex[key]

func pbr(id: String, tint := Color.WHITE, uv := 2.0, rough := 1.0, metal := 0.0, triplanar := false) -> StandardMaterial3D:
	var key := "pbr:%s:%s:%s:%s:%s:%s" % [id, tint.to_html(), uv, rough, metal, triplanar]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(id, "diff")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = tex(id, "nor")
	m.normal_scale = 1.0
	m.ao_enabled = true
	m.ao_texture = tex(id, "arm")
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.5
	m.roughness_texture = tex(id, "arm")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = rough
	if metal > 0.0:
		m.metallic_texture = tex(id, "arm")
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.metallic = metal
	m.uv1_scale = Vector3(uv, uv, uv)
	if triplanar:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m

func plain(color: Color, rough := 0.7, metal := 0.0, emit := Color.BLACK, energy := 0.0) -> StandardMaterial3D:
	var key := "plain:%s:%s:%s:%s:%s" % [color.to_html(), rough, metal, emit.to_html(), energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = energy
	_cache[key] = m
	return m

func skin(color: Color, monster := false, wet := 0.0) -> StandardMaterial3D:
	var key := "skin:%s:%s:%s" % [color.to_html(), monster, wet]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.52 - wet * 0.4
	m.metallic_specular = 0.45 + wet * 0.3
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.18 if monster else 0.32
	m.subsurf_scatter_skin_mode = true
	m.normal_enabled = true
	m.normal_texture = pores
	m.normal_scale = 0.35 if not monster else 0.9
	m.uv1_scale = Vector3(18, 18, 18)
	m.detail_enabled = true
	m.detail_albedo = mottle
	m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_1
	m.rim_enabled = monster
	m.rim = 0.25
	m.rim_tint = 0.6
	_cache[key] = m
	return m

func hair(color: Color, alpha_cut := 0.42) -> StandardMaterial3D:
	var key := "hair:%s" % color.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.albedo_texture = hair_tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = alpha_cut
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.5
	m.metallic_specular = 0.35
	m.backlight_enabled = true
	m.backlight = Color(0.25, 0.18, 0.12)
	_cache[key] = m
	return m

func eye_white() -> StandardMaterial3D:
	var m := plain(Color(0.86, 0.83, 0.78), 0.08)
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.05
	return m

func glow(color: Color, energy := 5.0) -> StandardMaterial3D:
	return plain(color, 0.3, 0.0, color, energy)

func by_name(n: String) -> Material:
	match n:
		"skin_vuk": return skin(Color(0.80, 0.62, 0.50))
		"skin_stefan": return skin(Color(0.84, 0.66, 0.54))
		"skin_luka": return skin(Color(0.88, 0.70, 0.58))
		"ghoul_skin": return skin(Color(0.55, 0.58, 0.50), true, 0.3)
		"crawler_skin": return skin(Color(0.72, 0.70, 0.66), true, 0.2)
		"shade_skin": return skin(Color(0.25, 0.26, 0.28), true)
		"warden_skin": return skin(Color(0.42, 0.40, 0.37), true)
		"foreman_skin": return skin(Color(0.45, 0.45, 0.37), true, 0.2)
		"weeper_skin": return skin(Color(0.86, 0.84, 0.80), true, 0.15)
		"drip_skin": return skin(Color(0.04, 0.04, 0.05), true, 0.9)
		"eye_white": return eye_white()
		"iris_brown": return plain(Color(0.26, 0.15, 0.08), 0.15)
		"iris_gray": return plain(Color(0.32, 0.40, 0.44), 0.15)
		"pupil": return plain(Color(0.01, 0.01, 0.01), 0.05)
		"hair_dark": return hair(Color(0.12, 0.09, 0.075))
		"hair_brown": return hair(Color(0.27, 0.18, 0.11))
		"hair_black": return hair(Color(0.03, 0.03, 0.03))
		"fur_cards": return hair(Color(0.32, 0.25, 0.19), 0.35)
		"fur": return pbr("caban", Color(0.30, 0.24, 0.19), 4.0)
		"teeth": return plain(Color(0.72, 0.66, 0.52), 0.35)
		"mouth_dark": return plain(Color(0.10, 0.02, 0.02), 0.4)
		"tear": return plain(Color(0.02, 0.01, 0.01), 0.1)
		"leather": return pbr("brown_leather", Color(0.75, 0.62, 0.5), 3.0)
		"leather_dark": return pbr("brown_leather", Color(0.32, 0.26, 0.22), 3.0)
		"sole": return plain(Color(0.08, 0.07, 0.06), 0.85)
		"glove": return pbr("brown_leather", Color(0.22, 0.18, 0.15), 5.0)
		"linen": return pbr("rough_linen", Color(0.62, 0.58, 0.52), 3.0)
		"wool_coat": return pbr("caban", Color(0.42, 0.52, 0.56), 3.0)
		"cloak": return pbr("caban", Color(0.30, 0.27, 0.24), 3.0)
		"pants_dark": return pbr("caban", Color(0.22, 0.23, 0.25), 3.5)
		"pants_brown": return pbr("caban", Color(0.40, 0.34, 0.28), 3.5)
		"tunic": return pbr("hessian_230", Color(0.75, 0.58, 0.40), 3.0)
		"scarf": return pbr("rough_linen", Color(0.62, 0.22, 0.17), 4.0)
		"rag": return pbr("hessian_230", Color(0.42, 0.36, 0.28), 2.5)
		"dress": return pbr("rough_linen", Color(0.50, 0.48, 0.44), 2.0)
		"shade_cloth": return pbr("caban", Color(0.06, 0.07, 0.08), 2.0)
		"warden_robe": return pbr("caban", Color(0.11, 0.12, 0.13), 2.0)
		"warden_trim": return pbr("rusty_metal_02", Color(0.6, 0.55, 0.5), 3.0, 1.0, 0.8)
		"brass": return pbr("rusty_metal_02", Color(1.0, 0.78, 0.45), 4.0, 0.7, 1.0)
		"helmet_metal": return pbr("rusty_metal_02", Color(0.7, 0.68, 0.62), 2.0, 1.0, 0.9)
		"mace_metal": return pbr("rusty_metal_02", Color(0.62, 0.62, 0.62), 3.0, 0.9, 1.0)
		"sword_metal": return pbr("rusty_metal_02", Color(0.8, 0.8, 0.82), 3.0, 0.6, 1.0)
		"sword_blade": return glow(Color(0.5, 0.86, 0.95), 3.5)
		"wood": return pbr("rough_wood", Color(0.85, 0.75, 0.65), 2.0)
		"grip_leather": return pbr("brown_leather", Color(0.3, 0.22, 0.17), 6.0)
		"claw": return plain(Color(0.14, 0.12, 0.09), 0.3)
		"bone": return pbr("rock_face_03", Color(1.15, 1.08, 0.92), 3.0, 0.8)
		"lamp_glow": return glow(Color(1.0, 0.78, 0.45), 8.0)
		"eye_glow_amber": return glow(Color(1.0, 0.72, 0.3), 9.0)
		"eye_glow_cyan": return glow(Color(0.5, 0.88, 1.0), 9.0)
		"eye_glow_white": return glow(Color(0.95, 0.97, 1.0), 7.0)
		"void": return plain(Color(0, 0, 0), 1.0)
		"drip_tar": return plain(Color(0.01, 0.01, 0.012), 0.05)
		"stubble": return hair(Color(0.15, 0.12, 0.1))
	return null

func dress(root: Node, shadows := true) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			var nm := src.resource_name if src else ""
			var rep := by_name(nm)
			if rep:
				m.set_surface_override_material(s, rep)
		if m.name.contains("hairstrands") or m.name.contains("beardstrands") or m.name.contains("brows") or m.name.contains("fur"):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if not shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

# ------------------------------------------------------------------ world
func cave(theme: String) -> ShaderMaterial:
	var key := "cave:" + theme
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/cave.gdshader")
	var wall := "rock_face_03"
	var flo := "rock_ground_02"
	var tint := Color(0.78, 0.74, 0.70)
	var ftint := Color(0.8, 0.76, 0.72)
	var wet := 0.15
	var glow_c := Color.BLACK
	var glow_a := 0.0
	match theme:
		"mine":
			wall = "rock_face_03"; flo = "rock_ground_02"; tint = Color(0.70, 0.62, 0.55); ftint = Color(0.62, 0.56, 0.5); wet = 0.1
		"weep":
			wall = "dark_rock"; flo = "mossy_rock"; tint = Color(0.55, 0.62, 0.70); ftint = Color(0.55, 0.65, 0.62); wet = 0.75
			glow_c = Color(0.2, 0.55, 0.75); glow_a = 0.35
		"bone":
			wall = "rock_face_03"; flo = "dark_rock"; tint = Color(0.72, 0.68, 0.6); ftint = Color(0.6, 0.58, 0.55); wet = 0.2
		"veil":
			wall = "dark_rock"; flo = "rock_ground_02"; tint = Color(0.5, 0.5, 0.6); ftint = Color(0.45, 0.45, 0.52); wet = 0.35
			glow_c = Color(0.45, 0.3, 0.9); glow_a = 0.6
	m.set_shader_parameter("wall_albedo", tex(wall, "diff"))
	m.set_shader_parameter("wall_normal", tex(wall, "nor"))
	m.set_shader_parameter("wall_arm", tex(wall, "arm"))
	m.set_shader_parameter("floor_albedo", tex(flo, "diff"))
	m.set_shader_parameter("floor_normal", tex(flo, "nor"))
	m.set_shader_parameter("floor_arm", tex(flo, "arm"))
	m.set_shader_parameter("macro_noise", macro)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("floor_tint", ftint)
	m.set_shader_parameter("wet", wet)
	m.set_shader_parameter("glow_color", glow_c)
	m.set_shader_parameter("glow_amount", glow_a)
	_cache[key] = m
	return m

func water() -> ShaderMaterial:
	if _cache.has("water"):
		return _cache["water"]
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/water.gdshader")
	m.set_shader_parameter("ripple", pores)
	_cache["water"] = m
	return m
