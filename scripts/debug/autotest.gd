extends Node
## Automatic play-through of the whole game (run with:  godot --path . -- --quick --test [--shotdir=DIR]).
## Drives the father like a player (move, attack, jump, interact) and checks that every part works.

var main: Node
var level: Level
var dad: Hero
var son: Hero
var fails := 0
var shotdir := ""

func _ready() -> void:
	_run()

func _check(name: String, ok: bool, info := "") -> void:
	print(("PASS  " if ok else "FAIL  ") + name + ("   [" + info + "]" if info != "" else ""))
	if not ok:
		fails += 1

func _wait(t: float) -> void:
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < end:
		if is_instance_valid(level) and level.in_story():
			level.skip_story()
		var hud: Node = main.hud
		if hud and hud.get("shop") and is_instance_valid(hud.shop):
			hud.shop.closed.emit()
		await get_tree().process_frame

func _drive(dir: Vector3, extra := {}) -> void:
	dad.bot = true
	dad.bot_brain = null
	var d := {"world_dir": dir}
	d.merge(extra)
	dad._bot_in = d

func _stop() -> void:
	_drive(Vector3.ZERO)

func _god(on: bool) -> void:
	dad.invuln = 1e6 if on else 0.0
	son.invuln = 1e6 if on else 0.0

func _go(mark: String, off := 0, side := 0.0) -> void:
	var p := level.floor_at(level.at(mark, off, side))
	level.place_heroes(p, level.yaw_at(level.M(mark, off)))
	level.progress_i = level.M(mark, off)       # a teleport, not a walk: let the triggers ahead fire
	for t in level.triggers:
		if int(t.i) < level.progress_i:
			t.fired = true
	await _wait(0.4)

func _shot(name: String) -> void:
	if shotdir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shotdir.path_join(name + ".png"))

func _nearest_it(p: Vector3) -> Interactable:
	var best: Interactable = null
	var bd := 1e9
	for it in level.interactables:
		var d: float = (it as Node3D).global_position.distance_to(p)
		if d < bd:
			bd = d
			best = it
	return best

func _gate_open(id: String) -> bool:
	return level.gates.has(id) and level.gates[id].is_open

