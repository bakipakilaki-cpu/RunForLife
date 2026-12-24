extends Control
## The admin's own corner of the pause menu: only for accounts the PB Studios database calls admin.
## A game where one of these was used is marked in its save, and it no longer unlocks trophies.

signal closed
signal go_to(checkpoint: String)

const PLACES := [["start", "The Black Mine"], ["shrine1", "The Weeping Caves"], ["shrine2", "The Bone Hollow"], ["shrine3", "The Veil Gate"], ["shrine4", "The Hollow Warden"]]

var note: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(820, 0)
	cc.add_child(p)
	var v := UIKit.vbox(8)
	p.add_child(v)
	v.add_child(UIKit.label("ADMIN", 34, UIKit.TEXT, true))
	v.add_child(UIKit.label("@" + Online.username, 16, UIKit.AMBER_L, true))
	v.add_child(UIKit.rule())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for t in [["god", "Nothing can hurt us"], ["stamina", "Endless stamina"], ["onehit", "One hit defeats monsters"], ["herbs", "Endless herbs"], ["fast", "Run twice as fast"]]:
		grid.add_child(_toggle(t[0], t[1]))
	v.add_child(UIKit.rule())
	var acts := GridContainer.new()
	acts.columns = 3
	acts.add_theme_constant_override("h_separation", 14)
	v.add_child(acts)
	acts.add_child(UIKit.button("+1000 coins", func(): _did(func():
		Game.coins += 1000
		Game.coins_changed.emit(Game.coins), "1000 coins added."), 18))
	acts.add_child(UIKit.button("All upgrades", func(): _did(func():
		for k in Game.upgrades:
			Game.upgrades[k] = Game.max_upgrade()
		for sk in Game.SKILLS:
			if not Game.has_skill(sk[0]):
				Game.skills.append(sk[0])
		get_tree().call_group("heroes", "heal_full"), "Every upgrade and ability is yours."), 18))
	acts.add_child(UIKit.button("Heal both", func(): _did(func():
		for h in get_tree().get_nodes_in_group("heroes"):
			if h.is_down():
				h.revive(1.0)
			h.heal_full(), "Father and son are healthy."), 18))
	acts.add_child(UIKit.button("Defeat all monsters", func(): _did(func():
		var lv = get_tree().get_first_node_in_group("level")
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.alive() and not e is Boss and lv:
				e.take_hit(99999.0, lv.dad, e.global_position, true, true), "The cave is quiet."), 18))
	acts.add_child(UIKit.button("A hint now", func(): _did(func(): Game.hint_time = 0.0, "The hint is ready."), 18))
	v.add_child(UIKit.rule())
	v.add_child(UIKit.label("Go to", 15, UIKit.AMBER, true))
	var go := GridContainer.new()
	go.columns = 3
	v.add_child(go)
	for pl in PLACES:
		go.add_child(UIKit.button(pl[1], _go.bind(pl[0]), 16))
	note = UIKit.para("Games where the admin helped are marked and unlock no trophies.", 14, UIKit.MUTED, 740)
	v.add_child(note)
	var back := UIKit.button("Back", func(): closed.emit(), 20)
	v.add_child(back)
	back.call_deferred("grab_focus")

func _toggle(id: String, text: String) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = Game.cheat(id)
	c.custom_minimum_size = Vector2(370, 0)
	c.toggled.connect(func(on: bool):
		Game.set_cheat(id, on)
		Audio.sfx("ui_click", -8))
	return c

func _did(fn: Callable, text: String) -> void:
	Game.cheated = true
	fn.call()
	Audio.sfx("upgrade", -6)
	note.text = text

func _go(id: String) -> void:
	Game.cheated = true
	go_to.emit(id)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
