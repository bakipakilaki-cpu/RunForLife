extends Node
## Films a short piece of real play for ads (developer aid, never runs in the game itself).
## godot --write-movie out.avi --fixed-fps 30 -- --win --quick --notut --nostory --nohud --trailer=weep1 --foes=ghoul,crawler --secs=5
## --boss=foreman|weeper|warden films a boss instead. --yaw=0.9 puts the camera to the side.
var opt := {}
var level: Level
var main: Node

func _ready() -> void:
	main = get_parent()
	Inputs.frozen = true         # keys and clicks on this computer meanwhile must not pause the film
	_run()

func _run() -> void:
	await get_tree().create_timer(1.5).timeout
	level = main.level
	if level.in_story():
		level.skip_story()
	main.hud.visible = false
	var dad := level.dad
	dad.invuln = 1e6
	level.son.invuln = 1e6
	if opt.has("coop"):
		level.son.set_bot(true)      # two players on screen, both played by the game
	if opt.has("boss"):
		var kind: String = opt.boss
		level.place_heroes(level.floor_at(level.at(kind, -2)), level.yaw_at(level.M(kind)))
		level.start_boss(kind, kind + "_door", "")
		level.boss.global_position = level.floor_at(level.at(kind, 1))
	else:
		var mark: String = opt.trailer
		level.place_heroes(level.floor_at(level.at(mark, int(opt.get("off", "0")))), level.yaw_at(level.M(mark)))
		var i := 0
		for t in String(opt.get("foes", "ghoul,crawler")).split(","):
			var side := dad.global_transform.basis.x * (1.6 * float(i % 3 - 1))
			var m := level.spawn_monster(t, level.floor_at(dad.global_position - dad.global_transform.basis.z * (5.0 + i) + side), "idle")
			m.active = true
			i += 1
	await get_tree().create_timer(0.4).timeout
	dad.bot = true
	dad.bot_brain = null
	var end := float(opt.get("secs", "5"))
	var t := 0.0
	var beat := 0
	var next := 0.0
	print("ROLL ", Engine.get_frames_drawn())
	while t < end:
		var foe: Monster = null
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is Monster and e.alive() and (foe == null or e.global_position.distance_to(dad.global_position) < foe.global_position.distance_to(dad.global_position)):
				foe = e
		var d := {"world_dir": Vector3.ZERO}
		if foe:
			var to := foe.global_position - dad.global_position
			to.y = 0
			if to.length() > 2.3:
				d.world_dir = to.normalized() * (1.0 if to.length() > 4.0 else 0.6)
			else:
				d.world_dir = to.normalized() * 0.05
				if t >= next:
					beat += 1
					next = t + 0.55
					d["j_heavy" if beat % 3 == 0 else "j_attack"] = true
			var cam: FollowCam = main.cams[0]
			if opt.has("coop"):
				main.cams[1].yaw = lerp_angle(main.cams[1].yaw, atan2(-to.x, -to.z) - 0.5, 0.06)
			cam.yaw = lerp_angle(cam.yaw, atan2(-to.x, -to.z) + float(opt.get("yaw", "0.8")), 0.06)
			cam.pitch = float(opt.get("pitch", "-0.12"))
		dad._bot_in = d
		await get_tree().process_frame
		t += get_process_delta_time()
	get_tree().quit()
