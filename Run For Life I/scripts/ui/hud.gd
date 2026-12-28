class_name HUD
extends Control
## In-game overlay: health, coins, objective, subtitles, prompts, boss bar, hints, story letterbox, notes, fades.

const AMBER := Color("E8A13A")
const AMBER_L := Color("F6C46A")
const CYAN := Color("7FD6E8")
const TEXT := Color("E8E2D4")
const MUTED := Color("8E897E")
const RED := Color("B3412E")
const BG := Color("06080A")

var level: Level
var title_font: Font
var body_font: Font
var dad_bar: ProgressBar
var son_bar: ProgressBar
var dad_name: Label
var son_name: Label
var coin_label: Label
var objective_label: Label
var hint_label: Label
var subtitle_box: VBoxContainer
var prompt_p1: Label
var prompt_p2: Label
var toast_label: Label
var boss_box: Control
var boss_bar: ProgressBar
var boss_name: Label
var fade_rect: ColorRect
var letter_top: ColorRect
var letter_bot: ColorRect
var story_label: Label
var story_who: Label
var skip_label: Label
var note_panel: PanelContainer
var note_title: Label
var note_text: Label
var vignette: ColorRect
var hint_panel: PanelContainer
var hint_text: Label
var _toast_t := 0.0
var _hint_t := 0.0
var _boss: Boss
var marker_layer: Control
var stamina_bar: ProgressBar
var herb_label: Label

static func fonts() -> Array:
	var t := SystemFont.new()
	t.font_names = PackedStringArray(["Cinzel", "Trajan Pro", "Cormorant Garamond", "Georgia", "Times New Roman", "serif"])
	t.font_weight = 600
	var b := SystemFont.new()
	b.font_names = PackedStringArray(["Inter", "Helvetica Neue", "Segoe UI", "Arial", "sans-serif"])
	return [t, b]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("ui")
	var f := fonts()
	title_font = f[0]
	body_font = f[1]
	_build()
	Game.coins_changed.connect(func(n): coin_label.text = str(n))
	Game.objective_changed.connect(_on_objective)
	Game.subtitle.connect(_on_subtitle)
	coin_label.text = str(Game.coins)
	_on_objective(Game.objective)

func bind(l: Level) -> void:
	level = l
	l.toast.connect(show_toast)
	l.boss_started.connect(_on_boss)
	l.boss_ended.connect(func(): boss_box.visible = false)
	l.fade.connect(func(on: bool): _fade(on))
	l.story_started.connect(func(_id): _letterbox(true))
	l.story_line.connect(func(who, text):
		story_who.text = Game.T(who).to_upper()
		story_label.text = Game.T(text))
	l.story_ended.connect(func(): _letterbox(false))
	l.note_opened.connect(_on_note)
	l.dad.health_changed.connect(func(hp, mx): _bar(dad_bar, hp, mx))
	l.son.health_changed.connect(func(hp, mx): _bar(son_bar, hp, mx))
	dad_name.text = l.dad.hero_name().to_upper()
	son_name.text = "LUKA" + ("" if Game.coop else "")
	_bar(dad_bar, l.dad.hp, l.dad.max_hp)
	_bar(son_bar, l.son.hp, l.son.max_hp)
	marker_layer = Control.new()
	marker_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(marker_layer)
	marker_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(marker_layer, 1)
	marker_layer.draw.connect(_draw_markers)

