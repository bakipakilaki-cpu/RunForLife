class_name SettingsPanel
extends PanelContainer
## Settings: game, controls (rebinding for keyboard and controller), video, audio, saves, stories and found notes.

signal back
signal load_requested(slot: int)

var tabs: TabContainer
var in_game := false
var _rebind_buttons := {}

func _ready() -> void:
	theme = UIKit.theme()
	custom_minimum_size = Vector2(900, 620)
	var v := UIKit.vbox(14)
	add_child(v)
	var head := UIKit.hbox(16)
	v.add_child(head)
	head.add_child(UIKit.label("SETTINGS", 30, UIKit.TEXT, true))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var bb := UIKit.button("Back", func(): back.emit(), 18)
	head.add_child(bb)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size = Vector2(840, 520)
	v.add_child(tabs)
	_tab("GAME", _game_tab())
	_tab("CONTROLS", _controls_tab())
	_tab("VIDEO", _video_tab())
	_tab("AUDIO", _audio_tab())
	_tab("SAVES", _saves_tab())
	_tab("STORIES", _stories_tab())
	_tab("NOTES", _notes_tab())
	Inputs.rebound.connect(_on_rebound)
	await get_tree().process_frame
	bb.grab_focus()

func _input(event: InputEvent) -> void:
	if not visible or Inputs.rebinding != "":
		return
	if event.is_action_pressed("ui_cancel"):
		back.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			tabs.current_tab = (tabs.current_tab + 1) % tabs.get_tab_count()
		elif event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			tabs.current_tab = (tabs.current_tab - 1 + tabs.get_tab_count()) % tabs.get_tab_count()

func _tab(name: String, content: Control) -> void:
	var sc := ScrollContainer.new()
	sc.name = name
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_right", 18)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(content)
	sc.add_child(m)
	tabs.add_child(sc)

func _row(label: String, ctl: Control, note := "") -> HBoxContainer:
	var h := UIKit.hbox(20)
	var lv := UIKit.vbox(2)
	lv.custom_minimum_size = Vector2(360, 0)
	lv.add_child(UIKit.label(label, 18))
	if note != "":
		lv.add_child(UIKit.para(note, 13, UIKit.MUTED, 340))
	h.add_child(lv)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctl)
	return h

func _check(key: String) -> CheckButton:
	var c := CheckButton.new()
	c.button_pressed = bool(Game.settings[key])
	c.focus_mode = Control.FOCUS_ALL
	c.toggled.connect(func(on): Game.set_setting(key, on))
	return c

func _slider(key: String, lo: float, hi: float, step: float, fmt := "%d%%", mult := 100.0) -> HBoxContainer:
	var h := UIKit.hbox(12)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Game.settings[key])
	s.custom_minimum_size = Vector2(300, 24)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_ALL
	var l := UIKit.label(fmt % (s.value * mult), 16, UIKit.AMBER_L)
	l.custom_minimum_size = Vector2(70, 0)
	s.value_changed.connect(func(val):
		l.text = fmt % (val * mult)
		Game.set_setting(key, val))
	h.add_child(s)
	h.add_child(l)
	return h

func _options(key: String, names: Array, values: Array) -> OptionButton:
	var o := OptionButton.new()
	for n in names:
		o.add_item(n)
	o.selected = maxi(0, values.find(Game.settings[key]))
	o.focus_mode = Control.FOCUS_ALL
	o.item_selected.connect(func(i): Game.set_setting(key, values[i]))
	return o

func _game_tab() -> Control:
	var v := UIKit.vbox(16)
	v.add_child(_row("Language", _options("language", ["English", "Srpski"], ["en", "sr"])))
	v.add_child(_row("Subtitles", _check("subtitles")))
	v.add_child(_row("Spoken voices", _check("voices"), "Stefan and Luka speak their lines."))
	v.add_child(_row("Hints", _check("hints"), "One hint every hour of play (press Hint)."))
	v.add_child(_row("Camera shake", _check("camera_shake")))
	v.add_child(_row("Controller vibration", _check("vibration")))
	v.add_child(_row("Camera sensitivity", _slider("sensitivity", 0.3, 2.5, 0.05, "%.2f", 1.0)))
	v.add_child(_row("Invert camera Y", _check("invert_y")))
	if not in_game:
		v.add_child(_row("Difficulty", UIKit.para("Chosen when you start a new game.", 15)))
	return v

