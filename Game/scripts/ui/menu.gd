extends Control
## The lobby: a live 3D campfire scene in the mine with the two fathers and Luka, plus all start-up menus.

signal start_requested

var view: SubViewport
var stage: Node3D
var cam: Camera3D
var rigs := {}
var root_box: Control
var content: Control
var _t := 0.0
var _focus_hero := ""
var _cam_target := Vector3(-0.75, 1.1, 0)
var _cam_pos := Vector3(-0.85, 1.55, 5.7)
# new-game choices
var _screen := "main"
var _first: Control = null

var choice := {"weapon": "mace", "difficulty": 1, "coop": false, "tutorial": true, "story": true, "slot": 1}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_stage()
	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
void fragment() {
	float l = smoothstep(0.75, 0.0, UV.x);
	float v = smoothstep(0.4, 0.95, length(UV - vec2(0.55, 0.5)));
	COLOR = vec4(0.015, 0.02, 0.025, clamp(l * 0.78 + v * 0.35, 0.0, 0.9));
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	shade.material = sm
	add_child(shade)
	root_box = Control.new()
	root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root_box)
	show_main()
	Online.changed.connect(func():
		if _screen == "main":
			show_main())

# ------------------------------------------------------------------ 3D lobby
func _build_stage() -> void:
	var c := SubViewportContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.stretch = true
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	view = SubViewport.new()
	view.size = Vector2i(get_viewport().get_visible_rect().size)
	view.msaa_3d = Viewport.MSAA_2X
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.scaling_3d_scale = 1.0
	c.add_child(view)
	stage = Node3D.new()
	view.add_child(stage)
	var cave := Cave.new(5)
	var nodes := [
		{"p": Vector3(0, 0, 9), "w": 3.0, "h": 3.5, "r": 1.0},
		{"p": Vector3(0, 0, 5), "w": 6.0, "h": 6.0, "r": 0.9},
		{"p": Vector3(0, 0, 0), "w": 7.5, "h": 7.0, "r": 0.9},
		{"p": Vector3(-1, 0, -6), "w": 5.0, "h": 5.5, "r": 1.0},
		{"p": Vector3(-3, -0.5, -14), "w": 2.8, "h": 3.4, "r": 1.0},
		{"p": Vector3(-4, -0.5, -18), "w": 2.8, "h": 3.4, "r": 1.0},
	]
	cave.sample_path(nodes)
	var res := cave.build_mesh(0, cave.samples.size() - 1, Mats.cave("mine"))
	var mi := MeshInstance3D.new()
	mi.mesh = res.mesh
	stage.add_child(mi)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.34, 0.4)
	env.ambient_light_energy = 0.28
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.ssao_enabled = true
	env.volumetric_fog_enabled = Game.quality() >= 1
	env.volumetric_fog_density = 0.035
	env.volumetric_fog_albedo = Color(0.6, 0.62, 0.66)
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.8
	env.adjustment_contrast = 1.1
	we.environment = env
	stage.add_child(we)
	Props.fire(stage, Vector3(0.2, 0.05, 1.2), 1.1)
	for k in 7:
		var a := TAU * k / 7.0
		Props.model(stage, "rock_07", Vector3(0.2, 0, 1.2) + Vector3(cos(a), 0, sin(a)) * 0.5, randf() * TAU, 0.45)
	Props.hanging_lantern(stage, Vector3(-3.2, 3.0, -2.0))
	Props.mine_frame(stage, Vector3(-1.2, 0, -7.5), Vector3(1, 0, 0), Vector3(0, 0, -1), 4.0, 5.0)
	Props.dust_motes(stage, Vector3(0, 1.5, 0), Vector3(4, 1.5, 4))
	_light_stage()
	Props.model(stage, "wooden_crate_01", Vector3(2.8, 0, -1.5), 0.4, 1.0)
	Props.model(stage, "barrel_03", Vector3(3.4, 0, -0.6), 0.0, 1.0)
	Props.bones_pile(stage, Vector3(-3.5, 0, 1.5), 4)
	var spots := {"stefan": [Vector3(-1.3, 0, 0.2), 0.45], "luka": [Vector3(0.0, 0, -0.75), 0.0]}
	var weapons := {"stefan": choice.weapon, "luka": "sling"}
	var heights := {"stefan": 1.86, "luka": 1.42}
	for id in spots:
		var r := Rig.new()
		stage.add_child(r)
		r.setup(id, "human", weapons[id], heights[id])
		r.position = spots[id][0]
		r.rotation.y = PI + spots[id][1]
		r.look_target = Vector3(0.2, 0.6, 1.2) + Vector3(0, 0.4, 0)
		rigs[id] = r
	cam = Camera3D.new()
	cam.fov = 45
	view.add_child(cam)
	cam.position = _cam_pos
	cam.look_at(_cam_target)