# ------------------------------------------------------------------ building
func _label(text: String, size: int, color: Color, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font if font else body_font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _make_bar(color: Color, w: float, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(w, h)
	b.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.border_color = Color(1, 1, 1, 0.12)
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = color
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fg)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

func _bar(b: ProgressBar, hp: float, mx: float) -> void:
	b.max_value = mx
	var tw := create_tween()
	tw.tween_property(b, "value", hp, 0.25)

func _build() -> void:
	# vignette for the horror look
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float strength = 0.75;
uniform float hurt = 0.0;
void fragment() {
	vec2 uv = UV - 0.5;
	float v = smoothstep(0.35, 0.85, length(uv * vec2(1.0, 0.85)));
	COLOR = vec4(mix(vec3(0.0), vec3(0.35, 0.0, 0.0), hurt), v * strength + hurt * v * 0.6);
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	vignette.material = sm
	add_child(vignette)
	# health (top left)
	var hb := VBoxContainer.new()
	hb.position = Vector2(36, 28)
	hb.add_theme_constant_override("separation", 4)
	add_child(hb)
	dad_name = _label("STEFAN", 15, TEXT, title_font)
	hb.add_child(dad_name)
	dad_bar = _make_bar(RED.lightened(0.05), 300, 10)
	hb.add_child(dad_bar)
	stamina_bar = _make_bar(Color(0.78, 0.7, 0.45), 300, 4)
	hb.add_child(stamina_bar)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	hb.add_child(sp)
	son_name = _label("LUKA", 12, MUTED, title_font)
	hb.add_child(son_name)
	son_bar = _make_bar(Color(0.55, 0.32, 0.25), 200, 7)
	hb.add_child(son_bar)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 8)
	hb.add_child(cr)
	var coin_icon := _label("◉", 16, AMBER)
	cr.add_child(coin_icon)
	coin_label = _label("0", 16, AMBER_L, title_font)
	cr.add_child(coin_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(18, 0)
	cr.add_child(gap)
	herb_label = _label("", 15, Color(0.6, 0.85, 0.55), title_font)
	cr.add_child(herb_label)
	# objective (top right)
	var ob := VBoxContainer.new()
	ob.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	ob.position = Vector2(-460, 28)
	ob.custom_minimum_size = Vector2(420, 0)
	ob.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(ob)
	objective_label = _label("", 16, TEXT)
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.custom_minimum_size = Vector2(420, 0)
	ob.add_child(objective_label)
	hint_label = _label("", 12, MUTED)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.custom_minimum_size = Vector2(420, 0)
	ob.add_child(hint_label)
	# toast (upper middle)
	toast_label = _label("", 20, AMBER_L, title_font)
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.custom_minimum_size = Vector2(900, 0)
	toast_label.position = Vector2(-450, 120)
	toast_label.modulate.a = 0.0
	add_child(toast_label)
	# boss bar
	boss_box = VBoxContainer.new()
	boss_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	boss_box.position = Vector2(-360, -150)
	boss_box.custom_minimum_size = Vector2(720, 0)
	boss_box.visible = false
	add_child(boss_box)
	boss_name = _label("", 18, TEXT, title_font)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_box.add_child(boss_name)
	boss_bar = _make_bar(Color(0.55, 0.08, 0.06), 720, 9)
	boss_box.add_child(boss_bar)
	# subtitles
	subtitle_box = VBoxContainer.new()
	subtitle_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	subtitle_box.position = Vector2(-500, -100)
	subtitle_box.custom_minimum_size = Vector2(1000, 0)
	subtitle_box.alignment = BoxContainer.ALIGNMENT_END
	subtitle_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(subtitle_box)
	# prompts
	prompt_p1 = _label("", 17, TEXT)
	prompt_p1.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_p1.position = Vector2(-300, -200)
	prompt_p1.custom_minimum_size = Vector2(600, 0)
	prompt_p1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(prompt_p1)
	prompt_p2 = _label("", 15, CYAN)
	prompt_p2.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_p2.position = Vector2(-300, -230)
	prompt_p2.custom_minimum_size = Vector2(600, 0)
	prompt_p2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(prompt_p2)
	# hint panel
	hint_panel = _panel()
	hint_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	hint_panel.position = Vector2(-440, -60)
	hint_panel.custom_minimum_size = Vector2(400, 0)
	hint_panel.visible = false
	add_child(hint_panel)
	var hv := VBoxContainer.new()
	hint_panel.add_child(hv)
	hv.add_child(_label("HINT", 14, AMBER, title_font))
	hint_text = _label("", 15, TEXT)
	hint_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_text.custom_minimum_size = Vector2(370, 0)
	hv.add_child(hint_text)
	# story letterbox
	letter_top = ColorRect.new()
	letter_top.color = Color.BLACK
	letter_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	letter_top.custom_minimum_size = Vector2(0, 0)
	letter_top.size = Vector2(0, 0)
	letter_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(letter_top)
	letter_bot = ColorRect.new()
	letter_bot.color = Color.BLACK
	letter_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	letter_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(letter_bot)
	story_who = _label("", 14, AMBER, title_font)
	story_who.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	story_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_who.custom_minimum_size = Vector2(1100, 0)
	story_who.position = Vector2(-550, -118)
	story_who.visible = false
	add_child(story_who)
	story_label = _label("", 22, TEXT)
	story_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	story_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_label.custom_minimum_size = Vector2(1100, 0)
	story_label.position = Vector2(-550, -94)
	story_label.visible = false
	add_child(story_label)
	skip_label = _label("", 12, MUTED)
	skip_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	skip_label.position = Vector2(-420, -34)
	skip_label.custom_minimum_size = Vector2(390, 0)
	skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_label.visible = false
	add_child(skip_label)
	# note
	note_panel = _panel()
	note_panel.set_anchors_preset(Control.PRESET_CENTER)
	note_panel.custom_minimum_size = Vector2(620, 0)
	note_panel.position = Vector2(-310, -160)
	note_panel.visible = false
	add_child(note_panel)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 14)
	note_panel.add_child(nv)
	note_title = _label("", 20, AMBER_L, title_font)
	nv.add_child(note_title)
	note_text = _label("", 17, TEXT, title_font)
	note_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_text.custom_minimum_size = Vector2(580, 0)
	nv.add_child(note_text)
	nv.add_child(_label("Press any button to close", 12, MUTED))
	# fade
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 0)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade_rect)

