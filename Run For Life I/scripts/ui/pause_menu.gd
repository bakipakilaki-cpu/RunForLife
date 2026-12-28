extends Control
## Pause menu (game frozen): resume, settings, controls, stories, back to the last shrine, save and quit.

signal resume
signal quit_to_menu

var box: Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.015, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	box = Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(box)
	_main()

func _clear() -> void:
	for c in box.get_children():
		c.queue_free()

func _main() -> void:
	_clear()
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	m.add_theme_constant_override("margin_left", 90)
	m.add_theme_constant_override("margin_top", 90)
	box.add_child(m)
	var v := UIKit.vbox(8)
	m.add_child(v)
	v.add_child(UIKit.label("PAUSED", 46, UIKit.TEXT, true))
	v.add_child(UIKit.label(tr(Game.AREAS[clampi(Game.area, 0, Game.AREAS.size() - 1)]).to_upper() + "   ·   " + tr(Game.DIFFICULTY_NAMES[Game.difficulty]), 15, UIKit.AMBER, true))
	v.add_child(UIKit.spacer(10))
	if Game.objective != "":
		v.add_child(UIKit.para(tr("Objective: ") + Game.T(Game.objective), 16, UIKit.TEXT, 520))
	v.add_child(UIKit.para(tr("Coins: %d     Playtime: %d min") % [Game.coins, int(Game.playtime / 60.0)], 15, UIKit.MUTED, 520))
	v.add_child(UIKit.spacer(18))
	var r := UIKit.button("Resume", func(): resume.emit(), 24)
	v.add_child(r)
	v.add_child(UIKit.button("Settings", func(): _settings(0), 22))
	v.add_child(UIKit.button("Controls", func(): _settings(1), 22))
	v.add_child(UIKit.button("Stories", func(): _settings(5), 22))
	v.add_child(UIKit.button("Credit Shop", _credit_shop, 22))
	if Online.admin:
		var ab := UIKit.button("Admin", _admin, 22)
		ab.add_theme_color_override("font_color", UIKit.AMBER_L)
		v.add_child(ab)
	v.add_child(UIKit.button("Return to last shrine", func():
		resume.emit()
		var lv := get_tree().get_first_node_in_group("level")
		if lv:
			lv.respawn(), 22))
	v.add_child(UIKit.button("Save and quit to lobby", func(): quit_to_menu.emit(), 22))
	v.add_child(UIKit.button("Quit game", func():
		Game.save_game()
		get_tree().quit(), 22))
	r.call_deferred("grab_focus")

func _credit_shop() -> void:
	_clear()
	var s: Control = load("res://scripts/ui/credit_shop.gd").new()
	box.add_child(s)
	s.closed.connect(_main)

func _admin() -> void:
	_clear()
	var a: Control = load("res://scripts/ui/admin_panel.gd").new()
	box.add_child(a)
	a.closed.connect(_main)
	a.go_to.connect(func(id: String):
		resume.emit()
		Game.checkpoint = id
		var lv := get_tree().get_first_node_in_group("level")
		if lv:
			lv.respawn())

func _settings(tab: int) -> void:
	_clear()
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_child(cc)
	var sp := SettingsPanel.new()
	sp.in_game = true
	cc.add_child(sp)
	sp.tabs.current_tab = tab
	sp.back.connect(_main)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and box.get_child_count() > 0 and box.get_child(box.get_child_count() - 1) is MarginContainer:
		resume.emit()
		get_viewport().set_input_as_handled()