## The lobby is a cave, but nobody should sit in the dark: the fire lights the faces, cold light from the
## tunnel draws the outline of the father and Luka, and the lantern shows the rock behind them.
func _light_stage() -> void:
	var face := OmniLight3D.new()
	face.light_color = Color(1.0, 0.66, 0.36)
	face.light_energy = 2.6
	face.omni_range = 9.0
	face.position = Vector3(0.1, 1.5, 2.6)
	stage.add_child(face)
	var cold := SpotLight3D.new()
	cold.light_color = Color(0.5, 0.72, 1.0)
	cold.light_energy = 14.0
	cold.spot_range = 14.0
	cold.spot_angle = 48.0
	cold.light_volumetric_fog_energy = 1.3
	cold.position = Vector3(-1.6, 3.6, -6.5)
	stage.add_child(cold)
	cold.look_at(Vector3(-0.4, 0.9, 0.0))
	var rock := OmniLight3D.new()
	rock.light_color = Color(1.0, 0.6, 0.3)
	rock.light_energy = 1.7
	rock.omni_range = 9.0
	rock.position = Vector3(3.2, 2.6, -2.6)
	stage.add_child(rock)

func _process(delta: float) -> void:
	_t += delta
	for id in rigs:
		rigs[id].tick(delta, {"speed": 0.0})
	var want_t := Vector3(-0.75, 1.1, 0.0)
	var want_p := Vector3(-0.85 + sin(_t * 0.07) * 0.35, 1.55 + sin(_t * 0.11) * 0.08, 5.7)
	if _focus_hero != "" and rigs.has(_focus_hero):
		var hp: Vector3 = rigs[_focus_hero].position
		want_t = hp + Vector3(-0.75, 1.3, 0)
		want_p = hp + Vector3(-1.1, 1.55, 2.8)
	_cam_target = _cam_target.lerp(want_t, 1.0 - exp(-2.0 * delta))
	_cam_pos = _cam_pos.lerp(want_p, 1.0 - exp(-1.5 * delta))
	cam.position = _cam_pos
	cam.look_at(_cam_target)

# ------------------------------------------------------------------ screens
func _clear() -> void:
	for c in root_box.get_children():
		c.queue_free()

func _left_column(width := 520.0) -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	m.add_theme_constant_override("margin_left", 90)
	m.add_theme_constant_override("margin_top", 80)
	m.add_theme_constant_override("margin_bottom", 70)
	m.custom_minimum_size = Vector2(width + 90, 0)
	root_box.add_child(m)
	var v := UIKit.vbox(8)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(v)
	return v

func _title(v: VBoxContainer) -> void:
	# the game's logo (the same wordmark as on the website and the box art); plain text if it is missing
	var tex: Texture2D = load("res://assets/ui/title_rfl.png") if ResourceLoader.exists("res://assets/ui/title_rfl.png") else null
	if tex:
		var logo := TextureRect.new()
		logo.texture = tex
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.custom_minimum_size = Vector2(640, 640.0 * tex.get_height() / tex.get_width())
		logo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(logo)
	else:
		v.add_child(UIKit.label("RUN FOR LIFE", 68, UIKit.TEXT, true))
	var sub := UIKit.label("I  ·  ESCAPE THE VEIL", 18, UIKit.AMBER, true)
	v.add_child(sub)
	v.add_child(UIKit.spacer(36))

func _unhandled_input(event: InputEvent) -> void:
	## Controller in the lobby: Circle / B goes back, and any direction finds a button again if focus was lost.
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") and _screen in ["new", "credits"]:
		Audio.sfx("ui_move", -10)
		show_main()
		get_viewport().set_input_as_handled()
	elif get_viewport().gui_get_focus_owner() == null and is_instance_valid(_first) and _first.is_visible_in_tree():
		for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
			if event.is_action_pressed(a):
				_first.grab_focus()
				get_viewport().set_input_as_handled()
				return