func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.035, 0.04, 0.92)
	sb.border_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.35)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(22)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

# ------------------------------------------------------------------ events
func _on_objective(text: String) -> void:
	objective_label.text = Game.T(text)
	if text != "":
		objective_label.modulate = Color(1, 0.85, 0.5)
		var tw := create_tween()
		tw.tween_property(objective_label, "modulate", Color.WHITE, 1.5)

func _on_subtitle(who: String, text: String, secs: float) -> void:
	if not Game.settings.subtitles or (level and level.in_story()):
		return
	var l := _label("", 19, TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(1000, 0)
	l.text = text
	var col := CYAN if who == "Luka" else (AMBER_L if who in ["Stefan", "Dad"] else TEXT)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.custom_minimum_size = Vector2(1000, 0)
	rt.add_theme_font_override("normal_font", body_font)
	rt.add_theme_font_size_override("normal_font_size", 19)
	rt.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	rt.add_theme_constant_override("shadow_outline_size", 6)
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.text = "[center][color=#%s]%s:[/color] %s[/center]" % [col.to_html(false), Game.T(who).to_upper(), Game.T(text)]
	subtitle_box.add_child(rt)
	while subtitle_box.get_child_count() > 3:
		var old_line := subtitle_box.get_child(0)
		subtitle_box.remove_child(old_line)
		old_line.queue_free()
	get_tree().create_timer(secs).timeout.connect(func():
		if is_instance_valid(rt):
			var tw := rt.create_tween()
			tw.tween_property(rt, "modulate:a", 0.0, 0.4)
			tw.tween_callback(rt.queue_free))
	l.queue_free()

func show_toast(text: String, secs := 4.0) -> void:
	toast_label.text = Game.T(text)
	_toast_t = secs
	var tw := create_tween()
	tw.tween_property(toast_label, "modulate:a", 1.0, 0.4)

func _on_boss(b: Boss) -> void:
	_boss = b
	boss_box.visible = true
	boss_name.text = Game.T(b.display_name)
	boss_bar.max_value = b.max_hp
	boss_bar.value = b.max_hp
	b.boss_hp.connect(func(hp, mx): _bar(boss_bar, hp, mx))

func _fade(on: bool) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0 if on else 0.0, 1.2)

