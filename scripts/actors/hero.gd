class_name Hero
extends CharacterBody3D
## The father Stefan (with the mace or the sword) or the son Luka. Controlled by a player, or (Luka only) by the bot brain.

signal health_changed(hp: float, max_hp: float)
signal downed(who: Hero)
signal revived(who: Hero)

const GRAVITY := 21.0
var is_son := false
var player := 0                 # input slot
var bot := false                # son controlled by AI
var cam: FollowCam
var rig: Rig
var world: Node                 # the level (has helpers: enemies(), partner etc.)
var partner: Hero
var char_id := "stefan"
var weapon := "mace"

var max_hp := 100.0
var hp := 100.0
var state := "move"             # move, attack, dodge, climb, boost, interact, hurt, down, dead, cutscene, carried
var state_t := 0.0
var combo := 0
var queued_attack := ""
var hit_ids := {}
var air_start_y := 0.0
var plunging := false
var invuln := 0.0
var block_t := -1.0
var lock: Node3D = null
var climb_normal := Vector3.ZERO
var climb_zone = null
var down_t := 0.0
var revive_progress := 0.0
var lantern: OmniLight3D
var _flicker := 0.0
var safe_pos := Vector3.ZERO
var _safe_t := 0.0
var step_t := 0.0
var shoot_cd := 0.0
var interact_target: Node = null
var bot_brain: SonBot
var scripted_climb := false
var scripted_air := false        # a scripted leap: show the jump pose, not a walk
var climb_path := PackedVector3Array()
var max_stamina := 100.0
var stamina := 100.0
var winded := 0.0               # out of breath: no stamina comes back for a moment
var _stam_delay := 0.0
var _heal_t := -1.0
var climb_phase := 0.0
var climb_moving := 0.0
var _prev_pos := Vector3.ZERO
var _real_speed := 0.0
var slam := false               # this heavy attack is a charged ground slam
var _slam_fx := false
var _charge_light: OmniLight3D
const SLAM_CHARGE := 0.85       # seconds of holding the heavy attack for a full slam

func setup(p_char: String, p_is_son: bool, p_player: int, p_world: Node) -> void:
	char_id = p_char
	is_son = p_is_son
	player = p_player
	world = p_world
	weapon = "sling" if is_son else Game.weapon
	collision_layer = 2
	collision_mask = 1 | 4 | Props.SOLID
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3 if is_son else 0.36
	cap.height = 1.4 if is_son else 1.82
	col.shape = cap
	col.position.y = cap.height * 0.5
	add_child(col)
	rig = Rig.new()
	add_child(rig)
	rig.setup(char_id, "human", weapon, 1.42 if is_son else 1.88)
	floor_max_angle = deg_to_rad(40)    # steeper rock is a wall: climb only where the roots are
	floor_snap_length = 0.5
	safe_margin = 0.02
	if not is_son:
		lantern = OmniLight3D.new()
		lantern.light_color = Color(1.0, 0.72, 0.42)
		lantern.light_energy = 1.6
		lantern.omni_range = 9.0
		lantern.omni_attenuation = 1.4
		lantern.shadow_enabled = true
		lantern.shadow_bias = 0.08
		lantern.light_volumetric_fog_energy = 0.6
		lantern.position = Vector3(0.28, 1.05, -0.18)
		add_child(lantern)
		var lm: PackedScene = load("res://assets/polyhaven/models/wooden_lantern_01/wooden_lantern_01_1k.gltf")
		if lm:
			var lamp := lm.instantiate() as Node3D
			lamp.scale = Vector3.ONE * 0.55
			lamp.position = Vector3(0.0, -0.12, 0.0)
			var att := BoneAttachment3D.new()
			att.bone_name = "hips"
			rig.skel.add_child(att)
			var holder := Node3D.new()
			att.add_child(holder)
			holder.position = Vector3(0.2, -0.02, 0.08)
			holder.add_child(lamp)
	max_hp = Game.son_max_health() if is_son else Game.dad_max_health()
	hp = max_hp
	safe_pos = global_position if is_inside_tree() else Vector3.ZERO
	add_to_group("heroes")

