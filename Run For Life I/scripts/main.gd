extends Node
## Root of the game: menus, the 3D world inside split-screen viewports, and the HUD.

var level: Level
var hud: HUD
var views: HBoxContainer
var menu: Control
var pause_menu: Control
var vps := []
var cams := []
var _dbg := {}
var _loading: Loading
var _preload := []            # heavy files being read in the background while the logo plays

## --timing prints how long every part of the start takes (the player never sees it).
static func mark(what: String) -> void:
	if "--timing" in OS.get_cmdline_user_args():
		print("TIMING %6d ms  %s" % [Time.get_ticks_msec(), what])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mark("main ready")
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		_dbg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _dbg.has("fpscap"):            # play the part of a slow computer
		Engine.max_fps = int(_dbg.fpscap)
	if _dbg.has("win"):
		Game.settings.fullscreen = false
	if _dbg.has("q"):
		Game.settings.quality = int(_dbg.q)
	if _dbg.has("rs"):
		Game.settings.render_scale = float(_dbg.rs)
	if _dbg.has("gait"):
		var g := preload("res://scripts/debug/gait.gd").new()
		g.out = _dbg.gait
		g.who = _dbg.get("who", "stefan")
		if _dbg.has("weapon"):
			Game.weapon = _dbg.weapon
		add_child(g)
		return
	if _dbg.has("padtest"):
		add_child(preload("res://scripts/debug/padtest.gd").new())
	if _dbg.has("lang"):
		Game.settings.language = _dbg.lang
		Game.apply_language()
	Game.apply_video()
	if _dbg.has("shot"):
		Inputs.frozen = true
	if _dbg.has("studio"):
		_studio(String(_dbg.studio).split(","))
		return
	if _dbg.has("quick") or not ResourceLoader.exists("res://scripts/ui/menu.gd"):
		Game.new_run(_dbg.get("weapon", "mace"), 1, _dbg.has("coop"), not _dbg.has("notut"), not _dbg.has("nostory"), 1)
		if _dbg.has("cp"):
			Game.checkpoint = _dbg.cp
		start_game()
	else:
		if _intro_wanted():
			await _play_intro()
		else:
			show_menu()

func _intro_wanted() -> bool:
	if _dbg.has("intro"):
		return true
	for k in _dbg:
		if not k in ["win", "lang", "q", "rs", "timing", "fpscap", "loadshot", "menushot"]:
			return false
	return true

## The logo. While it plays, the big files are read in the background, and when the logo stands still
## the lobby is built behind it: the picture then fades straight into the campfire, not into black.
func _play_intro() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	var cover := CanvasLayer.new()
	cover.layer = 100
	add_child(cover)
	var s := Splash.new()
	if _dbg.has("introshots"):
		s.shot_dir = _dbg.introshots
	cover.add_child(s)
	_read_ahead()
	await s.still
	if not _dbg.has("introshots"):
		get_viewport().gui_disable_input = true      # nothing can be pressed behind the logo
		show_menu()
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	await s.finished
	get_viewport().gui_disable_input = false
	mark("logo: done")
	cover.queue_free()
	if _dbg.has("introshots"):
		get_tree().quit()
	elif menu:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _read_ahead() -> void:
	var files := ["res://assets/ui/loading.jpg", "res://assets/ui/title_rfl.png"]
	for n in ["stefan", "luka", "mace", "sword", "sling"]:
		files.append("res://assets/characters/%s.glb" % n)
	for n in ["rock_07", "wooden_crate_01", "barrel_03", "wooden_lantern_01"]:
		files.append(Props.PH % [n, n])
	for f in files:
		if ResourceLoader.exists(f) and ResourceLoader.load_threaded_request(f) == OK:
			_preload.append(f)

