extends Node
## Quick check of the version 1.3 features (run with:  godot --path . -- --quick --notut --nostory --newtest).
## Spitter and acid, burning stones, ground slam, herb pouch, notes, New Game+, the end screen and the shop.

var main: Node
var fails := 0

func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func():
		print("NEWTEST TIMEOUT fails=", fails)
		get_tree().quit(2))
	_run()

func _check(name: String, ok: bool, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + name + ("   [" + info + "]" if info != "" else ""))
	if not ok:
		fails += 1

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func _run() -> void:
	Inputs.frozen = true   # keys typed on this computer meanwhile must not open the pause menu
	Game.slot = 9          # a test slot the menus never show: the player's saves stay untouched
	await _wait(1.0)
	var level: Level = main.level
	var dad: Hero = level.dad
	var son: Hero = level.son
	if level.in_story():
		level.skip_story()
	_check("ten notes placed", level.interactables.filter(func(it): return is_instance_valid(it) and String(it.prompt).begins_with("Read: ")).size() == Game.NOTES.size())
	# the spitter keeps its distance and spits acid
	dad.invuln = 0.0
	var fwd := -dad.global_transform.basis.z
	var sp: Monster = level.spawn_monster("spitter", dad.global_position + fwd * 8.0, "alert")
	_check("spitter spawns with its own look", sp.cfg.has("spit") and sp.eye_light != null)
	var hp0 := dad.hp + son.hp
	var spat := false
	for k in 300:
		await get_tree().physics_frame
		if not level._globs.is_empty():
			spat = true
		if k % 30 == 0:
			dad.invuln = 0.0
			son.invuln = 0.0
	_check("spitter spits acid", spat)
	_check("acid hurts", dad.hp + son.hp < hp0, "hp %.0f -> %.0f" % [hp0, dad.hp + son.hp])
	var d: float = sp.global_position.distance_to(dad.global_position)
	_check("spitter keeps its distance", d > 3.0, "%.1f m" % d)
	# Luka's burning stones
	Game.skills.append("fire_stones")
	var hp1 := sp.hp
	sp.ignite(son, 5.0 * Game.son_damage_mult())
	await _wait(1.6)
	_check("fire burns", sp.hp < hp1 and sp.burn_t > 0.0, "%.0f -> %.0f" % [hp1, sp.hp])
	sp.take_hit(9999.0, dad, sp.global_position, true, true)
	_check("burning monster dies cleanly", not sp.alive() and sp._fire_light == null)
	# the father's ground slam: two ghouls around him, hold heavy, let go
	Game.skills.append("slam")
	var g1: Monster = level.spawn_monster("ghoul", dad.global_position + fwd * 2.0, "alert")
	var g2: Monster = level.spawn_monster("ghoul", dad.global_position - fwd * 2.0, "alert")
	await _wait(0.3)
	var before := g1.hp + g2.hp
	dad.state = "move"
	dad.stamina = dad.max_stamina
	dad.invuln = 6.0                        # the ghouls must not interrupt the charge in this test
	dad.bot = true                          # hold the heavy button through the bot input
	dad._bot_in = {"heavy": true}
	dad._start_attack(true, true)
	_check("heavy attack starts charging", dad.state == "charge")
	await _wait(1.1)
	_check("still charging while held", dad.state == "charge")
	dad._bot_in = {}                        # let go
	await get_tree().physics_frame
	await get_tree().physics_frame
	dad.bot = false
	_check("charged slam released", dad.slam and dad.state == "attack", "%s %.2f slam %s, %d fps" % [dad.state, dad.state_t, dad.slam, Engine.get_frames_per_second()])
	await _wait(1.2)
	_check("slam hits all around (front and back)", g1.hp < g1.max_hp and g2.hp < g2.max_hp, "%.0f -> %.0f" % [before, g1.hp + g2.hp])
	for g in [g1, g2]:
		if g.alive():
			g.take_hit(9999.0, dad, g.global_position, true, true)
	# herb pouch
	var hm := Game.herbs_max()
	Game.coins = 1000
	_check("buy herb pouch", Game.buy_skill("pouch") and Game.herbs_max() == hm + 1 and Game.herbs == hm + 1)
	_check("cannot buy twice", not Game.buy_skill("pouch"))
	# shop opens with the abilities
	main.hud.open_shop()
	await _wait(0.3)
	_check("shop shows 4 upgrades + 3 abilities", main.hud.shop.list.get_child_count() == 4 + 2 + 3)
	main.hud.shop.closed.emit()
	await _wait(0.2)
	# stats and the end screen
	Game.notes_found = ["A miner's last page"]
	var rows: Array = load("res://scripts/ui/menu.gd").journey_rows()
	_check("journey rows", rows.size() == 9 and String(rows[8][1]) == "1 / 10" and int(String(rows[3][1])) >= 2, str(rows))
	# New Game+
	var eh := Game.enemy_health()
	Game.solved["finished"] = true
	Game.save_game()
	_check("finished save shows in the slot", Game.slot_finished(Game.slot))
	var up := Game.upgrades.duplicate()
	Game.start_new_game_plus()
	_check("NG+ keeps upgrades and abilities", Game.ng == 1 and Game.upgrades == up and Game.has_skill("slam") and Game.solved.is_empty())
	_check("NG+ monsters stronger", Game.enemy_health() > eh and Game.max_upgrade() == 7)
	var sv := Game.read_slot(Game.slot)
	_check("NG+ saved", int(sv.get("ng", 0)) == 1 and (sv.get("skills", []) as Array).has("pouch"))
	# the notes tab
	var sp_panel := SettingsPanel.new()
	main.add_child(sp_panel)
	await _wait(0.2)
	_check("notes tab", sp_panel.tabs.get_tab_count() == 7)
	sp_panel.queue_free()
	Game.delete_slot(Game.slot)
	print("NEWTEST DONE fails=", fails)
	get_tree().quit(1 if fails > 0 else 0)
