extends Node
## Debug: side-view strip of the gait (--gait=out.png [--who=stefan]). Rows: walk 1.4, jog 4.3, sprint 6.2 m/s.
## Six frames across one full stride each. Floor lines every 0.25 m show whether the feet slide.

var out := ""
var who := "stefan"
const W := 360
const H := 460

func _ready() -> void:
	_run()

func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.12, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.62)
	env.ambient_light_energy = 0.6
	we.environment = env
	root.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.4
	key.rotation_degrees = Vector3(-30, 20, 0)
	root.add_child(key)
	for i in 160:
		var line := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.01, 0.002, 1.6)
		line.mesh = bm
		line.material_override = Mats.plain(Color(0.5, 0.5, 0.5) if i % 4 else Color(0.85, 0.6, 0.2), 0.9)
		line.position = Vector3(-5.0 + i * 0.25, 0.001, 0)
		root.add_child(line)
	var rig := Rig.new()
	root.add_child(rig)
	var h := 1.42 if who == "luka" else 1.86
	rig.setup(who, "human", "sling" if who == "luka" else Game.weapon, h)
	rig.rotation.y = -PI / 2.0                         # facing +X
	var cam := Camera3D.new()
	cam.fov = 38
	root.add_child(cam)
	var speeds := [1.4, 4.3, 6.2]
	var sheet := Image.create(W * 6, H * speeds.size(), false, Image.FORMAT_RGBA8)
	var dt := 1.0 / 60.0
	for row in speeds.size():
		var v: float = speeds[row]
		rig.position = Vector3(-4.0, 0, 0)
		for i in 90:                                   # settle into the gait
			rig.position.x += v * dt
			rig.tick(dt, {"speed": v})
		# advance to the start of a cycle (left foot in front)
		var guard := 0
		while fmod(rig.phase, TAU) > 0.15 and guard < 400:
			rig.position.x += v * dt
			rig.tick(dt, {"speed": v})
			guard += 1
		var p0 := rig.phase
		for f in 6:
			var target := p0 + TAU * f / 6.0
			guard = 0
			while rig.phase < target and guard < 400:
				rig.position.x += v * dt
				rig.tick(dt, {"speed": v})
				guard += 1
			cam.position = Vector3(rig.position.x, h * 0.55, h * 2.4)
			cam.look_at(Vector3(rig.position.x, h * 0.5, 0))
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(img, Rect2i(0, 0, W, H), Vector2i(f * W, row * H))
	sheet.save_png(out)
	print("GAIT ", out)
	get_tree().quit()
