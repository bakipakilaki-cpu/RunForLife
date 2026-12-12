class_name Gate
extends Node3D
## Iron portcullis that blocks the tunnel until a puzzle or a boss opens it.

var id := ""
var is_open := false
var bars: Node3D
var body: StaticBody3D
var shape: CollisionShape3D
var lift := 3.5

func build(width: float, height: float) -> void:
	lift = height - 0.4
	bars = Node3D.new()
	add_child(bars)
	var im := Props.iron()
	var n := maxi(4, int(width / 0.3))
	for k in n + 1:
		var x := -width * 0.5 + k * width / n
		var b := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.032
		cm.bottom_radius = 0.04
		cm.height = height + 1.0
		cm.radial_segments = 8
		b.mesh = cm
		b.material_override = im
		bars.add_child(b)
		b.position = Vector3(x, (height + 1.0) * 0.5, 0)
		# spikes at the bottom
		var sp := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.04
		sc.bottom_radius = 0.0
		sc.height = 0.16
		sc.radial_segments = 6
		sp.mesh = sc
		sp.material_override = im
		bars.add_child(sp)
		sp.position = Vector3(x, -0.06, 0)
	for y in [0.35, height * 0.45, height * 0.85]:
		var cb := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(width, 0.07, 0.06)
		cb.mesh = bm
		cb.material_override = im
		bars.add_child(cb)
		cb.position = Vector3(0, y, 0)
	body = StaticBody3D.new()
	add_child(body)
	shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width + 1.0, height + 1.0, 0.4)
	shape.shape = bs
	shape.position = Vector3(0, (height + 1.0) * 0.5, 0)
	body.add_child(shape)

func open_gate(instant := false) -> void:
	if is_open:
		return
	is_open = true
	shape.set_deferred("disabled", true)
	if instant:
		bars.position.y = lift
		return
	Audio.sfx3d("gate", global_position + Vector3.UP * 1.5, 2, 1.0, 50)
	var tw := create_tween()
	tw.tween_property(bars, "position:y", lift, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func close_gate() -> void:
	if not is_open:
		return
	is_open = false
	shape.set_deferred("disabled", false)
	Audio.sfx3d("gate_slam", global_position + Vector3.UP * 1.5, 4, 1.0, 50)
	var tw := create_tween()
	tw.tween_property(bars, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
