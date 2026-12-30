extends Node
## Shows one screen at a time and moves between menu, lobby and round.

const Menu := preload("res://scripts/ui/menu.gd")
const Setup := preload("res://scripts/ui/setup.gd")
const Join := preload("res://scripts/ui/join.gd")
const Lobby := preload("res://scripts/ui/lobby.gd")
const Practice := preload("res://scripts/ui/practice.gd")
const Pause := preload("res://scripts/ui/pause.gd")
const Meeting := preload("res://scripts/ui/meeting.gd")
const Options := preload("res://scripts/ui/settings.gd")
const Over := preload("res://scripts/ui/over.gd")

const PREFS := "user://settings.cfg"

var screen: Control                  # what is open now
var round_scene: Round
var last_settings: Dictionary = Net.NORMAL.duplicate()
var last_practice := {"role": 0, "players": 8, "pace": 1}
var streamer := false                # the room number is hidden everywhere

var _stage: Control                  # 1920x1080, always in the middle
var _back: TextureRect
var hud: Hud
var _phase := ""
var _box: Control

func _ready() -> void:
	_keys()
	Look.apply(get_tree().root)
	if Look.full():
		Look.set_full(true)
	var layer := CanvasLayer.new()
	add_child(layer)
	_back = TextureRect.new()
	_back.texture = load("res://assets/ui/harbor.jpg")
	_back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_back.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_back)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(middle)
	_stage = Control.new()
	_stage.custom_minimum_size = Vector2(1920, 1080)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(_stage)
	Net.round_started.connect(_on_round)
	Net.left.connect(_on_left)
	Net.view_changed.connect(_on_view)
	Net.round_ended.connect(lobby)
	menu()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test=") and ResourceLoader.exists("res://scripts/test/auto.gd"):      # not in the released game
			var t: Node = load("res://scripts/test/auto.gd").new()
			t.main = self
			add_child(t)
			break

func _keys() -> void:
	var keys := {"go_forward": [KEY_W, KEY_UP], "go_back": [KEY_S, KEY_DOWN], "go_left": [KEY_A, KEY_LEFT], "go_right": [KEY_D, KEY_RIGHT], "game_menu": [KEY_ESCAPE], "use": [KEY_E], "catch": [KEY_Q], "find": [KEY_R], "powers": [KEY_F]}
	var sticks := {"go_forward": [JOY_AXIS_LEFT_Y, -1.0], "go_back": [JOY_AXIS_LEFT_Y, 1.0], "go_left": [JOY_AXIS_LEFT_X, -1.0], "go_right": [JOY_AXIS_LEFT_X, 1.0],
		"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0], "look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0]}
	for a: String in keys.keys() + sticks.keys():
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.2)
	for a: String in keys:
		for k: Key in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for a: String in sticks:
		var e := InputEventJoypadMotion.new()
		e.axis = sticks[a][0]
		e.axis_value = sticks[a][1]
		InputMap.action_add_event(a, e)
	var buttons := {"game_menu": JOY_BUTTON_START, "use": JOY_BUTTON_A, "catch": JOY_BUTTON_X, "find": JOY_BUTTON_Y, "powers": JOY_BUTTON_LEFT_SHOULDER}
	for a: String in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = buttons[a]
		InputMap.action_add_event(a, e)

func open(s: Control) -> void:
	if screen:
		screen.queue_free()
	screen = s
	if s:
		s.set("main", self)
		s.size = Vector2(1920, 1080)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stage.add_child(s)

func menu() -> void:
	_scenery(true)
	open(Menu.new())

func settings(from_round := false) -> void:
	var s := Options.new()
	s.from_round = from_round
	open(s)

func help() -> void:
	message(tr("The Crew does small jobs to lift the town. High enough: the Crew wins. The Impostor breaks things and catches players who are alone. Talk, vote and find out who it is."), [], tr("How to play"))

func setup(editing := false) -> void:
	_scenery(true)
	var s := Setup.new()
	s.editing = editing
	open(s)

func practise() -> void:
	if Net.practice:
		Net.leave()
	_scenery(true)
	open(Practice.new())

func join(number := "") -> void:
	_scenery(true)
	var s := Join.new()
	s.first = number
	open(s)

func lobby() -> void:
	_scenery(false)
	open(Lobby.new())

func _scenery(on: bool) -> void:
	_back.visible = on
	_phase = ""
	if hud:
		hud.queue_free()
		hud = null
	if round_scene:
		round_scene.queue_free()
		round_scene = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_round() -> void:
	_scenery(false)
	open(null)
	round_scene = Round.new()
	add_child(round_scene)
	round_scene.job_opened.connect(_on_job)
	hud = Hud.new()
	hud.main = self
	hud.size = Vector2(1920, 1080)
	_stage.add_child(hud)
	_mouse()
	_on_view()

func _on_job(job: Job) -> void:
	if job:
		job.size = Vector2(1920, 1080)
		_stage.add_child(job)
	_mouse()

## The mouse turns the camera, except while something with buttons is open.
func _mouse() -> void:
	var free: bool = round_scene == null or screen != null or _box != null or round_scene.job != null or (hud != null and hud.powers_open())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED

