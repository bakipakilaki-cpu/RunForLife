class_name Splash
extends Control
## The PB Studios logo intro shown once when the game starts (about 6 seconds, plays to the end).
## A thin light gathers in the dark, the logo pops in with a flash and a shock ring, the studio name
## writes itself, a shine runs over the logo, then everything fades to the menu.
## The music is assets/audio/intro.ogg (tools/make_audio.py, mu_intro); HIT matches INTRO_HIT there.

signal finished
signal still                       # the logo and the name are complete: the lobby may be built behind them

const HIT := 1.5
const STILL := 4.3
const FADE_START := 5.35
const FADE_END := 6.05
const END := 6.35
const GOLD := Color(1.0, 0.62, 0.25)
const HOT := Color(1.0, 0.86, 0.6)

var shot_dir := ""                 # debug: save frames here (main.gd --introshots=dir)
var _shots := [0.9, 1.45, 1.56, 1.75, 2.3, 3.0, 3.3, 4.6, 5.8]

var _t := -1.0
var _player: AudioStreamPlayer
var _root: Control
var _fx: Control
var _logo: TextureRect
var _word: Control
var _flash: ColorRect
var _glow_tex: GradientTexture2D
var _line_tex: GradientTexture2D
var _f_bold: Font
var _f_light: Font
var _embers := []
var _burst_done := false
var _done := false
var _bg: ColorRect
var _still_sent := false
var _spawn_acc := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.016, 0.014, 0.016)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_bg = bg
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fx.material = add
	_fx.draw.connect(_draw_fx)
	_root.add_child(_fx)
	_logo = TextureRect.new()
	_logo.texture = load("res://assets/ui/pb_mark.svg")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := ShaderMaterial.new()
	sh.shader = _shine_shader()
	_logo.material = sh
	_logo.modulate.a = 0.003           # drawn from the first frame so the shader is ready at the hit
	_root.add_child(_logo)
	_word = Control.new()
	_word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_word.draw.connect(_draw_word)
	_root.add_child(_word)
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 0.93, 0.8, 0.0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)

	_glow_tex = GradientTexture2D.new()
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_glow_tex.width = 256
	_glow_tex.height = 256
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 0.9, 0.7, 1), Color(1, 0.62, 0.25, 0.6), Color(0.9, 0.3, 0.08, 0.15), Color(0, 0, 0, 0)])
	_glow_tex.gradient = g
	_line_tex = GradientTexture2D.new()
	_line_tex.width = 512
	_line_tex.height = 4
	var lg := Gradient.new()
	lg.offsets = PackedFloat32Array([0.0, 0.35, 0.5, 0.65, 1.0])
	lg.colors = PackedColorArray([Color(1, 0.5, 0.15, 0), Color(1, 0.62, 0.25, 0.7), Color(1, 0.95, 0.85, 1), Color(1, 0.62, 0.25, 0.7), Color(1, 0.5, 0.15, 0)])
	_line_tex.gradient = lg

	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(["Inter", "Helvetica Neue", "Segoe UI", "Arial", "sans-serif"])
	bold.font_weight = 800
	_f_bold = bold
	var light := SystemFont.new()
	light.font_names = PackedStringArray(["Inter", "Helvetica Neue", "Segoe UI", "Arial", "sans-serif"])
	light.font_weight = 500
	_f_light = light

	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	_player.stream = load("res://assets/audio/intro.ogg")
	add_child(_player)
	for i in 26:
		_spawn_ember(true)
	_start.call_deferred()

func _start() -> void:
	# let the window settle for two frames so the timing (and the music) start together
	await get_tree().process_frame
	await get_tree().process_frame
	_t = 0.0
	if _player.stream:
		_player.play()