func show_main() -> void:
	_clear()
	_screen = "main"
	_focus_hero = ""
	var v := _left_column()
	_title(v)
	var first: Button = null
	var latest := Game.latest_slot()
	if latest > 0 and Game.slot_finished(latest):
		# the last game was played to the end: go in again, stronger, against stronger monsters
		first = UIKit.button("New Game+", func(): _new_game_plus(latest), 24)
		first.add_theme_color_override("font_color", UIKit.AMBER_L)
		v.add_child(first)
		v.add_child(UIKit.label("     " + Game.slot_summary(latest), 14, UIKit.MUTED))
		v.add_child(UIKit.label("     " + tr("Keep your upgrades and abilities. The monsters get stronger."), 14, UIKit.MUTED))
	elif latest > 0:
		first = UIKit.button("Continue", func(): _load_and_start(latest), 24)
		v.add_child(first)
		var info := UIKit.label("     " + Game.slot_summary(latest), 14, UIKit.MUTED)
		v.add_child(info)
	var ng := UIKit.button("New Game", show_new_game, 24)
	v.add_child(ng)
	if first == null:
		first = ng
	v.add_child(UIKit.button("Load Game", func(): show_settings(4), 24))
	v.add_child(UIKit.button("Stories & Notes", func(): show_settings(5), 24))
	v.add_child(UIKit.button("Credit Shop", show_credit_shop, 24))
	v.add_child(UIKit.button("Settings", func(): show_settings(0), 24))
	v.add_child(UIKit.button("Quit", func(): get_tree().quit(), 24))
	v.add_child(UIKit.spacer(30))
	if Online.linked:
		v.add_child(UIKit.label("@%s   ·   %s" % [Online.username, tr("%s in credits") % Online.money(Online.credits)], 14, UIKit.AMBER_L))
	v.add_child(UIKit.label(_pads_text(), 13, UIKit.MUTED))
	_first = first
	first.call_deferred("grab_focus")

func _pads_text() -> String:
	var n := Inputs.pads().size()
	return tr("Controllers connected: %d") % n + (tr("   ·   Mouse & keyboard ready") if n == 0 else "")

func _cycle(label: String, values: Array, names: Array, key: String, on_change: Callable = Callable()) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", UIKit.title_font())
	b.add_theme_font_size_override("font_size", 19)
	b.focus_mode = Control.FOCUS_ALL
	var upd := func():
		b.text = "%s   ◂  %s  ▸" % [tr(label), tr(str(names[values.find(choice[key])]))]
	upd.call()
	var step := func(d: int):
		var i: int = (values.find(choice[key]) + d + values.size()) % values.size()
		choice[key] = values[i]
		upd.call()
		Audio.sfx("ui_move", -10)
		if on_change.is_valid():
			on_change.call()
	b.pressed.connect(func(): step.call(1))
	b.gui_input.connect(func(e: InputEvent):
		if e.is_action_pressed("ui_left"):
			step.call(-1)
			b.accept_event()
		elif e.is_action_pressed("ui_right"):
			step.call(1)
			b.accept_event())
	return b

func show_new_game() -> void:
	_clear()
	_focus_hero = "stefan"
	var v := _left_column(560)
	v.add_child(UIKit.label("NEW GAME", 40, UIKit.TEXT, true))
	v.add_child(UIKit.rule())
	v.add_child(UIKit.spacer(6))
	var desc := UIKit.para("", 16, UIKit.MUTED, 540)
	var upd_hero := func():
		_focus_hero = "stefan"
		desc.text = tr(Game.WEAPONS[choice.weapon].desc)
		if rigs.has("stefan"):
			rigs.stefan.change_weapon(choice.weapon)
	var hb := _cycle("WEAPON", ["mace", "sword"], ["Mace", "Sword of Light"], "weapon", upd_hero)
	v.add_child(hb)
	v.add_child(desc)
	upd_hero.call()
	v.add_child(UIKit.spacer(6))
	var dnote := UIKit.para("", 14, UIKit.MUTED, 540)
	var upd_d := func():
		dnote.text = tr(["Monsters hit softly. Good for learning.", "The way it is meant to be played.", "Monsters are fast and brutal. Every mistake hurts."][choice.difficulty])
	v.add_child(_cycle("DIFFICULTY", [0, 1, 2], ["Easy", "Medium", "Hard"], "difficulty", upd_d))
	v.add_child(dnote)
	upd_d.call()
	var pnote := UIKit.para("", 14, UIKit.MUTED, 540)
	var upd_p := func():
		if not choice.coop:
			pnote.text = "Luka follows you and helps on his own. Command him to shoot."
		elif Inputs.pads().size() >= 1:
			pnote.text = "Split screen. Player 2 controls Luka with a controller."
		else:
			pnote.text = "Connect a controller for player 2 to play together."
			pnote.add_theme_color_override("font_color", UIKit.RED)
	v.add_child(_cycle("PLAYERS", [false, true], ["1 Player", "2 Players (split screen)"], "coop", upd_p))
	v.add_child(pnote)
	upd_p.call()
	v.add_child(_cycle("TUTORIAL", [true, false], ["On", "Off"], "tutorial"))
	v.add_child(_cycle("STORY & CUTSCENES", [true, false], ["Watch", "Skip"], "story"))
	var slot_note := UIKit.label("", 14, UIKit.MUTED)
	var upd_s := func():
		var d := Game.read_slot(choice.slot)
		slot_note.text = tr("     Empty slot") if d.is_empty() else tr("     Overwrites: ") + Game.slot_summary(choice.slot)
	v.add_child(_cycle("SAVE SLOT", [1, 2, 3], ["1", "2", "3"], "slot", upd_s))
	v.add_child(slot_note)
	upd_s.call()
	v.add_child(UIKit.spacer(14))
	var start := UIKit.button("Begin", _begin, 28)
	start.add_theme_color_override("font_color", UIKit.AMBER_L)
	v.add_child(start)
	v.add_child(UIKit.button("Back", show_main, 20))
	_screen = "new"
	_first = hb
	hb.call_deferred("grab_focus")