func _on_view() -> void:
	if not round_scene or Net.view.is_empty() or Net.view.phase == _phase:
		return
	var was := _phase
	_phase = Net.view.phase
	match _phase:
		"talk":
			close_message()
			open(Meeting.new())
		"over":
			close_message()
			open(Over.new())
		"play":
			if was == "result":
				open(null)
	round_scene.paused = screen != null
	_mouse()

func close_powers() -> void:
	if hud:
		hud.powers(false)
	_mouse()

func _on_left(reason: String) -> void:
	menu()
	var text: String = {
		"host-left": tr("The host left. The room is closed for everyone."),
		"removed": tr("The host removed you from the room."),
	}.get(reason, "")
	if text != "":
		message(text)

func shown_code() -> String:
	return "••• •••" if streamer else Kit.number(Net.code)

func _unhandled_input(e: InputEvent) -> void:
	if _box:
		return
	if e.is_action_pressed("powers") and round_scene and Net.view.get("role") == "impostor" and Net.view.alive and _phase == "play" and not screen and not round_scene.job:
		get_viewport().set_input_as_handled()
		hud.powers(not hud.powers_open())
		_mouse()
	elif e.is_action_pressed("game_menu"):
		if round_scene and round_scene.job:
			round_scene.close_job(true)
		elif hud and hud.powers_open():
			close_powers()
		elif Net.state == "playing":
			if _phase in ["reveal", "play"]:
				pause(screen == null)
		elif screen and screen.has_method("back"):
			screen.call("back")
		else:
			return
		get_viewport().set_input_as_handled()

func pause(on: bool) -> void:
	if not round_scene or _phase not in ["reveal", "play"]:
		return
	round_scene.close_job(true)
	round_scene.paused = on
	Net.paused = on and Net.practice
	open(Pause.new() if on else null)
	_mouse()

## A small window over everything. Buttons: [[text, kind, what to do], ...]; the first one has the focus.
func message(text: String, buttons := [], head := "") -> void:
	close_message()
	_box = Control.new()
	_box.size = Vector2(1920, 1080)
	var shade := ColorRect.new()
	shade.color = Color(0.07, 0.09, 0.16, 0.5)
	shade.position = Vector2(-2000, -2000)
	shade.size = Vector2(6000, 6000)
	_box.add_child(shade)
	var p := Kit.panel(Rect2(510, 300, 900, 460))
	_box.add_child(p)
	if head != "":
		p.add_child(Kit.label(head, 46, Kit.CREAM, Rect2(50, 36, 800, 70), HORIZONTAL_ALIGNMENT_CENTER))
	p.add_child(Kit.label(text, 32, Kit.WHITE, Rect2(60, 110 if head != "" else 50, 780, 190 if head != "" else 250), HORIZONTAL_ALIGNMENT_CENTER))
	if buttons.is_empty():
		buttons = [[tr("OK"), "main", Callable()]]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	row.position = Vector2(30, 330)
	row.size = Vector2(840, 92)
	p.add_child(row)
	for b: Array in buttons:
		row.add_child(Kit.button(b[0], b[1], func() -> void:
			close_message()
			if (b[2] as Callable).is_valid():
				(b[2] as Callable).call(), Rect2(0, 0, 280, 92), 34))
	_stage.add_child(_box)
	(row.get_child(0) as Button).grab_focus()

func close_message() -> void:
	if _box:
		_box.queue_free()
		_box = null
		if screen and screen.has_method("focus_first"):
			screen.call("focus_first")

## Said once, before the first online game on this computer.
func online(then: Callable) -> void:
	var why := await AppLink.check()
	if why != "":
		message(problem_text(why), [[tr("OK"), "main", Callable()], [tr("Practise"), "second", practise]])
		return
	var f := ConfigFile.new()
	f.load(PREFS)
	if f.get_value("told", "address", false):
		then.call()
		return
	message(tr("Your computer connects directly to your friends. Players in a room could find out each other's internet address (IP)."),
		[[tr("I understand"), "main", func() -> void:
			f.set_value("told", "address", true)
			f.save(PREFS)
			then.call()], [tr("Back"), "second", Callable()]], tr("Before you play online"))

func problem_text(why: String, seconds := 0) -> String:
	match why:
		"app": return tr("To play online, start the game from the PB Studios app and sign in there.")
		"signin": return tr("Sign in to the PB Studios app first. Then start the game again.")
		"old": return tr("Update the PB Studios app to play online.")
		"offline": return tr("No connection. Check your internet and try again.")
		"wrong": return tr("Wrong number")
		"wait": return tr("Too many wrong numbers. Wait %d seconds.") % seconds
		"full": return tr("Room is full")
		"started": return tr("Round already started")
		"removed": return tr("The host removed you from this room.")
		"version": return tr("Your friend has another version of the game. Update it in the PB Studios app.")
		"own-room": return tr("This is your own room.")
		"connect": return tr("Could not connect")
	return tr("That did not work. Try again.")