func show_menu() -> void:
	_clear_game()
	Inputs.gameplay = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var MenuScript: Script = load("res://scripts/ui/menu.gd")
	mark("menu: building")
	menu = MenuScript.new()
	add_child(menu)
	mark("menu: built")
	menu.start_requested.connect(start_game)
	Audio.music("menu", 1.5)
	if _dbg.has("timing"):
		for k in 6:
			await get_tree().process_frame
			mark("menu: frame %d" % k)
		if _dbg.has("menushot"):
			if _dbg.has("clean"):           # only the campfire: the picture for the loading screen and the website
				menu.root_box.hide()
				menu.get_node("Shade").hide()
			elif _dbg.has("screen"):
				menu.call(_dbg.screen)
			await get_tree().create_timer(3.0).timeout
			get_viewport().get_texture().get_image().save_png(_dbg.menushot)
			get_tree().quit()
			return
		menu.choice.story = false
		menu.choice.tutorial = false
		menu.choice.slot = 3
		Game.new_run("mace", 1, false, false, false, 3)
		mark("begin pressed")
		await start_game()
		for k in 3:
			await get_tree().process_frame
		mark("in the cave")
		get_tree().quit()
		return
	if _dbg.has("shot") and not _dbg.has("quick"):
		if _dbg.get("menu", "") == "begin":
			await get_tree().create_timer(1.0).timeout
			menu.choice.story = false
			menu.choice.slot = 3
			menu._begin()
			return
		if _dbg.get("menu", "") == "pause":
			await get_tree().create_timer(1.0).timeout
			menu.choice.story = false
			menu.choice.tutorial = false
			menu.choice.slot = 3
			menu._begin()
			await get_tree().create_timer(2.5).timeout
			toggle_pause()
			await get_tree().create_timer(1.0).timeout
			get_viewport().get_texture().get_image().save_png(_dbg.shot)
			print("SHOT ", _dbg.shot)
			get_tree().quit()
			return
		if _dbg.get("menu", "") == "shop":
			await get_tree().create_timer(1.0).timeout
			menu.choice.story = false
			menu.choice.tutorial = false
			menu.choice.slot = 3
			menu._begin()
			Game.coins = 140
			await get_tree().create_timer(2.5).timeout
			hud.open_shop()
			await get_tree().create_timer(1.0).timeout
			print("SIZES hud=", hud.size, " shop=", hud.shop.size, " vp=", get_viewport().get_visible_rect().size)
			get_viewport().get_texture().get_image().save_png(_dbg.shot)
			print("SHOT ", _dbg.shot)
			get_tree().quit()
			return
		if _dbg.get("menu", "") == "new":
			menu.show_new_game()
		elif _dbg.get("menu", "") == "settings":
			menu.show_settings(int(_dbg.get("tab", "0")))
		await get_tree().create_timer(float(_dbg.get("wait", "3"))).timeout
		print("SIZES menu=", menu.size, " view=", menu.view.size, " cont=", menu.view.get_parent().size)
		get_viewport().get_texture().get_image().save_png(_dbg.shot)
		print("SHOT ", _dbg.shot)
		get_tree().quit()

func _clear_game() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if menu:
		menu.queue_free()
		menu = null
	if views:
		views.queue_free()
		views = null
	if hud:
		hud.queue_free()
		hud = null
	if pause_menu:
		pause_menu.queue_free()
		pause_menu = null
	level = null
	vps.clear()
	cams.clear()
	Game.playing = false