func _shine_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type canvas_item;
uniform float sweep = -1.0;
uniform float heat = 0.0;
void fragment() {
	float d = (UV.x + UV.y * 0.55) - sweep;
	float band = exp(-d * d * 70.0);
	COLOR.rgb += (band * 0.9 + heat) * COLOR.a;
}
"""
	return s

func _process(delta: float) -> void:
	if _t < 0.0 or _done:
		return
	_t += minf(delta, 0.05)            # building the lobby may hold one frame: the logo then waits, it never jumps
	var t := _t
	if t >= STILL and not _still_sent:
		_still_sent = true
		still.emit()
	var W := size.x
	var H := size.y
	var c := Vector2(W * 0.5, H * 0.43)
	var u := t - HIT

	# the logo: hidden until the hit, then pops in with a small spring and a shake, white-hot, cooling down
	var ls := H * 0.22
	var sc := 1.0
	var shake := Vector2.ZERO
	if u >= 0.0:
		sc = 1.0 + 0.5 * exp(-8.0 * u) * cos(11.0 * u)
		shake = Vector2(sin(u * 93.0), cos(u * 71.0)) * H * 0.008 * exp(-u / 0.12)
		_logo.modulate.a = clampf(u / 0.06, 0.0, 1.0)
	_logo.size = Vector2(ls, ls)
	_logo.pivot_offset = _logo.size * 0.5
	_logo.position = c - _logo.size * 0.5 + shake
	_logo.scale = Vector2(sc, sc)
	var mat: ShaderMaterial = _logo.material
	mat.set_shader_parameter("heat", 0.9 * exp(-maxf(u, 0.0) / 0.22) if u >= 0.0 else 0.0)
	mat.set_shader_parameter("sweep", lerpf(-0.5, 1.8, clampf((u - 1.25) / 0.8, 0.0, 1.0)))

	_flash.color.a = 0.75 * exp(-u / 0.08) if u >= 0.0 else 0.0
	if u >= 0.0 and not _burst_done:
		_burst_done = true
		for i in 80:
			_spawn_burst(c)
	_root.modulate.a = 1.0 - smoothstep(FADE_START, FADE_END, t)
	_bg.color.a = 1.0 - smoothstep(FADE_START + 0.15, END, t)     # the lobby appears through it
	# the music fades with the picture, so it never stops with a click when the menu takes over
	_player.volume_db = linear_to_db(maxf(1.0 - smoothstep(FADE_START + 0.2, END, t), 0.001))

	_spawn_acc += delta * 16.0
	while _spawn_acc >= 1.0:
		_spawn_acc -= 1.0
		_spawn_ember(false)
	for e in _embers:
		e.age += delta
		e.v *= pow(e.drag, delta)
		e.v.y -= e.lift * delta
		e.p += e.v * delta + Vector2(sin(e.age * e.wob + e.ph) * 12.0 * delta, 0.0)
	_embers = _embers.filter(func(e): return e.age < e.life)
	_fx.queue_redraw()
	_word.queue_redraw()

	if shot_dir != "" and not _shots.is_empty() and t >= _shots[0]:
		var at: float = _shots.pop_front()
		get_viewport().get_texture().get_image().save_png("%s/intro_%04d.png" % [shot_dir, int(at * 1000)])
	if t >= END:
		_done = true
		_player.stop()
		finished.emit()

func _spawn_ember(anywhere: bool) -> void:
	var W := size.x if size.x > 0 else 1920.0
	var H := size.y if size.y > 0 else 1080.0
	var y := randf_range(H * 0.3, H * 1.05) if anywhere else H * randf_range(0.95, 1.08)
	_embers.append({"p": Vector2(randf() * W, y), "v": Vector2(randf_range(-8, 8), -randf_range(18, 55) * H / 1080.0),
		"age": randf_range(0.0, 2.0) if anywhere else 0.0, "life": randf_range(3.5, 7.0), "r": randf_range(1.0, 2.6) * H / 1080.0,
		"drag": 1.0, "lift": 0.0, "wob": randf_range(1.0, 2.5), "ph": randf() * TAU, "hot": false})

func _spawn_burst(c: Vector2) -> void:
	var H := size.y
	var a := randf() * TAU
	var sp := randf_range(0.15, 0.75) * H
	_embers.append({"p": c + Vector2(cos(a), sin(a)) * H * 0.05, "v": Vector2(cos(a), sin(a) * 0.75) * sp,
		"age": 0.0, "life": randf_range(0.6, 1.6), "r": randf_range(1.2, 3.2) * H / 1080.0,
		"drag": 0.12, "lift": H * 0.04, "wob": 0.0, "ph": 0.0, "hot": true})

func _draw_fx() -> void:
	var t := _t
	if t < 0.0:
		return
	var W := size.x
	var H := size.y
	var c := Vector2(W * 0.5, H * 0.43)
	var u := t - HIT
	var fade := 1.0 - smoothstep(FADE_START, FADE_END, t)
	# embers
	for e in _embers:
		var k: float = e.age / e.life
		var al := sin(PI * clampf(k, 0.0, 1.0)) * (0.9 if e.hot else 0.55) * fade * clampf(t / 0.6, 0.0, 1.0)
		var col := HOT if e.hot and k < 0.35 else GOLD
		_fx.draw_circle(e.p, e.r * 3.2, Color(col.r, col.g * 0.8, col.b * 0.6, al * 0.12))
		_fx.draw_circle(e.p, e.r, Color(col.r, col.g, col.b, al))
	# the gathering line of light before the hit
	if t > 0.2 and u < 0.25:
		var grow := ease(clampf((t - 0.2) / 1.3, 0.0, 1.0), 0.35)
		var w := W * (0.08 + 0.55 * grow)
		var al := (0.15 + 0.85 * grow) if u < 0.0 else exp(-u / 0.05)
		if u >= 0.0:
			w = lerpf(w, W * 1.2, clampf(u / 0.12, 0.0, 1.0))
		var th := maxf(2.0, H * 0.0025)
		_fx.draw_texture_rect(_line_tex, Rect2(c.x - w * 0.5, c.y - th * 0.5, w, th), false, Color(1, 1, 1, al))
		_fx.draw_texture_rect(_glow_tex, Rect2(c.x - w * 0.5, c.y - H * 0.03, w, H * 0.06), false, Color(1, 1, 1, al * 0.35))
	# glow building up in the middle, then the big flash glow
	var gl := 0.0
	var gr := H * 0.25
	if u < 0.0:
		gl = 0.5 * smoothstep(0.7, HIT, t)
		gr = H * lerpf(0.12, 0.3, smoothstep(0.7, HIT, t))
	else:
		gl = 0.25 + 0.75 * exp(-u / 0.35)
		gr = H * lerpf(0.5, 1.1, 1.0 - exp(-u / 0.4))
		gl *= fade
	if gl > 0.003:
		_fx.draw_texture_rect(_glow_tex, Rect2(c - Vector2(gr, gr), Vector2(gr, gr) * 2.0), false, Color(1, 1, 1, gl))
	# shock rings
	for k in 2:
		var uu := u - k * 0.13
		if uu > 0.0 and uu < 1.3:
			var p := uu / 1.3
			var r := H * (0.07 + 0.6 * (1.0 - pow(1.0 - p, 3.0)))
			var al := (0.85 - 0.35 * k) * pow(1.0 - p, 1.6)
			_fx.draw_arc(c, r, 0.0, TAU, 160, Color(1, 0.75, 0.4, al), maxf(1.0, H * 0.006 * (1.0 - p)), true)

func _draw_word() -> void:
	var u := _t - HIT
	if u < 0.4:
		return
	var W := size.x
	var H := size.y
	var fs := int(H * 0.054)
	var base_y := H * 0.43 + H * 0.11 + H * 0.05 + fs * 0.72
	# "PB" bold and tight, "STUDIOS" lighter and widely spaced, centred together
	var letters := []
	var x := 0.0
	for ch in "PB":
		var w := _f_bold.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		letters.append([ch, x, _f_bold, Color(1, 0.97, 0.92)])
		x += w + fs * 0.04
	x += fs * 0.42
	for ch in "STUDIOS":
		var w := _f_light.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		letters.append([ch, x, _f_light, Color(0.86, 0.84, 0.8)])
		x += w + fs * 0.3
	x -= fs * 0.3
	var x0 := (W - x) * 0.5
	for i in letters.size():
		var L: Array = letters[i]
		var lt := u - 0.5 - i * 0.07
		if lt <= 0.0:
			continue
		var p := clampf(lt / 0.22, 0.0, 1.0)
		var dy := (1.0 - ease(p, 0.3)) * fs * 0.35
		var col: Color = L[3]
		col.a = p
		_word.draw_string(L[2], Vector2(x0 + L[1], base_y + dy), L[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	# the studio line
	var tl := u - 1.6
	if tl > 0.0:
		var tfs := int(H * 0.025)
		var tag := tr("Games made to be played together.")
		var tw := _f_light.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x
		_word.draw_string(_f_light, Vector2((W - tw) * 0.5, base_y + fs * 1.15), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs,
			Color(0.7, 0.66, 0.6, 0.8 * clampf(tl / 0.6, 0.0, 1.0)))