func _run() -> void:
	level = main.level
	dad = level.dad
	son = level.son
	await _wait(1.0)
	_god(true)
	print("---- RunForLife I automatic play test ----")

	# 1. every part of the cave has a floor under it
	var holes := []
	var space := level.get_world_3d().direct_space_state
	for i in range(0, level.cave.samples.size(), 2):
		var c: Vector3 = (level.S(i).c as Vector3) + (level.S(i).t as Vector3) * 0.12 + (level.S(i).s as Vector3) * 0.07
		var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 2.0, c + Vector3.DOWN * 6.0, 1)
		if space.intersect_ray(q).is_empty():
			holes.append(i)
	var near_marks := []
	for hi in holes:
		for mk in level.marks:
			if absi(int(level.marks[mk]) - int(hi)) < 6:
				near_marks.append("%d~%s" % [hi, mk])
	_check("floor everywhere along the path", holes.is_empty(), "holes at samples %s %s" % [holes, near_marks])

	# 1b. solid walls: run, jump and roll into the rock all along the cave; nobody may get out or up the walls
	var escapes := []
	var too_high := []
	var saved_fired := []
	for t in level.triggers:
		saved_fired.append(t.fired)
		t.fired = true                       # walking the walls must not start fights and bosses
	var climb_is: Array = []
	for z in level.climb_zones:
		climb_is.append(z.i)
	for i in range(8, level.cave.samples.size() - 6, 23):
		var near_cliff := false
		for ci in climb_is:
			if absi(i - int(ci)) < 8:
				near_cliff = true
		if near_cliff:
			continue
		var s0: Dictionary = level.S(i)
		for sgn in [-1.0, 1.0]:
			level.place_heroes(level.floor_at(s0.c), level.yaw_at(i))
			await _wait(0.15)
			var wall_dir: Vector3 = (s0.s as Vector3) * sgn
			var top_y := -1e9
			for k in 16:
				var extra := {"j_jump": k % 2 == 0, "sprint": true}
				if k % 5 == 4:
					extra["j_dodge"] = true
				_drive((wall_dir + (s0.t as Vector3) * sin(k * 0.7) * 0.4).normalized(), extra)
				await _wait(0.16)
				top_y = maxf(top_y, dad.global_position.y - (s0.c as Vector3).y)
			_stop()
			# is there rock between the middle of the tunnel and him? then he went through it
			var j: int = level.cave.nearest(dad.global_position)
			var mid: Vector3 = (level.S(j).c as Vector3) + Vector3.UP * 1.2
			var q := PhysicsRayQueryParameters3D.create(mid, dad.global_position + Vector3.UP * 1.2, 1)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and (hit.position as Vector3).distance_to(dad.global_position + Vector3.UP * 1.2) > 0.6:
				escapes.append("%d:%.1fm" % [i, (hit.position as Vector3).distance_to(dad.global_position)])
			if top_y > 2.3:
				too_high.append("%d:%.1fm" % [i, top_y])
	_check("walls are solid (nobody gets through the rock)", escapes.is_empty(), "behind rock at %s" % [escapes])
	for k in level.triggers.size():
		level.triggers[k].fired = saved_fired[k]
	level.progress_i = 0
	level._arena.clear()
	_check("no climbing up the cave walls", too_high.is_empty(), "got up to %s" % [too_high])
	# behind the start: the first wall
	level.place_heroes(level.floor_at(level.S(3).c), level.yaw_at(3))
	await _wait(0.2)
	_drive(-(level.S(3).t as Vector3), {"sprint": true})
	await _wait(3.0)
	_stop()
	var behind := (dad.global_position - (level.S(0).c as Vector3)).dot(level.S(0).t)
	_check("cannot walk out through the wall behind the start", behind > -1.2, "%.1f m behind the first ring" % behind)

	# 2. walking
	await _go("start", 2)
	var p0 := dad.global_position
	var fwd: Vector3 = (level.at("start", 6) - level.at("start", 2)).normalized()
	_drive(fwd)
	await _wait(2.5)
	_stop()
	_check("father walks", dad.global_position.distance_to(p0) > 4.0 and dad.is_on_floor(),
		"moved %.1f m" % dad.global_position.distance_to(p0))
	await _wait(1.0)
	_check("Luka follows", son.global_position.distance_to(dad.global_position) < 6.0,
		"%.1f m behind" % son.global_position.distance_to(dad.global_position))

	# 3. combat with real attacks
	await _go("tut1", 0)
	var m := level.spawn_monster("ghoul", dad.global_position - dad.global_transform.basis.z * 2.2, "idle")
	m.active = true
	var hp0 := m.hp
	for k in 30:
		if not m.alive():
			break
		var to := m.global_position - dad.global_position
		to.y = 0
		_drive(to.normalized() * (0.3 if to.length() > 1.6 else 0.0), {"j_attack": true})
		await _wait(0.25)
	_stop()
	_check("light attacks hurt and kill a ghoul", not m.alive() or m.hp < hp0, "hp %.0f -> %.0f" % [hp0, m.hp if is_instance_valid(m) else 0.0])
	var coins_before := Game.coins
	await _wait(2.5)
	_check("coins are picked up", Game.coins > coins_before or Game.coins > 0, "coins %d" % Game.coins)

	# 4. climbing
	for zi in level.climb_zones.size():
		var z = level.climb_zones[zi]
		var base: Vector3 = z.base
		var top: Vector3 = z.top
		var wall: Vector3 = -(z.wall_normal as Vector3)
		level.place_heroes(level.floor_at(base - wall * 0.6), atan2(-wall.x, -wall.z))
		await _wait(0.5)
		print("  zone %d base=%s top=%s dad=%s" % [zi, base, top, dad.global_position])
		_drive(wall, {"j_jump": true, "move": Vector2(0, -1)})
		await _wait(0.3)
		var climbed: bool = dad.state == "climb"
		_drive(wall, {"move": Vector2(0, -1)})
		var inside_rock := 0
		var probe := PhysicsShapeQueryParameters3D.new()
		var sph := SphereShape3D.new()
		sph.radius = 0.2
		probe.shape = sph
		probe.collision_mask = 1
		for k in 40:
			await _wait(0.1)
			if dad.state == "climb":
				for hgt in [0.4, 1.0, 1.5]:
					probe.transform = Transform3D(Basis(), dad.global_position + Vector3.UP * hgt)
					if not space.intersect_shape(probe, 1).is_empty():
						inside_rock += 1
		_stop()
		_check("climbing stays on the rock face, not inside it %d" % (zi + 1), inside_rock == 0, "%d probes inside rock" % inside_rock)
		_check("climb wall %d" % (zi + 1), climbed and dad.global_position.y > top.y - 0.8,
			"state seen=%s y=%.1f top=%.1f" % [climbed, dad.global_position.y, top.y])
		await _wait(5.0)
		_check("Luka climbs after his father %d" % (zi + 1), son.global_position.y > top.y - 1.2,
			"son y=%.1f" % son.global_position.y)

	# 5. lamps puzzle (wrong order first)
	await _go("lamps", -4)
	var cart := _nearest_it(level.at("lamps", -2, 4.2))
	var bones := _nearest_it(level.at("lamps", 3, -4.6))
	var water := _nearest_it(level.at("lamps", -6, -4.0))
	water.interact(dad)
	await _wait(1.5)
	_check("wrong lamp order resets", water.enabled and not _gate_open("gate1"))
	for it in [cart, bones, water]:
		print("  lamp ", it.global_position, " enabled=", it.enabled)
		it.interact(dad)
		await _wait(0.4)
	await _wait(1.5)
	_check("lamps open gate 1", _gate_open("gate1"))

	# 5b. the first ambush arena: doors close, three waves, doors open
	await _go("pit", -9)
	_drive((level.at("pit") - dad.global_position).normalized())
	await _wait(1.2)
	_stop()
	await _wait(3.5)
	_check("arena closes its doors", not _gate_open("pit_in_door") and not _gate_open("pit_out_door"))
	for w in 3:
		await _wait(3.5)
		await _kill_all()
	await _wait(4.0)
	_check("arena opens after three waves", _gate_open("pit_out_door") and Game.solved.get("pit", false))

	# 6. shrine
	await _go("shrine1", -2)
	_nearest_it(level.at("shrine1", -2)).interact(dad)
	await _wait(0.6)
	_check("shrine saves the checkpoint", Game.checkpoint == "shrine1" and not Game.read_slot(Game.slot).is_empty())

	# 7. the Foreman
	await _boss("foreman", "gate2")

	# 8. boost puzzle
	await _go("boost", -3)
	son.global_position = dad.global_position + Vector3(0.8, 0.2, 0.8)
	var boost := _nearest_it(level.at("boost", -3) + (level.S(level.M("boost", -3)).s as Vector3) * (float(level.S(level.M("boost", -3)).w) - 2.3))
	boost.interact(dad)
	await _wait(7.0)
	_check("boost Luka to the chain opens gate 3", _gate_open("gate3"), "son y=%.1f" % son.global_position.y)

	# 9. runes: two by hand, the high one with Luka's sling
	await _go("runes", -4)
	_nearest_it(level.at("runes", -6, -5.0)).interact(dad)
	await _wait(0.5)
	_nearest_it(level.at("runes", 2, 5.4)).interact(dad)
	await _wait(0.5)
	var target: Node3D = null
	for t in get_tree().get_nodes_in_group("shoot_targets"):
		target = t
	if target:
		level.spawn_stone(son.global_position + Vector3.UP * 1.3, target.global_position, son, 10.0)
		await _wait(2.0)
	_check("runes + sling open gate 4", _gate_open("gate4"))
	await _kill_all()

	# 10. the Weeper
	await _boss("weeper", "gate5")

	# 11. statues
	await _go("statues", -2)
	await _kill_all()
	for k in 3:
		var off: Array = [[-3, -4.5], [1, 4.8], [5, -3.8]][k]
		var it := _nearest_it(level.at("statues", off[0], off[1]))
		for n in (4 - [1, 2, 3][k]):
			dad.state = "move"
			it.interact(dad)
			await _wait(0.9)
	_check("statues open gate 6", _gate_open("gate6"))

	# 12. the Hollow Warden
	await _boss("warden", "exit_gate")
	await _wait(3.0)
	_check("portal dies with the Warden", not level.portal_node.get_node("Disc").visible)
	_check("the cave starts to collapse", level._collapse)
	_check("checkpoint after the Warden", Game.checkpoint == "portal")

	# 13. both down -> back to the last checkpoint, the collapse goes on
	await _go("exit_gate", 4)
	await _wait(0.5)
	_god(false)
	dad.go_down()
	son.go_down()
	await _wait(5.0)
	var sp: Array = level.shrine_spawn(Game.checkpoint)
	_check("defeat returns to the last checkpoint", not dad.is_down() and dad.global_position.distance_to(sp[0]) < 8.0,
		"checkpoint %s dist %.1f" % [Game.checkpoint, dad.global_position.distance_to(sp[0])])
	_god(true)

	# 14. run out of the cave: that is the end of the game
	await _go("cave_mouth", -6)
	await _shot("t_exit_tunnel")
	var n: int = level.cave.samples.size()
	var out_dir: Vector3 = level.S(n - 1).t
	for k in 30:
		if level._escaped:
			break
		_drive(out_dir, {"sprint": true})
		await _wait(0.2)
	_stop()
	_check("walking out of the cave mouth ends the game", level._escaped)
	await _wait(1.5)
	await _shot("t_escape")
	await _wait(14.0)
	_check("ending returns to the lobby with credits", main.menu != null)
	print("---- done: %d failed ----" % fails)
	get_tree().quit(1 if fails > 0 else 0)

