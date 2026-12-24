class_name Rig
extends Node3D
## Visual body of an actor: the imported character, its realistic materials, weapon and procedural animation.

const WEAPON_GRIP := {
	"mace": {"rot": Vector3(90, 0, 0), "pos": Vector3(0.0, 0.075, 0.0), "scale": 1.0},
	"sword": {"rot": Vector3(90, 0, 0), "pos": Vector3(0.0, 0.075, 0.0), "scale": 1.0},
	"sling": {"rot": Vector3(0, 0, 0), "pos": Vector3(0.0, 0.06, 0.0), "scale": 1.0},
	"pickaxe": {"rot": Vector3(90, 0, 0), "pos": Vector3(0.0, 0.09, 0.0), "scale": 1.6},
}

var model: Node3D
var pivot: Node3D
var skel: Skeleton3D
var anim: ProcAnim
var hero := false             # the father or Luka: they may wear looks from the credit shop
var kind := "human"          # human, crawler, floater, brute, tall
var weapon_name := ""
var weapon: Node3D
var weapon_tip: Node3D
var height := 1.8
var t := 0.0
var phase := 0.0
var act := {}
var act_name := ""
var act_t := 0.0
var act_speed := 1.0
var act_done := true
var roll_t := -1.0
var roll_dur := 0.6
var dead_t := -1.0
var look_target = null
var twitchy := 0.0
var stance := {}

func setup(char_name: String, p_kind := "human", p_weapon := "", p_height := 1.8) -> void:
	kind = p_kind
	height = p_height
	pivot = Node3D.new()
	pivot.name = "Pivot"
	add_child(pivot)
	pivot.position.y = height * 0.5
	var ps: PackedScene = load("res://assets/characters/%s.glb" % char_name)
	model = ps.instantiate()
	pivot.add_child(model)
	model.rotation_degrees.y = 180.0
	model.position.y = -height * 0.5
	Mats.dress(model)
	hero = char_name in ["stefan", "luka"]
	if hero:
		Skins.dress(model)
		add_to_group("rigs")
	skel = model.find_children("*", "Skeleton3D", true, false)[0]
	anim = ProcAnim.new(skel, kind)
	if p_weapon != "":
		give_weapon(p_weapon)
	stance = ProcAnim.stance_human(weapon_name) if kind in ["human", "tall", "brute"] else {}

func change_weapon(w: String) -> void:
	## swap the weapon in the hands (lobby weapon choice) and hold it the right way
	if w == weapon_name:
		return
	if weapon:
		var holder := weapon.get_parent()
		holder.get_parent().remove_child(holder)
		holder.queue_free()
		weapon = null
	give_weapon(w)
	if kind in ["human", "tall", "brute"]:
		stance = ProcAnim.stance_human(weapon_name)

func give_weapon(w: String) -> void:
	if weapon:
		weapon.get_parent().queue_free()
	weapon_name = w
	var att := BoneAttachment3D.new()
	att.bone_name = "hand_R"
	skel.add_child(att)
	var ps: PackedScene = load("res://assets/characters/%s.glb" % w)
	weapon = ps.instantiate()
	att.add_child(weapon)
	var g: Dictionary = WEAPON_GRIP.get(w, WEAPON_GRIP.mace)
	weapon.rotation_degrees = g.rot
	weapon.position = g.pos
	weapon.scale = Vector3.ONE * g.scale
	Mats.dress(weapon)
	if hero:
		Skins.dress(weapon)
	weapon_tip = Node3D.new()
	weapon.add_child(weapon_tip)
	weapon_tip.position = Vector3(0, 0.75 if w != "pickaxe" else 0.9, 0)
	if w == "sword":
		var l := OmniLight3D.new()
		l.name = "BladeLight"
		l.light_color = Skins.sword_light(Color(0.55, 0.85, 1.0))
		l.light_energy = 1.4
		l.omni_range = 5.0
		l.shadow_enabled = false
		l.position = Vector3(0, 0.5, 0)
		weapon.add_child(l)

## A look was put on or taken off in the credit shop.
func refresh_look() -> void:
	Mats.dress(model)
	Skins.dress(model)
	if weapon:
		Mats.dress(weapon)
		Skins.dress(weapon)
		var l := weapon.get_node_or_null("BladeLight") as OmniLight3D
		if l:
			l.light_color = Skins.sword_light(Color(0.55, 0.85, 1.0))

func bone_global(bone: String) -> Vector3:
	var i := skel.find_bone(bone)
	if i < 0:
		return global_position
	return skel.global_transform * skel.get_bone_global_pose(i).origin

func play(name: String, speed := 1.0) -> float:
	var a := ProcAnim.action(name)
	if a.is_empty():
		return 0.0
	act = a
	act_name = name
	act_t = 0.0
	act_speed = speed
	act_done = false
	return a.dur / speed

func stop_action() -> void:
	act_done = true
	act_name = ""

func progress() -> float:
	if act_done or act.is_empty():
		return 1.0
	return clampf(act_t / act.dur, 0.0, 1.0)

func in_hit_window() -> bool:
	if act_done or act.is_empty() or act.hit.is_empty():
		return false
	var p := progress()
	return p >= act.hit[0] and p <= act.hit[1]

func roll(dur := 0.6) -> void:
	roll_t = 0.0
	roll_dur = dur

