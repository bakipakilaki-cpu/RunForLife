extends Node
## Measures how heavy the game is to run, at eight places along the cave
## (run with:  godot --path . -- --quick --notut --nostory --win --perf [--q=0|1|2] [--novsync]).
## Prints one line per place and a summary: frame time, GPU time, draw calls (seen and for shadows), lights.

var main: Node

func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): get_tree().quit(2))
	_run()

func _wait(t: float, level: Level) -> void:
	var end := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < end:
		if level.in_story():
			level.skip_story()
		await get_tree().process_frame

func _run() -> void:
	Game.slot = 9          # a test slot the menus never show: the player's saves stay untouched
	if main._dbg.has("novsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var level: Level = main.level
	await _wait(1.5, level)
	level.dad.invuln = 1e6
	level.son.invuln = 1e6
	var vp: SubViewport = main.vps[0]
	var rid := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	print("PERF warm-up took ", level.get_meta("warmup_ms", -1), " ms")
	print("PERF window=", get_window().size, " screen_scale=", DisplayServer.screen_get_scale(), " vp=", vp.size,
		" scale3d=", vp.scaling_3d_scale, " mode=", vp.scaling_3d_mode, " quality=", Game.quality())
	var n: int = level.cave.samples.size()
	var tot := {"frame": 0.0, "gpu": 0.0, "draw": 0.0, "shadow": 0.0}
	var worst := 0.0
	var places := 8
	for k in places:
		var i := int(n * (k + 0.5) / float(places))
		level.place_heroes(level.floor_at(level.S(i).c), level.yaw_at(i))
		level.progress_i = i
		for t in level.triggers:
			t.fired = true
		if k == 2:         # one place with a fight going on
			var ts := Time.get_ticks_usec()
			for j in 5:
				level.spawn_monster(["ghoul", "crawler", "drip", "shade", "spitter"][j], level.dad.global_position + Vector3(randf_range(-3, 3), 0.5, randf_range(-6, -3)), "alert")
			print("PERF spawning 5 monsters took %.0f ms" % ((Time.get_ticks_usec() - ts) / 1000.0))
		var tw := Time.get_ticks_usec()
		var spikes := []
		var lw := tw
		while Time.get_ticks_usec() - tw < 2000000:
			if level.in_story():
				level.skip_story()
			await get_tree().process_frame
			var nw := Time.get_ticks_usec()
			if nw - lw > 50000:
				spikes.append("%.0f" % ((nw - lw) / 1000.0))
			lw = nw
		if not spikes.is_empty():
			print("PERF place %d  hitches after arriving (ms): %s" % [k, ", ".join(spikes)])
		var frames := 90
		var s := {"frame": 0.0, "gpu": 0.0, "draw": 0.0, "shadow": 0.0, "prim": 0.0, "sprim": 0.0, "cpu": 0.0, "phys": 0.0}
		var place_worst := 0.0
		var t0 := Time.get_ticks_usec()
		var last := t0
		for f in frames:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var ft := (now - last) / 1000.0
			last = now
			place_worst = maxf(place_worst, ft)
			s.gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			s.cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			s.phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			s.draw += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			s.shadow += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			s.prim += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			s.sprim += RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		s.frame = (Time.get_ticks_usec() - t0) / 1000.0
		var cam_p: Vector3 = vp.get_camera_3d().global_position
		var lights := 0
		var shadowed := 0
		for l in level.find_children("*", "Light3D", true, false):
			var ll := l as Light3D
			if ll.is_visible_in_tree() and ll.light_energy > 0.01 and ll.global_position.distance_to(cam_p) < 40.0:
				lights += 1
				if ll.shadow_enabled:
					shadowed += 1
		print("PERF place %d  frame %.1f ms (worst %.1f)  main loop %.1f ms  physics %.1f ms  draws %d  shadow draws %d  tris %dk  shadow tris %dk  lights %d (shadows %d)" % [
			k, s.frame / frames, place_worst, s.cpu / frames, s.phys / frames, s.draw / frames, s.shadow / frames, s.prim / frames / 1000, s.sprim / frames / 1000, lights, shadowed])
		tot.frame += s.frame / frames
		tot.gpu += s.gpu / frames
		tot.draw += s.draw / frames
		tot.shadow += s.shadow / frames
		worst = maxf(worst, place_worst)
	print("PERF SUMMARY  frame %.1f ms (%.0f fps)  worst %.1f ms  gpu %.1f ms  draws %d  shadow draws %d  nodes %d" % [
		tot.frame / places, 1000.0 / (tot.frame / places), worst, tot.gpu / places, tot.draw / places, tot.shadow / places,
		get_tree().get_node_count()])
	get_tree().quit()