func set_bot(on: bool) -> void:
	bot = on
	if on and bot_brain == null:
		bot_brain = SonBot.new(self)
	if not on:
		bot_brain = null

func hero_name() -> String:
	return "Luka" if is_son else Game.hero_info().name

func is_down() -> bool:
	return state == "down" or state == "dead"

func can_act() -> bool:
	return state in ["move"]

# ------------------------------------------------------------------ input abstraction (player or bot)
var _bot_in := {}

func in_move() -> Vector2:
	if bot:
		return _bot_in.get("move", Vector2.ZERO)
	return Inputs.move(player)

func in_pressed(a: String) -> bool:
	if bot:
		return _bot_in.get(a, false)
	return Inputs.pressed(player, a)

func in_just(a: String) -> bool:
	if bot:
		var v: bool = _bot_in.get("j_" + a, false)
		_bot_in["j_" + a] = false
		return v
	return Inputs.just_pressed(player, a)

# ------------------------------------------------------------------ main loop
func _physics_process(delta: float) -> void:
	if world == null or get_tree().paused:
		return
	state_t += delta
	invuln = maxf(0.0, invuln - delta)
	shoot_cd = maxf(0.0, shoot_cd - delta)
	_update_stamina(delta)
	if bot and bot_brain:
		_bot_in = bot_brain.think(delta)
	match state:
		"move": _st_move(delta)
		"attack": _st_attack(delta)
		"dodge": _st_dodge(delta)
		"charge": _st_charge(delta)
		"climb": _st_climb(delta)
		"down": _st_down(delta)
		"dead", "cutscene", "carried", "boost", "interact", "hurt", "scripted":
			_st_passive(delta)
	if _charge_light and state != "charge":
		_charge_light.queue_free()
		_charge_light = null
	_update_rig(delta)
	_track_safe(delta)
	if lantern:
		_flicker += delta * 9.0
		lantern.light_energy = 1.5 + sin(_flicker) * 0.06 + sin(_flicker * 2.3) * 0.05 + randf() * 0.04

func _world_dir() -> Vector3:
	if bot:
		var d: Vector3 = _bot_in.get("world_dir", Vector3.ZERO)
		return d
	var m := in_move()
	if cam:
		return (cam.right_flat() * m.x - cam.forward_flat() * m.y)
	return Vector3(m.x, 0, m.y)

func _update_stamina(delta: float) -> void:
	if is_son:
		return
	if Game.cheat("stamina"):
		stamina = max_stamina
		winded = 0.0
		return
	winded = maxf(0.0, winded - delta)
	if _stam_delay > 0.0:
		_stam_delay -= delta
		return
	if winded > 0.0:
		return
	var rate := 20.0 if blocking() else 34.0
	if state == "move" and (in_pressed("sprint") or _bot_in.get("sprint", false)) and Vector2(velocity.x, velocity.z).length() > 4.5:
		rate = -11.0
	stamina = clampf(stamina + rate * delta, 0.0, max_stamina)
	if stamina <= 0.0 and rate < 0.0:
		_exhaust()

func use_stamina(cost: float) -> bool:
	## true if the move can be done. Going below zero leaves you winded: slow, open, no stamina for a while.
	if is_son or Game.cheat("stamina"):
		return true
	if stamina < cost * 0.35 or winded > 0.0:
		return false
	stamina -= cost
	_stam_delay = 0.55
	if stamina <= 0.0:
		_exhaust()
	return true

func _exhaust() -> void:
	stamina = 0.0
	winded = 1.3
	Audio.sfx3d("hurt_dad", global_position + Vector3.UP * 1.6, -14, 0.8)

func _speed_for(dir_len: float) -> float:
	var base := 4.3 if not is_son else 4.5
	if not is_son:
		base *= Game.hero_info().speed
		if winded > 0.0:
			base *= 0.7
	if (in_pressed("sprint") or _bot_in.get("sprint", false)) and (is_son or stamina > 1.0):
		base *= 1.45
	if in_pressed("block"):
		base *= 0.45
	if Game.cheat("fast"):
		base *= 2.0
	return base * dir_len