func _kill_all() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Monster and e.alive() and not (e is Boss):
			e.take_hit(9999.0, dad, e.global_position, true, true)
	await _wait(0.5)

func _boss(type: String, exit_gate: String) -> void:
	await _kill_all()
	await _go(type + "_door", 2)
	_drive((level.at(type) - dad.global_position).normalized())
	await _wait(2.0)
	_stop()
	var b: Boss = level.boss
	_check("%s fight starts and the door closes" % type, b != null and not _gate_open(type + "_door"),
		"dad state=%s pos=%s progress=%d trigger=%d" % [dad.state, dad.global_position, level.progress_i, level.M(type + "_door", 4)])
	if b == null:
		return
	await _wait(2.5)
	await _shot("t_boss_" + type)
	# fight for real for a while
	var hp0 := b.hp
	for k in 24:
		if not b.alive():
			break
		var to := b.global_position - dad.global_position
		to.y = 0
		_drive(to.normalized() * (0.6 if to.length() > 2.6 else 0.0), {"j_attack": true, "j_command": k % 6 == 0})
		await _wait(0.25)
	_stop()
	_check("%s takes damage from attacks" % type, b.hp < hp0, "hp %.0f -> %.0f" % [hp0, b.hp])
	# then finish it, phase by phase
	var minions_seen := false
	while is_instance_valid(b) and b.alive():
		b.take_hit(b.max_hp * 0.12, dad, b.global_position + Vector3.UP, true, false)
		await _wait(0.6)
		if level.encounters.has("boss_minions"):
			minions_seen = true
	_check("%s summons minions" % type, minions_seen)
	await _wait(4.0)
	_check("%s defeated -> exit opens" % type, level.boss == null and (exit_gate == "" or _gate_open(exit_gate)))
	await _kill_all()