func die() -> void:
	dead_t = 0.0
	play("death")

func revive() -> void:
	dead_t = -1.0
	pivot.rotation = Vector3.ZERO
	pivot.position.y = height * 0.5
	stop_action()

## params: speed (m/s), run (0..1), air (bool), vy, climb (bool), climb_move, block (bool), crawl (bool), stride (m)
func tick(delta: float, p: Dictionary) -> void:
	t += delta
	var speed: float = p.get("speed", 0.0)
	var hscale := height / 1.8
	var v := speed / hscale                                  # speed as if he were a 1.8 m man
	var step_len := 0.42 + 0.22 * v                         # 0.73 m walking, 1.4 m jogging, 1.8 m sprinting
	var run := smoothstep(2.0, 6.0, v)
	var speed01 := clampf(v / 1.0, 0.0, 1.0)
	var stride: float = p.get("stride", 1.1) if p.get("crawl", false) else step_len * hscale
	phase += delta * speed / maxf(stride, 0.3) * PI
	var pose := stance.duplicate()
	var hips := Vector3.ZERO
	if p.get("crawl", false):
		pose = ProcAnim.crawl(phase, clampf(speed / 2.5, 0.0, 1.0))
		hips = Vector3(0, -height * 0.3, 0)
	elif kind == "floater":
		pose = ProcAnim.float_drift(t)
	elif p.get("climb", false):
		pose = ProcAnim.climb(p.get("climb_phase", 0.0), p.get("climb_move", 0.0))
		hips = Vector3(0, -absf(cos(p.get("climb_phase", 0.0))) * 0.05 * p.get("climb_move", 0.0), 0)
	elif p.get("air", false):
		pose = ProcAnim.add(pose, ProcAnim.airborne(p.get("vy", 0.0)))
	else:
		pose = ProcAnim.add(pose, ProcAnim.locomotion(phase, speed01, run, step_len))
		hips = ProcAnim.locomotion_bob(phase, speed01, run) * hscale
		pose = ProcAnim.add(pose, ProcAnim.breathe(t, 1.0 - speed01 * 0.7))
	if p.has("extra"):
		pose = ProcAnim.add(pose, p.extra)
	if p.get("block", false):
		pose = ProcAnim.add(ProcAnim.masked(pose, ["thigh_L", "thigh_R", "shin_L", "shin_R", "foot_L", "foot_R", "hips"]), ProcAnim.sample(ProcAnim.action("block"), 1.0))
	if twitchy > 0.0:
		pose = ProcAnim.add(pose, ProcAnim.twitch(t, twitchy))
	# keyframed action on top
	if not act_done:
		act_t += delta * act_speed
		var ap := ProcAnim.sample(act, progress())
		var w := 1.0
		var pr := progress()
		if pr > 0.85:
			w = (1.0 - pr) / 0.15
		if act.body == "full":
			pose = ProcAnim.mix(pose, ProcAnim.add(_neutral_for(pose), ap), w)
		else:
			var up := ProcAnim.masked(pose, ProcAnim.UPPER)
			var lower := pose.duplicate()
			for k in ProcAnim.UPPER:
				lower.erase(k)
			var upper_new := ProcAnim.mix(up, ProcAnim.add(ProcAnim.masked(stance, ProcAnim.UPPER), ap), w)
			pose = lower
			for k in upper_new:
				pose[k] = upper_new[k]
		if act_t >= act.dur:
			act_done = true
	# head look
	if look_target != null and dead_t < 0.0:
		var hp := bone_global("head")
		var to: Vector3 = (look_target as Vector3) - hp
		var local := global_transform.basis.inverse() * to
		var yaw := rad_to_deg(atan2(-local.x, -local.z))
		var pitch := rad_to_deg(atan2(local.y, Vector2(local.x, local.z).length()))
		yaw = clampf(yaw, -65.0, 65.0)
		pitch = clampf(pitch, -35.0, 35.0)
		pose["head"] = pose.get("head", Vector3.ZERO) + Vector3(-pitch * 0.6, yaw * 0.6, 0)
		pose["neck"] = pose.get("neck", Vector3.ZERO) + Vector3(-pitch * 0.3, yaw * 0.35, 0)
	anim.apply(pose, hips, delta, 22.0 if not act_done else 14.0)
	# whole-body moves
	if roll_t >= 0.0:
		roll_t += delta
		var u := clampf(roll_t / roll_dur, 0.0, 1.0)
		pivot.rotation.x = -u * TAU
		pivot.position.y = height * (0.5 - 0.22 * sin(u * PI))
		if u >= 1.0:
			roll_t = -1.0
			pivot.rotation.x = 0.0
			pivot.position.y = height * 0.5
	if dead_t >= 0.0:
		dead_t += delta
		var u := clampf(dead_t / 0.9, 0.0, 1.0)
		u = u * u
		pivot.rotation.x = lerpf(0.0, deg_to_rad(84.0), u)
		pivot.position.y = lerpf(height * 0.5, 0.16, u)

func _neutral_for(pose: Dictionary) -> Dictionary:
	var n := stance.duplicate()
	if pose.has("hips"):
		n["hips"] = pose["hips"] * 0.3
	return n

func set_visible_all(v: bool) -> void:
	visible = v