func _st_move(delta: float) -> void:
	var dir := _world_dir()
	var dl := minf(dir.length(), 1.0)
	var want := Vector3.ZERO
	if dl > 0.05:
		want = dir.normalized() * _speed_for(dl)
	var accel := 14.0 if is_on_floor() else 4.0
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(want, 1.0 - exp(-accel * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	# facing
	var face_dir := Vector3.ZERO
	if is_instance_valid(lock) and not is_son:
		face_dir = lock.global_position - global_position
	elif dl > 0.1:
		face_dir = dir
	if face_dir.length() > 0.01:
		var target_yaw := atan2(-face_dir.x, -face_dir.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))
	# gravity / jump
	if is_on_floor():
		if plunging:
			_land_plunge()
		air_start_y = global_position.y
		if in_just("jump"):
			if _try_climb():
				return
			velocity.y = 5.5 if not is_son else 5.6     # about 70 cm: a real jump, not a flight
			Audio.sfx3d("jump", global_position, -8)
	else:
		velocity.y -= GRAVITY * delta
		air_start_y = maxf(air_start_y, global_position.y)
		if in_just("jump") and _try_climb():
			return
	move_and_slide()
	# footsteps
	if is_on_floor() and hv.length() > 0.8:
		step_t += delta * hv.length()
		if step_t > 1.3:
			step_t = 0.0
			Audio.sfx3d("step", global_position, -14 if is_son else -10, 1.15 if is_son else 1.0, 20)
	# actions
	if state != "move":
		return
	if in_just("attack"):
		if not is_on_floor() and not is_son:
			_start_plunge()
		else:
			_start_attack(false)
	elif in_just("heavy"):
		_start_attack(true, _can_charge())
	elif in_just("dodge") and is_on_floor():
		_start_dodge()
	elif in_just("interact"):
		_try_interact()
	elif in_just("command"):
		_command()
	elif in_just("call"):
		_call_partner()
	elif in_just("heal"):
		_use_herbs()
	elif in_just("lock_on") and not is_son:
		_toggle_lock()
	if in_just("block"):
		block_t = 0.0
	if in_pressed("block"):
		block_t += delta
	else:
		block_t = -1.0

func _st_passive(delta: float) -> void:
	if state == "carried" or state == "scripted":
		velocity = Vector3.ZERO
		return
	velocity.x = move_toward(velocity.x, 0, 20 * delta)
	velocity.z = move_toward(velocity.z, 0, 20 * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if state in ["boost", "interact", "hurt"] and rig.act_done and state_t > 0.2:
		state = "move"

func _update_rig(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	var moved := global_position - _prev_pos
	_prev_pos = global_position
	if delta > 0.0:
		_real_speed = lerpf(_real_speed, Vector2(moved.x, moved.z).length() / delta, 1.0 - exp(-10.0 * delta))
	if state == "scripted" and not scripted_climb and moved.length() < 3.0:
		hs = _real_speed
	var p := {
		"speed": hs if state in ["move", "attack", "scripted"] else 0.0,
		"run": clampf((hs - 3.0) / 3.0, 0.0, 1.0),
		"air": (not is_on_floor() and state == "move") or scripted_air,
		"vy": velocity.y if not scripted_air else moved.y / maxf(delta, 0.001),
		"climb": state == "climb" or scripted_climb,
		"climb_phase": climb_phase,
		"climb_move": climb_moving,
		"block": block_t >= 0.0 and state == "move" and not is_son,
		"stride": 1.0 if is_son else 1.35,
	}
	if plunging:
		p["air"] = false
	rig.tick(delta, p)

func _track_safe(delta: float) -> void:
	_safe_t += delta
	if is_on_floor() and state == "move" and _safe_t > 0.5:
		_safe_t = 0.0
		safe_pos = global_position
	if global_position.y < world.kill_y(global_position):
		# fell into the dark: no harm, just back to solid ground
		global_position = safe_pos + Vector3(0, 0.5, 0)
		velocity = Vector3.ZERO

# ------------------------------------------------------------------ combat
func _attack_names(heavy: bool) -> Array:
	if is_son:
		return ["throw"]
	if weapon == "mace":
		return ["mace_heavy"] if heavy else ["mace_1", "mace_2", "mace_3"]
	return ["sword_heavy"] if heavy else ["sword_1", "sword_2", "sword_3"]

func _can_charge() -> bool:
	return not is_son and not bot and Game.has_skill("slam")

func _start_attack(heavy: bool, charge := false) -> void:
	if is_son:
		shoot()
		return
	slam = false
	_slam_fx = false
	var cost := (36.0 if heavy else 22.0) if weapon == "mace" else (30.0 if heavy else 16.0)
	if not use_stamina(cost):
		return
	var names := _attack_names(heavy)
	var n: String = names[combo % names.size()] if not heavy else names[0]
	combo = (combo + 1) % 3 if not heavy else 0
	state = "attack"
	state_t = 0.0
	hit_ids.clear()
	queued_attack = ""
	var spd: float = Game.hero_info().combo_speed
	rig.play(n, spd)
	_soft_aim()
	Audio.sfx3d("swing_heavy" if (heavy or weapon == "mace") else "swing", global_position + Vector3.UP, -4)
	velocity.x *= 0.3
	velocity.z *= 0.3
	if charge:
		# hold the weapon up and gather strength; let go to strike
		state = "charge"
		_charge_light = OmniLight3D.new()
		_charge_light.light_color = Color(1.0, 0.7, 0.35) if weapon == "mace" else Color(0.6, 0.9, 1.0)
		_charge_light.light_energy = 0.0
		_charge_light.omni_range = 4.0
		_charge_light.position = Vector3(0, 1.9, 0)
		add_child(_charge_light)

func _st_charge(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 20 * delta)
	velocity.z = move_toward(velocity.z, 0, 20 * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	# turn slowly with the stick while charging
	var dir := _world_dir()
	if dir.length() > 0.2:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-4.0 * delta))
	var windup: float = rig.act.dur * (0.42 if weapon == "mace" else 0.32)
	rig.act_t = minf(rig.act_t, windup)
	var c := clampf(state_t / SLAM_CHARGE, 0.0, 1.0)
	if _charge_light:
		_charge_light.light_energy = c * 2.6 + (sin(state_t * 30.0) * 0.4 if c >= 1.0 else 0.0)
	if c >= 1.0 and not _slam_fx:
		_slam_fx = true
		Audio.sfx3d("upgrade", global_position + Vector3.UP, -10, 0.7)
		Inputs.vibrate(player, 0.3, 0.3, 0.15)
	if not in_pressed("heavy") or state_t > 3.0:
		slam = state_t >= SLAM_CHARGE
		_slam_fx = false
		state = "attack"
		state_t = 0.0
		rig.act_speed = 1.4 if slam else 1.0

func _soft_aim() -> void:
	var best: Node3D = lock if is_instance_valid(lock) else null
	if best == null:
		var bd := 4.5
		for e in world.enemies():
			var to: Vector3 = e.global_position - global_position
			var d := to.length()
			if d < bd and e.alive():
				bd = d
				best = e
	if best:
		var to := best.global_position - global_position
		rotation.y = atan2(-to.x, -to.z)

func _st_attack(delta: float) -> void:
	# small forward lunge in the strike
	var fwd := -global_transform.basis.z
	var pr := rig.progress()
	var lunge := 2.2 if pr > 0.25 and pr < 0.5 else 0.0
	velocity.x = fwd.x * lunge
	velocity.z = fwd.z * lunge
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if rig.in_hit_window():
		_deal_hits(rig.act_name.ends_with("heavy"), false, 0.0)
	if in_just("attack"):
		queued_attack = "light"
	elif in_just("heavy"):
		queued_attack = "heavy"
	elif in_just("dodge"):
		queued_attack = "dodge"
	if pr > 0.62 and queued_attack != "":
		var q := queued_attack
		queued_attack = ""
		state = "move"
		if q == "dodge":
			_start_dodge()
		else:
			_start_attack(q == "heavy", q == "heavy" and _can_charge())
		return
	if rig.act_done:
		state = "move"
		if state_t > 1.4:
			combo = 0

func _start_plunge() -> void:
	plunging = true
	rig.play("plunge_air")
	velocity.y = minf(velocity.y, -2.0)

func _land_plunge() -> void:
	plunging = false
	var fall := maxf(0.0, air_start_y - global_position.y)
	state = "attack"
	state_t = 0.0
	hit_ids.clear()
	rig.play("plunge_land")
	_deal_hits(true, true, fall)
	Audio.sfx3d("slam", global_position, 2)
	if cam:
		cam.add_shake(0.5 + minf(fall * 0.12, 0.8))
	Inputs.vibrate(player, 0.6, 0.9, 0.35)
	world.spawn_dust(global_position, 1.0 + fall * 0.2)

func base_damage(heavy: bool) -> float:
	if is_son:
		return 9.0 * Game.son_damage_mult()
	# the mace: slow, heavy, crushing. The sword: steady, precise, best on the ground.
	var d := (50.0 if heavy else 26.0) if weapon == "mace" else (27.0 if heavy else 14.0)
	return d * Game.dad_damage_mult() * Game.hero_info().ground_mult

func _deal_hits(heavy: bool, plunge: bool, fall: float) -> void:
	var reach := 2.5 if weapon == "mace" else 2.1
	if plunge:
		reach = 2.6 + minf(fall * 0.15, 1.5)
	var ground_slam := slam and heavy and not plunge
	if ground_slam:
		reach = 4.0
		if not _slam_fx:
			_slam_fx = true
			world.slam_ring(global_position)
			if cam:
				cam.add_shake(0.8)
			Inputs.vibrate(player, 0.8, 1.0, 0.4)
	var fwd := -global_transform.basis.z
	var hit_any := false
	for e in world.enemies():
		if not e.alive() or hit_ids.has(e.get_instance_id()):
			continue
		var to: Vector3 = e.global_position - global_position
		var flat := Vector3(to.x, 0, to.z)
		var d: float = flat.length() - e.radius
		if d > reach or absf(to.y) > 2.2 + (fall if plunge else 0.0):
			continue
		if not plunge and not ground_slam and flat.length() > 0.3 and fwd.angle_to(flat.normalized()) > deg_to_rad(90 if weapon == "mace" else 70):
			continue
		hit_ids[e.get_instance_id()] = true
		var dmg := base_damage(heavy)
		if plunge:
			var info: Dictionary = Game.hero_info()
			dmg = base_damage(true) * info.plunge_mult * (1.0 + minf(fall, 10.0) * 0.18) / info.ground_mult
		elif ground_slam:
			dmg *= 1.8 * (1.0 - clampf(d / reach, 0.0, 1.0) * 0.4)
		var light := weapon == "sword"
		e.take_hit(dmg, self, global_position, heavy or plunge, light)
		hit_any = true
	if hit_any:
		Audio.sfx3d("hit_heavy" if (heavy or plunge or weapon == "mace") else "hit", global_position + fwd * 1.2 + Vector3.UP, 0)
		if cam:
			cam.add_shake(0.25 if not heavy else 0.45)
		Inputs.vibrate(player, 0.4, 0.5 if heavy else 0.25, 0.12)
		world.hitstop(0.05 if not heavy else 0.08)

func shoot() -> void:
	if shoot_cd > 0.0:
		return
	shoot_cd = 0.75
	var target: Node3D = null
	if bot_brain and bot_brain.shoot_target:
		target = bot_brain.shoot_target
	if target == null:
		var best := 22.0
		var fwd := -global_transform.basis.z
		if cam and not bot:
			fwd = cam.forward_flat()
		for e in world.enemies():
			if not e.alive():
				continue
			var to: Vector3 = e.global_position - global_position
			if to.length() < best and fwd.angle_to(Vector3(to.x, 0, to.z).normalized()) < deg_to_rad(40):
				best = to.length()
				target = e
		if target == null:
			target = world.shoot_target_near(global_position, fwd)
	if target:
		var to := target.global_position - global_position
		rotation.y = atan2(-to.x, -to.z)
	state = "interact"
	state_t = 0.0
	rig.play("throw", 1.3)
	var w := get_tree().create_timer(0.3)
	w.timeout.connect(func():
		if not is_instance_valid(self):
			return
		var from := rig.bone_global("hand_R") + Vector3(0, 0.2, 0)
		var aim := from + (-global_transform.basis.z) * 20.0
		if is_instance_valid(target):
			aim = target.global_position + Vector3(0, 1.0 if not target.has_method("aim_height") else target.aim_height(), 0)
		world.spawn_stone(from, aim, self, base_damage(false)))
	Audio.sfx3d("sling", global_position + Vector3.UP, -6)

func _start_dodge() -> void:
	if not use_stamina(22.0):
		return
	state = "dodge"
	state_t = 0.0
	var dir := _world_dir()
	if dir.length() < 0.1:
		dir = global_transform.basis.z   # roll backwards when not moving
	else:
		rotation.y = atan2(-dir.x, -dir.z)
	dir = dir.normalized()
	velocity.x = dir.x * 7.2
	velocity.z = dir.z * 7.2
	invuln = 0.45
	rig.roll(0.55)
	Audio.sfx3d("dodge", global_position, -8)

func _st_dodge(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0, 8.0 * delta)
	velocity.z = move_toward(velocity.z, 0, 8.0 * delta)
	velocity.y -= GRAVITY * delta
	move_and_slide()
	if state_t > 0.55:
		state = "move"

func blocking() -> bool:
	return block_t >= 0.0 and state == "move" and not is_son

func take_damage(amount: float, from: Node3D, knock := 0.0) -> void:
	if invuln > 0.0 or is_down() or state == "cutscene" or state == "carried" or Game.cheat("god"):
		return
	amount *= Game.enemy_damage()
	if not is_son:
		amount /= Game.hero_info().defense
	if blocking() and from:
		var to := (from.global_position - global_position)
		if (-global_transform.basis.z).angle_to(Vector3(to.x, 0, to.z).normalized()) < deg_to_rad(80):
			if block_t < 0.22 and from.has_method("parried"):
				from.parried(self)
				Game.count("parries")
				Audio.sfx3d("parry", global_position + Vector3.UP, 0)
				world.hitstop(0.1)
				return
			stamina -= amount * 1.6
			_stam_delay = 0.6
			if stamina > 0.0:
				amount *= 0.2
				Audio.sfx3d("block", global_position + Vector3.UP, -2)
				knock *= 0.3
			else:
				# guard broken: the blow goes through and you stagger
				_exhaust()
				amount *= 0.7
				knock = maxf(knock, 3.0)
				Audio.sfx3d("hit_heavy", global_position + Vector3.UP, -2)
	hp = maxf(0.0, hp - amount)
	health_changed.emit(hp, max_hp)
	Inputs.vibrate(player, 0.7, 0.6, 0.25)
	if cam:
		cam.add_shake(0.35)
	if from and knock > 0.0:
		var push := (global_position - from.global_position)
		push.y = 0
		push = push.normalized() * knock
		velocity.x = push.x
		velocity.z = push.z
	Audio.sfx3d("hurt_son" if is_son else "hurt_dad", global_position + Vector3.UP, -2)
	if hp <= 0.0:
		go_down()
	if _heal_t >= 0.0:
		_heal_t = -1.0          # eating the herbs is interrupted by the hit
	elif amount > 8.0 and state in ["move", "attack", "charge"]:
		state = "hurt"
		state_t = 0.0
		rig.play("hit")
	invuln = maxf(invuln, 0.35)

func go_down() -> void:
	state = "down"
	state_t = 0.0
	down_t = 0.0
	revive_progress = 0.0
	plunging = false
	rig.die()
	velocity = Vector3.ZERO
	downed.emit(self)

func _st_down(delta: float) -> void:
	down_t += delta
	velocity.x = 0
	velocity.z = 0
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()

func help_revive(delta: float) -> bool:
	revive_progress += delta / 2.2
	if revive_progress >= 1.0:
		revive()
		return true
	return false

func revive(frac := 0.5) -> void:
	hp = max_hp * frac
	state = "move"
	state_t = 0.0
	rig.revive()
	invuln = 2.0
	health_changed.emit(hp, max_hp)
	revived.emit(self)

func heal_full() -> void:
	max_hp = Game.son_max_health() if is_son else Game.dad_max_health()
	hp = max_hp
	stamina = max_stamina
	winded = 0.0
	health_changed.emit(hp, max_hp)

# ------------------------------------------------------------------ climbing
var climb_u := 0.0

func _try_climb() -> bool:
	var zone = world.climb_zone_at(global_position, -global_transform.basis.z)
	if zone == null:
		return false
	start_climb(zone)
	return true

func start_climb(zone) -> void:
	## Grab the rock. The route follows the real rock face (measured with rays), so the body never sinks into it.
	climb_zone = zone
	climb_normal = zone.wall_normal
	climb_path = world.climb_route(zone, 0.3 if is_son else 0.36)
	climb_u = 0.0
	climb_moving = 0.0
	state = "climb"
	state_t = 0.0
	velocity = Vector3.ZERO
	rotation.y = atan2(climb_normal.x, climb_normal.z)
	Audio.sfx3d("climb", global_position, -6)

func _climb_pos(u: float) -> Vector3:
	if climb_path.size() < 2:
		return global_position
	var f := clampf(u, 0.0, 1.0) * (climb_path.size() - 1)
	var i := mini(int(f), climb_path.size() - 2)
	return climb_path[i].lerp(climb_path[i + 1], f - i)

func _st_climb(delta: float) -> void:
	var m := in_move()
	var up := -m.y
	if absf(up) < 0.2:
		up = 0.0
	var height := maxf(1.0, (climb_zone.top as Vector3).y - (climb_zone.base as Vector3).y)
	var before := global_position
	climb_u = clampf(climb_u + up * 1.1 * delta / height, 0.0, 1.0)
	global_position = global_position.lerp(_climb_pos(climb_u), 1.0 - exp(-12.0 * delta))
	var dy := global_position.y - before.y
	climb_phase += absf(dy) / 0.42 * PI          # one hand over the other every ~42 cm
	climb_moving = lerpf(climb_moving, 1.0 if absf(dy) > 0.002 else 0.0, 1.0 - exp(-10.0 * delta))
	velocity = Vector3.ZERO
	rotation.y = lerp_angle(rotation.y, atan2(climb_normal.x, climb_normal.z), 0.3)
	if absf(dy) > 0.002 and fmod(climb_phase, PI) < absf(dy) / 0.42 * PI:
		Audio.sfx3d("climb", global_position, -10, randf_range(0.9, 1.1))
	if climb_u >= 1.0 and up > 0.1:
		_climb_over()
		return
	if in_just("jump") or (climb_u <= 0.0 and up < -0.1):
		state = "move"
		velocity = climb_normal * 2.0

func _climb_over() -> void:
	## Mantle: hands on the edge, knee up, stand. First straight up (the rock leans away above us), then in.
	state = "scripted"
	scripted_climb = false
	rig.play("mantle")
	var start := global_position
	var top: Vector3 = climb_zone.top
	var over := Vector3(start.x, top.y + 0.08, start.z) - climb_normal * 0.25
	var tw := create_tween()
	tw.tween_property(self, "global_position", Vector3(start.x, top.y - 0.35, start.z), 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "global_position", over, 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "global_position", top, 0.3)
	tw.tween_callback(func():
		state = "move"
		velocity = Vector3.ZERO
		safe_pos = top)

func scripted_move(points: Array, speed := 3.0, then: Callable = Callable()) -> void:
	## Moves along points (Vector3 or {p:Vector3, leap:true}) ignoring physics, for boosts and story moments.
	state = "scripted"
	var tw := create_tween()
	var last := global_position
	for item in points:
		var p: Vector3 = item if item is Vector3 else item.p
		var leap: bool = (item is Dictionary) and item.get("leap", false)
		var d := last.distance_to(p)
		var to := p - last
		if Vector2(to.x, to.z).length() > 0.05:
			var yaw := atan2(-to.x, -to.z)
			tw.tween_property(self, "rotation:y", yaw, 0.12)
		if leap:
			var a := last
			var b := p
			tw.tween_callback(func(): scripted_air = true)
			tw.tween_method(func(u: float):
				global_position = a.lerp(b, u) + Vector3.UP * sin(u * PI) * (0.5 + d * 0.08), 0.0, 1.0, 0.3 + d / 8.0)
			tw.tween_callback(func(): scripted_air = false)
		else:
			tw.tween_property(self, "global_position", p, d / speed)
		last = p
	tw.tween_callback(func():
		state = "move"
		scripted_air = false
		velocity = Vector3.ZERO
		if then.is_valid():
			then.call())

# ------------------------------------------------------------------ interaction & commands
func _try_interact() -> void:
	# revive partner first
	if partner and partner.is_down() and partner.state == "down" and global_position.distance_to(partner.global_position) < 2.2:
		state = "interact"
		state_t = 0.0
		rig.play("interact", 0.5)
		partner.revive_progress = 1.0
		partner.revive(0.5)
		if is_son:
			Game.say("Luka", "Dad! Get up, please!")
		else:
			Game.say("Dad", "Get up, Luka! I've got you.")
		return
	var it = world.interactable_near(self)
	if it:
		rig.play("interact")
		it.interact(self)

func _command() -> void:
	if is_son:
		# son's command button: call for dad / ping
		Game.say("Luka", ["Dad, over here!", "This way!", "Dad, look!"].pick_random(), 2.0)
		return
	if partner and partner.bot and partner.bot_brain:
		var target: Node3D = lock if is_instance_valid(lock) else null
		partner.bot_brain.order_shoot(target)
	elif partner and not partner.bot:
		Game.say("Dad", "Luka, shoot!", 1.5)

func _use_herbs() -> void:
	## C: chew the bitter herbs: slow, you stand still, a hit wastes them. Heals Luka too if he is close.
	if is_son or Game.herbs <= 0 or hp >= max_hp - 1.0:
		if Game.herbs <= 0:
			Game.say(hero_name(), "No herbs left.", 1.4)
		return
	if not Game.cheat("herbs"):
		Game.herbs -= 1
	state = "interact"
	state_t = 0.0
	rig.play("interact", 0.55)
	_heal_t = 0.0
	Audio.sfx3d("ui_click", global_position + Vector3.UP, -10, 0.6)
	var tw := create_tween()
	tw.tween_interval(1.3)
	tw.tween_callback(func():
		if _heal_t < 0.0:
			return
		_heal_t = -1.0
		hp = minf(max_hp, hp + max_hp * 0.45)
		health_changed.emit(hp, max_hp)
		if partner and not partner.is_down() and partner.global_position.distance_to(global_position) < 4.0:
			partner.hp = minf(partner.max_hp, partner.hp + partner.max_hp * 0.35)
			partner.health_changed.emit(partner.hp, partner.max_hp)
		Audio.sfx("upgrade", -12, 1.3))

func _call_partner() -> void:
	## F: call Luka to you (or, as Luka in co-op, call your father). The partner always sees a marker.
	if partner == null:
		return
	world.ping(self)
	if is_son:
		Game.say("Luka", ["Dad, over here!", "Dad! This way!", "Dad, wait for me!"].pick_random(), 2.0)
		return
	if partner.is_down():
		Game.say("Dad", ["Luka! Hold on, I'm coming!", "Luka! Where are you?"].pick_random(), 2.0)
	else:
		Game.say("Dad", ["Luka, to me!", "Luka, come here!", "Luka! Stay close to me."].pick_random(), 1.8)
		if partner.bot and partner.bot_brain:
			partner.bot_brain.called()

func _toggle_lock() -> void:
	if is_instance_valid(lock):
		lock = null
		if cam:
			cam.lock_target = null
		return
	var best: Node3D = null
	var bd := 18.0
	var fwd := cam.forward_flat() if cam else -global_transform.basis.z
	for e in world.enemies():
		if not e.alive():
			continue
		var to: Vector3 = e.global_position - global_position
		var score := to.length() * (1.0 + fwd.angle_to(Vector3(to.x, 0, to.z).normalized()))
		if score < bd:
			bd = score
			best = e
	lock = best
	if cam:
		cam.lock_target = best

func _process(_delta: float) -> void:
	if is_instance_valid(lock) and (not lock.alive() or lock.global_position.distance_to(global_position) > 25.0):
		lock = null
		if cam:
			cam.lock_target = null
	# look at the nearest threat or the partner
	var lt = null
	if is_instance_valid(lock):
		lt = lock.global_position + Vector3.UP * 1.4
	elif world and state == "move":
		var e = world.nearest_enemy(global_position, 10.0)
		if e:
			lt = e.global_position + Vector3.UP * 1.3
	rig.look_target = lt
