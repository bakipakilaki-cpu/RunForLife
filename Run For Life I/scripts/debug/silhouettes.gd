extends Node
## Debug: renders Stefan and Luka from behind, walking, on a transparent background (for the game icon):
## godot --path . res://scripts/debug/silhouettes.tscn -- out.png
func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1200, 1200)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var w := Node3D.new()
	vp.add_child(w)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 160, 0)
	w.add_child(key)
	var rigs := []
	for spec in [["stefan", "mace", 1.86, -0.34, 0.0], ["luka", "sling", 1.42, 0.27, -0.2]]:
		var r := Rig.new()
		w.add_child(r)
		r.setup(spec[0], "human", spec[1], spec[2])
		r.position = Vector3(spec[3], 0, spec[4])
		rigs.append(r)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.fov = 26
	cam.position = Vector3(0.05, 0.75, 6.2)
	cam.look_at(Vector3(0.05, 0.95, 0), Vector3.UP)
	for i in 40:
		for k in rigs.size():
			rigs[k].tick(0.016, {"speed": 1.5})
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	print("SIL saved")
	get_tree().quit()