func _begin() -> void:
	if choice.coop and Inputs.pads().size() < 1:
		Audio.sfx("ui_error", -4)
		return
	Game.new_run(choice.weapon, choice.difficulty, choice.coop, choice.tutorial, choice.story, choice.slot)
	Game.save_game()
	start_requested.emit()

func _new_game_plus(s: int) -> void:
	if not Game.load_game(s):
		return
	Game.start_new_game_plus()
	if Game.coop and Inputs.pads().size() < 1:
		Game.coop = false
	start_requested.emit()

func _load_and_start(s: int) -> void:
	if Game.load_game(s):
		if Game.coop and Inputs.pads().size() < 1:
			Game.coop = false
		start_requested.emit()

func show_settings(tab := 0) -> void:
	_clear()
	_screen = "settings"
	_first = null
	_focus_hero = ""
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_box.add_child(cc)
	var sp := SettingsPanel.new()
	cc.add_child(sp)
	sp.back.connect(show_main)
	sp.load_requested.connect(_load_and_start)
	await get_tree().process_frame
	sp.tabs.current_tab = tab

func show_credit_shop() -> void:
	_clear()
	_screen = "shop"
	_first = null
	_focus_hero = "stefan"
	var s: Control = load("res://scripts/ui/credit_shop.gd").new()
	root_box.add_child(s)
	s.closed.connect(show_main)

func show_credits() -> void:
	_clear()
	var v := _left_column(620)
	v.add_child(UIKit.label("THE END", 52, UIKit.TEXT, true))
	v.add_child(UIKit.label("A father and his son walked out of the Veil.", 18, UIKit.AMBER_L))
	v.add_child(UIKit.spacer(14))
	v.add_child(UIKit.label("YOUR JOURNEY", 18, UIKit.AMBER, true))
	v.add_child(UIKit.rule())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for row in journey_rows():
		grid.add_child(UIKit.label(row[0], 16, UIKit.MUTED))
		grid.add_child(UIKit.label(row[1], 16, UIKit.TEXT, true))
	v.add_child(UIKit.spacer(14))
	v.add_child(UIKit.para(tr("RUN FOR LIFE I · Made with the Godot Engine · Scanned rocks, wood and props: Poly Haven (CC0) · Human base meshes: Blender Foundation (CC0) · Characters, monsters, caves, music and sound: made for this game"), 13, UIKit.MUTED, 600))
	v.add_child(UIKit.label("Thank you for playing.", 16, UIKit.MUTED))
	v.add_child(UIKit.spacer(14))
	var slot := Game.slot
	var ngb := UIKit.button(tr("New Game+") + "   ·   NG+%d" % (Game.ng + 1), func(): _new_game_plus(slot), 22)
	ngb.add_theme_color_override("font_color", UIKit.AMBER_L)
	v.add_child(ngb)
	v.add_child(UIKit.label("     " + tr("Keep your upgrades and abilities. The monsters get stronger."), 13, UIKit.MUTED))
	var b := UIKit.button("Back to the lobby", show_main, 20)
	v.add_child(b)
	_screen = "credits"
	_first = ngb
	ngb.call_deferred("grab_focus")

static func journey_rows() -> Array:
	## the end screen's numbers for the run that just finished
	var secs := int(Game.playtime)
	var time := "%d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60]
	var bosses := 0
	for k in ["foreman", "weeper", "warden"]:
		if Game.solved.get("boss_" + k, false):
			bosses += 1
	var st := Game.stats
	var rows := [
		[TranslationServer.translate("Time"), time],
		[TranslationServer.translate("Difficulty"), TranslationServer.translate(Game.DIFFICULTY_NAMES[Game.difficulty]) + ("   ·   NG+%d" % Game.ng if Game.ng > 0 else "")],
		[TranslationServer.translate("Weapon"), TranslationServer.translate(Game.hero_info().label)],
		[TranslationServer.translate("Monsters defeated"), str(int(st.get("kills", 0)))],
		[TranslationServer.translate("Bosses defeated"), "%d / 3" % bosses],
		[TranslationServer.translate("Times you fell"), str(int(st.get("falls", 0)))],
		[TranslationServer.translate("Perfect parries"), str(int(st.get("parries", 0)))],
		[TranslationServer.translate("Coins found"), str(int(st.get("coins", 0)))],
		[TranslationServer.translate("Notes found"), "%d / %d" % [Game.notes_found.size(), Game.NOTES.size()]],
	]
	return rows