func _letterbox(on: bool) -> void:
	var h := size.y * 0.12 if on else 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(letter_top, "size:y", h, 0.6)
	tw.tween_property(letter_bot, "size:y", h, 0.6)
	tw.tween_property(letter_bot, "position:y", size.y - h, 0.6)
	story_label.visible = on
	story_who.visible = on
	skip_label.visible = on
	story_label.text = ""
	story_who.text = ""
	skip_label.text = tr("%s next     %s skip story") % [Inputs.label(0, "jump"), Inputs.label(0, "interact")]

func _on_note(title: String, text: String) -> void:
	note_title.text = Game.T(title)
	note_text.text = Game.T(text)
	note_panel.visible = true
	get_tree().paused = true
	set_process_input(true)

func _input(event: InputEvent) -> void:
	if note_panel.visible and event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton):
		note_panel.visible = false
		get_tree().paused = false
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			var tw := create_tween()
			tw.tween_property(toast_label, "modulate:a", 0.0, 0.6)
	if level == null or level.dad == null:
		return
	# prompts
	prompt_p1.text = _prompt_for(level.dad)
	prompt_p2.text = _prompt_for(level.son) if Game.coop else ""
	# hint availability
	if Game.settings.hints:
		if Game.hint_is_ready():
			hint_label.text = Game.T("Hint ready  (" + Inputs.label(0, "hint") + ")") if Game.hint_text != "" else ""
		else:
			var w := int(Game.hint_wait())
			hint_label.text = tr("Next hint in %d:%02d") % [w / 60, w % 60]
	else:
		hint_label.text = ""
	if Inputs.just_pressed(0, "hint") or (Game.coop and Inputs.just_pressed(1, "hint")):
		_show_hint()
	if _hint_t > 0.0:
		_hint_t -= delta
		if _hint_t <= 0.0:
			hint_panel.visible = false
	if marker_layer:
		marker_layer.queue_redraw()
	# stamina and herbs
	if stamina_bar:
		stamina_bar.max_value = level.dad.max_stamina
		stamina_bar.value = level.dad.stamina
		stamina_bar.modulate = Color(1, 0.45, 0.35) if level.dad.winded > 0.0 else Color.WHITE
	if herb_label:
		herb_label.text = "✚ %d   %s" % [Game.herbs, Inputs.label(0, "heal")]
	# hurt vignette
	var hurt := clampf(1.0 - level.dad.hp / maxf(level.dad.max_hp, 1.0) - 0.35, 0.0, 0.65)
	(vignette.material as ShaderMaterial).set_shader_parameter("hurt", hurt)
	Audio.heartbeat(hurt > 0.25 and not level.dad.is_down())