func start_game() -> void:
	_clear_game()
	# the picture comes first, so there is never a black screen while the cave is built
	var show_loading := not (_dbg.has("test") or _dbg.has("newtest") or _dbg.has("linktest") or _dbg.has("shot") or _dbg.has("nowarm"))
	if show_loading:
		_loading = Loading.new()
		add_child(_loading)
		await _loading.step(0.02)
		await _loading.step(0.04)
		get_tree().paused = true
	var players := 2 if Game.coop else 1
	Inputs.setup_players(players)
	# viewports: one per player, sharing a single world
	views = HBoxContainer.new()
	views.set_anchors_preset(Control.PRESET_FULL_RECT)
	views.add_theme_constant_override("separation", 2)
	add_child(views)
	for k in players:
		var c := SubViewportContainer.new()
		c.stretch = true
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		views.add_child(c)
		var vp := SubViewport.new()
		RenderBudget.configure_viewport(vp)
		vp.audio_listener_enable_3d = true
		vp.physics_object_picking = false
		c.add_child(vp)
		vps.append(vp)
	level = Level.new()
	level.name = "Level"
	vps[0].add_child(level)
	if players > 1:
		vps[1].world_3d = vps[0].find_world_3d()
	Audio.spatial_parent = level
	mark("level: building")
	if _loading:
		var steps := level.build_steps()
		for i in steps.size():
			steps[i][1].call()
			await _loading.step(0.05 + 0.45 * float(i + 1) / steps.size(), steps[mini(i + 1, steps.size() - 1)][0])
	else:
		level.build()
	mark("level: built")
	var dad := Hero.new()
	dad.name = "Dad"
	level.add_child(dad)
	dad.setup(Game.FATHER, false, 0, level)
	var son := Hero.new()
	son.name = "Luka"
	level.add_child(son)
	son.setup("luka", true, 1, level)
	son.set_bot(not Game.coop)
	dad.partner = son
	son.partner = dad
	if _loading:
		await _loading.step(0.55, "Waking the monsters…")
	level.dad = dad
	level.son = son
	for k in players:
		var cam := FollowCam.new()
		cam.player = k
		cam.target = dad if k == 0 else son
		vps[k].add_child(cam)
		(dad if k == 0 else son).cam = cam
		cams.append(cam)
	level.cams = cams
	var budget := RenderBudget.new()
	budget.name = "RenderBudget"
	budget.level = level
	level.add_child(budget)
	if not Game.settings_changed.is_connected(_configure_views):
		Game.settings_changed.connect(_configure_views)
	hud = HUD.new()
	add_child(hud)
	hud.bind(level)
	level.finished.connect(_on_finished)
	if _loading:
		mark("warm-up: start")
		if _dbg.has("loadshot"):
			get_viewport().get_texture().get_image().save_png(_dbg.loadshot)
		var warm := Warmup.new()
		warm.level = level
		warm.loading = _loading
		add_child(warm)
		await warm.run()
		warm.queue_free()
		mark("warm-up: done")
		get_tree().paused = false
		_loading.finish()
		_loading = null
	Game.playing = true
	level.start_at_checkpoint()
	Inputs.gameplay = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _dbg.has("test"):
		Inputs.frozen = true
		var t: Node = load("res://scripts/debug/autotest.gd").new()
		t.set("main", self)
		t.set("shotdir", _dbg.get("shotdir", ""))
		add_child(t)
	elif _dbg.has("trailer"):
		var tr: Node = load("res://scripts/debug/trailer.gd").new()
		tr.set("opt", _dbg)
		add_child(tr)
	elif _dbg.has("newtest"):
		var nt: Node = load("res://scripts/debug/newtest.gd").new()
		nt.set("main", self)
		add_child(nt)
	elif _dbg.has("linktest"):
		var lt: Node = load("res://scripts/debug/linktest.gd").new()
		lt.set("main", self)
		lt.set("shots", _dbg.linktest)
		add_child(lt)
	elif _dbg.has("perf"):
		Inputs.frozen = true
		var pp: Node = load("res://scripts/debug/perfprobe.gd").new()
		pp.set("main", self)
		add_child(pp)
	elif _dbg.has("shot"):
		_debug_shot()

func _configure_views() -> void:
	for vp in vps:
		if is_instance_valid(vp):
			RenderBudget.configure_viewport(vp)

func _process(_delta: float) -> void:
	if level == null or _loading != null:
		return
	if note_open():
		return
	for p in (2 if Game.coop else 1):
		if Inputs.just_pressed(p, "pause"):
			toggle_pause()
			break

