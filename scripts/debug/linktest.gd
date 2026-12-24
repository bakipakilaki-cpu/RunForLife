extends Node
## The credit shop and the admin's tools, with a real link to the app's test accounts:
##   cd accounts && GAME_TEST="godot --path .. -- --win --quick --notut --nostory --linktest=<folder>" npm run test:app

var main: Node
var shots := ""
var fails := 0

func _ready() -> void:
	get_tree().create_timer(40.0).timeout.connect(func():
		print("LINKTEST TIMEOUT")
		get_tree().quit(2))
	_run()

func _check(name: String, ok: bool, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + name + ("   [" + info + "]" if info != "" else ""))
	if not ok:
		fails += 1

func _shot(name: String) -> void:
	await get_tree().create_timer(0.7).timeout
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, name])

func _run() -> void:
	Game.slot = 9          # a test slot the menus never show
	for k in 40:
		if Online.linked:
			break
		await get_tree().create_timer(0.1).timeout
	_check("the game knows the player", Online.linked and Online.username == "Tester" and Online.admin, Online.username)
	var level: Level = main.level
	var dad: Hero = level.dad
	main.toggle_pause()
	main.pause_menu._credit_shop()
	await _shot("shop")
	var before := Online.credits
	var price := int(Online.shop.gold_mace.priceCents)
	_check("buying works", await Online.buy("gold_mace") == "" and Online.owned.has("gold_mace"))
	_check("the price was paid once", Online.credits == before - price, "%d -> %d" % [before, Online.credits])
	_check("buying again costs nothing", await Online.buy("gold_mace") != "" and Online.credits == before - price)
	Skins.wear("gold_mace", true)
	get_tree().call_group("rigs", "refresh_look")
	_check("the mace is gold", _colour(dad.rig.weapon, "mace_metal").is_equal_approx(Color(1.0, 0.74, 0.28)))
	Skins.wear("gold_mace", false)
	get_tree().call_group("rigs", "refresh_look")
	_check("and plain again", not _colour(dad.rig.weapon, "mace_metal").is_equal_approx(Color(1.0, 0.74, 0.28)))
	Skins.wear("gold_mace", true)
	get_tree().call_group("rigs", "refresh_look")
	var coins := Game.coins
	_check("coins are bought", await Online.buy("coins_500") == "")
	_check("and collected once", await Online.collect_packs() == 500 and await Online.collect_packs() == 0 and Game.coins == coins + 500, str(Game.coins))
	_check("a bought game is not a cheated game", not Game.cheated)
	main.pause_menu._admin()
	await _shot("admin")
	main.toggle_pause()
	# the admin's tools
	Game.set_cheat("god", true)
	dad.invuln = 0.0
	var hp := dad.hp
	dad.take_damage(50.0, null)
	_check("god mode", dad.hp == hp and Game.cheated)
	Game.set_cheat("god", false)
	dad.take_damage(20.0, null)
	_check("and off again", dad.hp < hp)
	Game.set_cheat("onehit", true)
	var m: Monster = level.spawn_monster("shade", dad.global_position - dad.global_transform.basis.z * 3.0, "alert")
	m.take_hit(1.0, dad, m.global_position, false, false)
	_check("one hit is enough, even for a shade", not m.alive())
	Game.set_cheat("stamina", true)
	dad.stamina = 5.0
	_check("endless stamina", dad.use_stamina(60.0) and dad.winded <= 0.0)
	Online.admin = false
	_check("no admin, no cheats", not Game.cheat("onehit"))
	Online.admin = true
	Game.save_game()
	_check("the save is marked", Game.read_slot(9).get("cheats", false) == true)
	Game.delete_slot(9)
	print("LINKTEST DONE fails=", fails)
	get_tree().quit(1 if fails else 0)

func _colour(root: Node, mat: String) -> Color:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name == mat:
				return (mi.get_active_material(s) as BaseMaterial3D).albedo_color
	return Color.BLACK