func _video_tab() -> Control:
	var v := UIKit.vbox(16)
	v.add_child(_row("Fullscreen", _check("fullscreen"), "F11 or Alt+Enter switches it any time (Cmd+Ctrl+F on a Mac)."))
	v.add_child(_row("V-Sync", _check("vsync")))
	v.add_child(_row("Graphics quality", _options("quality", ["Low", "High", "Ultra"], [0, 1, 2]),
		"Low is the fastest. Ultra adds bounced light, reflections and more shadows."))
	v.add_child(_row("Render scale", _slider("render_scale", 0.5, 1.0, 0.05), "Lower is faster. Upscaled with FSR 2, or MetalFX on a Mac."))
	v.add_child(_row("Brightness", _slider("brightness", 0.6, 1.8, 0.05), "The caves should be dark, but you must see the way."))
	v.add_child(_row("Field of view", _slider("fov", 60.0, 95.0, 1.0, "%d°", 1.0)))
	return v

func _audio_tab() -> Control:
	var v := UIKit.vbox(16)
	v.add_child(_row("Master volume", _slider("master", 0.0, 1.0, 0.05)))
	v.add_child(_row("Music", _slider("music", 0.0, 1.0, 0.05)))
	v.add_child(_row("Effects", _slider("sfx", 0.0, 1.0, 0.05)))
	v.add_child(_row("Voices", _slider("voice", 0.0, 1.0, 0.05)))
	return v

func _controls_tab() -> Control:
	var v := UIKit.vbox(8)
	var head := UIKit.hbox(20)
	var a := UIKit.label("ACTION", 14, UIKit.MUTED, true)
	a.custom_minimum_size = Vector2(300, 0)
	head.add_child(a)
	var k := UIKit.label("KEYBOARD / MOUSE", 14, UIKit.MUTED, true)
	k.custom_minimum_size = Vector2(230, 0)
	head.add_child(k)
	head.add_child(UIKit.label("CONTROLLER", 14, UIKit.MUTED, true))
	v.add_child(head)
	v.add_child(UIKit.rule())
	var fixed := [["Move", "W A S D", "Left stick"], ["Camera", "Mouse", "Right stick"]]
	for f in fixed:
		var h := UIKit.hbox(20)
		var l := UIKit.label(f[0], 17)
		l.custom_minimum_size = Vector2(300, 0)
		h.add_child(l)
		var l2 := UIKit.label(f[1], 17, UIKit.MUTED)
		l2.custom_minimum_size = Vector2(230, 0)
		h.add_child(l2)
		h.add_child(UIKit.label(f[2], 17, UIKit.MUTED))
		v.add_child(h)
	for act in Inputs.ACTIONS:
		var h := UIKit.hbox(20)
		var l := UIKit.label(Inputs.ACTION_NAMES[act], 17)
		l.custom_minimum_size = Vector2(300, 0)
		h.add_child(l)
		var kb := UIKit.button(Inputs.key_label(act), func(): _start_rebind(act, false), 16)
		kb.custom_minimum_size = Vector2(230, 0)
		h.add_child(kb)
		var pb := UIKit.button(Inputs.pad_label(act), func(): _start_rebind(act, true), 16)
		pb.custom_minimum_size = Vector2(200, 0)
		h.add_child(pb)
		_rebind_buttons[act] = [kb, pb]
		v.add_child(h)
	v.add_child(UIKit.spacer(8))
	v.add_child(UIKit.button("Reset to defaults", func():
		Inputs.reset_bindings()
		Game.save_settings()
		for act in _rebind_buttons:
			_rebind_buttons[act][0].text = Inputs.key_label(act)
			_rebind_buttons[act][1].text = Inputs.pad_label(act), 16))
	v.add_child(UIKit.para("Co-op: player 2 (Luka) needs a controller. With two controllers, both players use controllers and the keyboard also controls the father.", 14))
	return v

func _start_rebind(act: String, pad: bool) -> void:
	var b: Button = _rebind_buttons[act][1 if pad else 0]
	b.text = "Press a button..." if pad else "Press a key..."
	Inputs.start_rebind(act, pad)