func note_open() -> bool:
	return hud != null and hud.note_panel.visible

func toggle_pause() -> void:
	if pause_menu:
		pause_menu.queue_free()
		pause_menu = null
		get_tree().paused = false
		Inputs.gameplay = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if hud:
			hud.visible = true
		return
	if not ResourceLoader.exists("res://scripts/ui/pause_menu.gd"):
		return
	get_tree().paused = true
	Inputs.gameplay = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if hud:
		hud.visible = false
	pause_menu = load("res://scripts/ui/pause_menu.gd").new()
	add_child(pause_menu)
	pause_menu.resume.connect(toggle_pause)
	pause_menu.quit_to_menu.connect(func():
		Game.save_game()
		show_menu())

func _on_finished() -> void:
	await get_tree().create_timer(2.0).timeout
	show_menu()
	if menu and menu.has_method("show_credits"):
		menu.show_credits()

# ------------------------------------------------------------------ debug screenshots
func _debug_shot() -> void:
	var wait := float(_dbg.get("wait", "3"))
	Inputs.gameplay = false
	Inputs.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _dbg.has("nohud"):
		hud.hide()
	if _dbg.has("at"):
		var mark: String = _dbg.at
		var p := level.at(mark, int(_dbg.get("off", "0")))
		level.place_heroes(level.floor_at(p), level.yaw_at(level.M(mark)))
	if level.in_story():
		level.skip_story()
	if _dbg.has("climb"):
		# --climb=0.5 --zone=0: hang on a climbing wall, that far up
		var z = level.climb_zones[int(_dbg.get("zone", "0"))]
		var into := -(z.wall_normal as Vector3)
		level.place_heroes(level.floor_at((z.base as Vector3) - into * 0.6), atan2(-into.x, -into.z))
		await get_tree().create_timer(0.3).timeout
		level.dad.start_climb(z)
		level.dad.climb_u = float(_dbg.climb)
	if _dbg.has("spawn"):
		for t in String(_dbg.spawn).split(","):
			var side := level.dad.global_transform.basis.x * (1.3 * float(level.enemies().size() % 3 - 1))
			var m := level.spawn_monster(t, level.dad.global_position - level.dad.global_transform.basis.z * float(_dbg.get("dist", "3")) + side, "idle")
			m.active = false
			var to := level.dad.global_position - m.global_position
			m.rotation.y = atan2(-to.x, -to.z)
			if _dbg.has("mact"):
				m.rig.play(_dbg.mact, 0.0001)
				m.rig.act_t = 0.4
	if _dbg.has("boss"):
		var kind: String = _dbg.boss
		level.place_heroes(level.floor_at(level.at(kind, -1)), level.yaw_at(level.M(kind)))
		level.start_boss(kind, kind + "_door", "")
		level.boss.global_position = level.floor_at(level.at(kind, 1))
		await get_tree().create_timer(0.7).timeout
		level.boss.set_physics_process(false)
		level.dad.set_physics_process(false)
	await get_tree().create_timer(0.5).timeout
	var cam: FollowCam = cams[0]
	match _dbg.get("view", "back"):
		"front":
			cam.yaw = level.dad.rotation.y + PI
			cam.pitch = -0.08
		"side":
			cam.yaw = level.dad.rotation.y + PI * 0.5
		"high":
			cam.pitch = -0.7
	if _dbg.has("pitch"):
		cam.pitch = float(_dbg.pitch)
	if _dbg.has("yaw"):
		cam.yaw = level.dad.rotation.y + float(_dbg.yaw)
	if _dbg.has("act"):
		level.dad.rig.play(_dbg.act, 0.0001)
		level.dad.rig.act_t = float(_dbg.get("actt", "0.4"))
	await get_tree().create_timer(wait).timeout
	var t0 := Time.get_ticks_msec()
	var f0 := Engine.get_process_frames()
	await get_tree().create_timer(2.0).timeout
	print("FPS2s ", (Engine.get_process_frames() - f0) / ((Time.get_ticks_msec() - t0) / 1000.0), " size=", get_viewport().get_visible_rect().size, " q=", Game.quality())
	print("DAD ", level.dad.global_position, " state=", level.dad.state, " floor=", level.dad.is_on_floor())
	print("SON ", level.son.global_position, " state=", level.son.state)
	print("CAM ", cam.cam.global_position, " hit=", cam.hit_length, " yaw=", cam.yaw, " dadyaw=", level.dad.rotation.y)
	var a0 := cam.arm.global_position
	var a1 := a0 + cam.arm.global_transform.basis.z * 3.0
	var q := PhysicsRayQueryParameters3D.create(a0, a1, 0xFFFFFFFF)
	var r := level.get_world_3d().direct_space_state.intersect_ray(q)
	print("RAY ", a0, " -> ", r.get("collider"), " at ", r.get("position"), " parent ", r.get("collider").get_parent() if r.has("collider") else null)
	var img := get_viewport().get_texture().get_image()
	img.save_png(_dbg.shot)
	print("SHOT ", _dbg.shot, " fps=", Engine.get_frames_per_second())
	get_tree().quit()