# ------------------------------------------------------------------ where is Luka?
func _draw_markers() -> void:
	## A marker on the partner when he is down (always, through rock) or when he called you (F).
	if level == null or level.cams.is_empty():
		return
	var views := 2 if Game.coop else 1
	var full := marker_layer.size
	for k in views:
		var viewer: Hero = level.dad if k == 0 else level.son
		var other: Hero = viewer.partner
		if other == null or k >= level.cams.size():
			continue
		var down := other.is_down()
		var pinged := level.ping_t > 0.0 and level.ping_from == other
		if not down and not pinged:
			continue
		var cam: Camera3D = level.cams[k].cam
		var rect := Rect2(Vector2(full.x * 0.5 * k, 0), Vector2(full.x / views, full.y))
		var vp_size := Vector2(cam.get_viewport().get_visible_rect().size)
		var world_p := other.global_position + Vector3.UP * (0.6 if down else 2.1)
		var dist := viewer.global_position.distance_to(other.global_position)
		var behind := cam.is_position_behind(world_p)
		var sp := cam.unproject_position(world_p) / vp_size * rect.size
		var center := rect.size * 0.5
		var pad := 70.0
		var on_screen := not behind and sp.x > pad and sp.x < rect.size.x - pad and sp.y > pad and sp.y < rect.size.y - pad
		if not on_screen:
			var dir := (sp - center)
			if behind:
				dir = -dir
			if dir.length() < 1.0:
				dir = Vector2(0, 1)
			var lim := (center - Vector2(pad, pad))
			var sc := minf(lim.x / maxf(absf(dir.x), 0.001), lim.y / maxf(absf(dir.y), 0.001))
			sp = center + dir * sc
		var p := rect.position + sp
		var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.008)
		var col := Color(0.92, 0.25, 0.18, pulse) if down else Color(AMBER_L, 0.95)
		var who := other.hero_name().to_upper()
		var line := (tr("%s IS DOWN") % who) if down else who
		# diamond with a ring
		var r := 11.0
		marker_layer.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)
		marker_layer.draw_arc(p, r + 6.0, 0, TAU, 32, Color(col, col.a * 0.6), 2.0)
		if not on_screen:
			var d := (p - (rect.position + center)).normalized()
			var tip := p + d * (r + 16.0)
			marker_layer.draw_colored_polygon(PackedVector2Array([tip, tip - d * 12.0 + d.orthogonal() * 8.0, tip - d * 12.0 - d.orthogonal() * 8.0]), col)
		var txt := "%s  ·  %d m" % [line, int(round(dist))]
		var fs := 16
		var tw := body_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tp := p + Vector2(-tw * 0.5, r + 26.0)
		tp.x = clampf(tp.x, rect.position.x + 8.0, rect.end.x - tw - 8.0)
		tp.y = minf(tp.y, rect.end.y - 10.0)
		marker_layer.draw_string(body_font, tp + Vector2(1, 1), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.8))
		marker_layer.draw_string(body_font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, 1.0))

func _prompt_for(h: Hero) -> String:
	if h.state == "cutscene" or level.in_story():
		return ""
	var p := h.player
	if h.partner and h.partner.state == "down" and h.global_position.distance_to(h.partner.global_position) < 2.2:
		return "%s  %s" % [Game.T(Inputs.label(p, "interact")), tr("Help %s up" % h.partner.hero_name())]
	if h.state == "move":
		var z = level.climb_zone_at(h.global_position, Vector3.ZERO)
		if z and not h.is_son:
			return tr("%s  Climb") % Game.T(Inputs.label(p, "jump"))
	var it = level.interactable_near(h)
	if it:
		var pr: String = it.prompt
		var txt := tr("Read: ") + tr(pr.trim_prefix("Read: ")) if pr.begins_with("Read: ") else tr(pr)
		return "%s  %s" % [Game.T(Inputs.label(p, "interact")), txt]
	if h.state == "down":
		return tr("Down! Wait for help...")
	return ""

var shop: Control

func open_shop() -> void:
	if shop:
		return
	shop = load("res://scripts/ui/shop.gd").new()
	add_child(shop)
	get_tree().paused = true
	Inputs.gameplay = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	shop.closed.connect(func():
		shop.queue_free()
		shop = null
		get_tree().paused = false
		Inputs.gameplay = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)

func _show_hint() -> void:
	if Game.hint_text == "":
		hint_text.text = "Nothing to hint right now. Keep going."
	elif Game.hint_is_ready():
		Game.use_hint()
		hint_text.text = Game.T(Game.hint_text)
		if Game.hint_target != Vector3.ZERO:
			level.hint_marker(Game.hint_target)
	else:
		var w := int(Game.hint_wait())
		hint_text.text = tr("You can get one hint per hour. Next one in %d min.") % ceili(w / 60.0)
	hint_panel.visible = true
	_hint_t = 8.0