func _on_rebound(act: String) -> void:
	if _rebind_buttons.has(act):
		_rebind_buttons[act][0].text = Inputs.key_label(act)
		_rebind_buttons[act][1].text = Inputs.pad_label(act)
	Game.save_settings()

func _saves_tab() -> Control:
	var v := UIKit.vbox(14)
	_fill_saves(v)
	return v

func _fill_saves(v: VBoxContainer) -> void:
	for c in v.get_children():
		c.queue_free()
	v.add_child(UIKit.para("The game saves when you rest at a shrine. Three save slots.", 15))
	for s in range(1, 4):
		var h := UIKit.hbox(16)
		var info := UIKit.vbox(2)
		info.custom_minimum_size = Vector2(480, 0)
		info.add_child(UIKit.label(tr("SLOT %d") % s, 16, UIKit.AMBER, true))
		var d := Game.read_slot(s)
		info.add_child(UIKit.label(Game.slot_summary(s), 16, UIKit.TEXT if not d.is_empty() else UIKit.MUTED))
		if not d.is_empty():
			info.add_child(UIKit.label(str(d.get("saved_at", "")).replace("T", "  "), 13, UIKit.MUTED))
		h.add_child(info)
		if not d.is_empty():
			var slot := s
			if not in_game:
				h.add_child(UIKit.button("Load", func(): load_requested.emit(slot), 17))
			h.add_child(UIKit.button("Delete", func():
				Game.delete_slot(slot)
				_fill_saves(v), 17))
		v.add_child(h)
		v.add_child(UIKit.rule())

func _stories_tab() -> Control:
	var v := UIKit.vbox(18)
	for st in Game.STORIES:
		var seen: bool = Game.stories_seen.has(st.id) or _seen_anywhere(st.id)
		v.add_child(UIKit.label(st.title.to_upper() if seen else "LOCKED", 20, UIKit.AMBER_L if seen else UIKit.MUTED, true))
		if seen:
			for line in st.lines:
				var who: String = line[0]
				v.add_child(UIKit.para("%s — %s" % [who, line[1]], 15, UIKit.TEXT if who != "Narrator" else UIKit.MUTED, 780))
		else:
			v.add_child(UIKit.para("Play further to unlock this story.", 14))
		v.add_child(UIKit.rule())
	return v

func _notes_tab() -> Control:
	## every page found in the caves, in any save; the rest stay hidden until you find them
	var v := UIKit.vbox(14)
	var found := Game.notes_found_anywhere()
	var n := 0
	for note in Game.NOTES:
		if found.has(note.title):
			n += 1
	v.add_child(UIKit.label(tr("NOTES FOUND: %d / %d") % [n, Game.NOTES.size()], 20, UIKit.AMBER, true))
	v.add_child(UIKit.para("Pages left behind by the people the Veil took. Look for a faint glint near the cave walls.", 14))
	v.add_child(UIKit.rule())
	for note in Game.NOTES:
		if found.has(note.title):
			v.add_child(UIKit.label(Game.T(note.title).to_upper(), 18, UIKit.AMBER_L, true))
			v.add_child(UIKit.para(Game.T(note.text), 15, UIKit.TEXT, 780))
		else:
			v.add_child(UIKit.label("? ? ?", 18, UIKit.MUTED, true))
			v.add_child(UIKit.para(tr("Not found yet. Somewhere in %s.") % tr(_note_area(note)), 14))
		v.add_child(UIKit.rule())
	return v

func _note_area(note: Dictionary) -> String:
	var mark: String = note.at[0]
	for a in [["The Black Mine", ["hall1", "hall2", "shrine1"]], ["The Weeping Caves", ["weep1", "gate4", "shrine2"]],
			["The Bone Hollow", ["bone1", "statues"]], ["The Veil Gate", ["veil1", "shrine4"]]]:
		if (a[1] as Array).has(mark):
			return a[0]
	return "the caves"

func _seen_anywhere(id: String) -> bool:
	for s in range(1, 4):
		var d := Game.read_slot(s)
		if (d.get("stories_seen", []) as Array).has(id):
			return true
	return false
