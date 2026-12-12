extends SceneTree

func _init() -> void:
	for n in ["stefan", "ghoul", "mace"]:
		var ps: PackedScene = load("res://assets/characters/%s.glb" % n)
		var root := ps.instantiate()
		print("== ", n)
		_walk(root, 0)
		root.free()
	quit()

func _walk(n: Node, d: int) -> void:
	var extra := ""
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		var names := []
		for i in sk.get_bone_count():
			names.append(sk.get_bone_name(i))
		extra = " bones=%d %s" % [sk.get_bone_count(), str(names.slice(0, 30))]
		var h := sk.find_bone("head")
		if h >= 0:
			extra += " head_rest_origin=" + str(sk.get_bone_global_rest(h).origin)
		var hl := sk.find_bone("hand_L")
		if hl >= 0:
			extra += " handL=" + str(sk.get_bone_global_rest(hl).origin)
	elif n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mats := []
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			mats.append(m.resource_name if m else "null")
		extra = " surfaces=%s aabb=%s" % [str(mats), str(mi.get_aabb())]
	if d < 4:
		print("  ".repeat(d), n.name, " <", n.get_class(), ">", extra)
	for c in n.get_children():
		_walk(c, d + 1)