# ------------------------------------------------------------------ debug: character studio render
func _studio(names: Array) -> void:
	print("PADS ", Input.get_connected_joypads(), " ", Input.get_connected_joypads().map(func(d): return Input.get_joy_name(d)))
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(vpc)
	var vp := SubViewport.new()
	vp.msaa_3d = Viewport.MSAA_4X
	vpc.add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.09, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.52, 0.56)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	we.environment = env
	root.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.6
	key.shadow_enabled = true
	key.rotation_degrees = Vector3(-35, 30, 0)
	root.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.9
	rim.light_color = Color(0.7, 0.85, 1.0)
	rim.rotation_degrees = Vector3(-20, 200, 0)
	root.add_child(rim)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	floor_mi.material_override = Mats.plain(Color(0.2, 0.2, 0.2), 0.9)
	root.add_child(floor_mi)
	var x := 0.0
	var kinds := {"crawler": "crawler", "drip": "crawler", "shade": "floater", "foreman": "brute", "weeper": "tall", "warden": "tall"}
	var heights := {"stefan": 1.86, "luka": 1.42, "ghoul": 1.86, "crawler": 1.8, "drip": 1.15, "shade": 1.75, "foreman": 2.15, "weeper": 2.45, "warden": 2.6}
	var weapons := {"stefan": "mace", "luka": "sling", "foreman": "pickaxe"}
	var rigs := []
	for n in names:
		var r := Rig.new()
		root.add_child(r)
		r.setup(n, kinds.get(n, "human"), weapons.get(n, ""), heights.get(n, 1.8))
		r.position = Vector3(x, 0, 0)
		x += 1.3 if heights.get(n, 1.8) < 2.0 else 1.8
		rigs.append(r)
	var cam := Camera3D.new()
	vp.add_child(cam)
	var cx := (x - 1.3) * 0.5
	var view: String = _dbg.get("view", "front")
	var dist := 2.6 + names.size() * 0.9
	if view == "front":
		cam.position = Vector3(cx, 1.15, -dist)
	elif view == "side":
		cam.position = Vector3(cx + dist, 1.15, 0.0)
	else:
		cam.position = Vector3(cx, 1.15, dist)
	cam.fov = 40
	cam.look_at(Vector3(cx, 1.0, 0))
	if _dbg.has("act"):
		for r in rigs:
			r.play(_dbg.act, 0.0001)
			r.act_t = float(_dbg.get("actt", "0.4"))
	var t := 0.0
	while t < 1.5:
		for r in rigs:
			r.tick(0.016, {"speed": 0.0})
		await get_tree().process_frame
		t += 0.016
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(_dbg.shot)
	print("SHOT ", _dbg.shot)
	get_tree().quit()
