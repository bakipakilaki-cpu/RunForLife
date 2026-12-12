class_name Monster
extends CharacterBody3D
## Common monster: ghoul, digger, crawler, drip and shade.

signal died(m: Monster)

const TYPES := {
	"ghoul": {"model": "ghoul", "kind": "human", "h": 1.86, "hp": 70.0, "guard": true, "walk": 1.4, "run": 4.4, "radius": 0.42,
		"attacks": [["claw", 12.0, 2.0, 1.4], ["claw2", 18.0, 2.2, 2.4]], "coins": [3, 7], "voice": "ghoul", "twitch": 0.8},
	"digger": {"model": "ghoul", "kind": "human", "h": 1.45, "scale": 0.78, "hp": 40.0, "evade": true, "walk": 1.6, "run": 5.0, "radius": 0.35,
		"attacks": [["claw", 9.0, 1.7, 1.2]], "coins": [2, 4], "voice": "ghoul", "burrow": true, "twitch": 1.0},
	"crawler": {"model": "crawler", "kind": "crawler", "h": 1.8, "hp": 52.0, "evade": true, "walk": 2.0, "run": 6.4, "radius": 0.5,
		"attacks": [["leap", 15.0, 4.6, 2.8], ["claw", 10.0, 1.9, 1.2]], "coins": [3, 6], "voice": "crawler", "crawl": true},
	"drip": {"model": "drip", "kind": "crawler", "h": 1.15, "hp": 26.0, "walk": 2.4, "run": 6.8, "radius": 0.35,
		"attacks": [["claw", 7.0, 1.5, 0.9]], "coins": [1, 3], "voice": "drip", "crawl": true},
	"shade": {"model": "shade", "kind": "floater", "h": 1.75, "hp": 46.0, "walk": 1.6, "run": 3.2, "radius": 0.45,
		"attacks": [["claw", 11.0, 2.1, 1.6]], "coins": [3, 6], "voice": "shade", "light_only": true, "float": 0.35},
}

var type := "ghoul"
var cfg := {}
var world: Node
var rig: Rig
var hp := 50.0
var max_hp := 50.0
var radius := 0.4
var state := "idle"            # idle, emerge, alert, chase, attack, stagger, dead, burrowed, custom
var state_t := 0.0
var target: Hero = null
var attack_cd := 1.0
var cur_attack := []
var hit_done := false
var stagger_acc := 0.0
var aggro_range := 16.0
var active := true
var home := Vector3.ZERO
var _voice_t := 2.0
var _wander := Vector3.ZERO
var _wander_t := 0.0
var eye_light: OmniLight3D
var boss := false
var display_name := ""
var guard_t := 0.0             # raised guard: light blows bounce off
var _hits_in_row := 0
var _hits_t := 0.0

func setup(p_type: String, p_world: Node, p_cfg := {}) -> void:
	type = p_type
	world = p_world
	cfg = p_cfg if not p_cfg.is_empty() else TYPES.get(type, {})
	if cfg.is_empty():
		cfg = TYPES.ghoul
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	radius = cfg.radius
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	var h: float = cfg.h
	cap.height = maxf(h * (0.55 if cfg.get("crawl", false) else 0.95), radius * 2.0 + 0.1)
	col.shape = cap
	col.position.y = cap.height * 0.5 + cfg.get("float", 0.0)
	add_child(col)
	rig = Rig.new()
	add_child(rig)
	rig.setup(cfg.model, cfg.kind, "", h / cfg.get("scale", 1.0))
	if cfg.has("scale"):
		rig.scale = Vector3.ONE * cfg.scale
	rig.twitchy = cfg.get("twitch", 0.0)
	if cfg.has("float"):
		rig.position.y = cfg.float
		eye_light = OmniLight3D.new()
		eye_light.light_color = Color(0.5, 0.85, 1.0)
		eye_light.light_energy = 0.9
		eye_light.omni_range = 4.0
		eye_light.position = Vector3(0, h * 0.92, -0.2)
		add_child(eye_light)
	max_hp = cfg.hp * Game.ENEMY_HEALTH[Game.difficulty]
	hp = max_hp
	floor_snap_length = 0.6
	add_to_group("enemies")

func alive() -> bool:
	return state != "dead"

func targets_heroes() -> bool:
	return state in ["chase", "attack", "alert"]

func aim_height() -> float:
	return cfg.h * (0.35 if cfg.get("crawl", false) else 0.65)

func emerge(from_ceiling := false) -> void:
	state = "emerge"
	state_t = 0.0
	if from_ceiling:
		rig.position.y = 6.0
		var tw := create_tween()
		tw.tween_property(rig, "position:y", cfg.get("float", 0.0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		rig.position.y = -cfg.h
		var tw := create_tween()
		tw.tween_property(rig, "position:y", cfg.get("float", 0.0), 1.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		world.spawn_dust(global_position, 0.8)
	Audio.sfx3d(cfg.voice + "_alert", global_position + Vector3.UP, -2)

func _physics_process(delta: float) -> void:
	if world == null or get_tree().paused:
		return
	state_t += delta
	attack_cd -= delta
	_voice_t -= delta
	if state == "dead":
		_gravity(delta)
		move_and_slide()
		rig.tick(delta, {"speed": 0.0, "crawl": false})
		return
	think(delta)
	var hs := Vector2(velocity.x, velocity.z).length()
	rig.tick(delta, {"speed": hs, "run": clampf((hs - 2.5) / 3.0, 0.0, 1.0), "crawl": cfg.get("crawl", false),
		"stride": 1.1 if cfg.get("crawl", false) else 1.4, "air": false})
	if _voice_t <= 0.0 and state in ["idle", "chase"]:
		_voice_t = randf_range(3.5, 9.0)
		Audio.sfx3d(cfg.voice + "_idle", global_position + Vector3.UP, -6, randf_range(0.85, 1.1), 26)

func _gravity(delta: float) -> void:
	if cfg.has("float"):
		velocity.y = 0.0
		return
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	else:
		velocity.y = -0.5

func pick_target() -> void:
	var best: Hero = null
	var bd := 1e9
	for h in world.heroes():
		if h.is_down() or h.state == "cutscene":
			continue
		var d: float = global_position.distance_to(h.global_position)
		if h.is_son:
			d *= 0.85      # they like to go for the boy
		if d < bd:
			bd = d
			best = h
	target = best

func think(delta: float) -> void:
	_gravity(delta)
	guard_t = maxf(0.0, guard_t - delta)
	_hits_t -= delta
	if _hits_t <= 0.0:
		_hits_in_row = 0
	match state:
		"emerge":
			velocity.x = 0
			velocity.z = 0
			if state_t > 1.3:
				state = "alert"
				state_t = 0.0
				rig.play("scream")
				Audio.sfx3d(cfg.voice + "_alert", global_position + Vector3.UP, 0)
		"idle":
			pick_target()
			_wander_t -= delta
			if _wander_t <= 0.0:
				_wander_t = randf_range(2.0, 5.0)
				_wander = (home + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)) - global_position)
				_wander.y = 0
			var wv: Vector3 = _wander.normalized() * cfg.walk * 0.5 if _wander.length() > 0.5 else Vector3.ZERO
			velocity.x = wv.x
			velocity.z = wv.z
			_face(wv, delta, 4.0)
			if target and active and global_position.distance_to(target.global_position) < aggro_range:
				state = "alert"
				state_t = 0.0
				rig.play("scream")
				Audio.sfx3d(cfg.voice + "_alert", global_position + Vector3.UP, 0)
		"alert":
			velocity.x = 0
			velocity.z = 0
			if target:
				_face(target.global_position - global_position, delta, 8.0)
			if state_t > 1.0:
				state = "chase"
		"chase":
			_chase(delta)
		"attack":
			_attack_tick(delta)
		"stagger":
			velocity.x = move_toward(velocity.x, 0, 10 * delta)
			velocity.z = move_toward(velocity.z, 0, 10 * delta)
			if state_t > 0.9:
				state = "chase"
		"burrowed":
			_burrow_tick(delta)
		"custom":
			pass
	move_and_slide()

func _face(dir: Vector3, delta: float, rate: float) -> void:
	dir.y = 0
	if dir.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * delta))

func _chase(delta: float) -> void:
	if target == null or target.is_down() or randf() < 0.01:
		pick_target()
	if target == null:
		state = "idle"
		return
	var to := target.global_position - global_position
	var dist := Vector2(to.x, to.z).length()
	# burrowing ghouls dive under and pop up behind you
	if cfg.get("burrow", false) and dist > 6.0 and state_t > 1.0 and randf() < 0.02:
		_burrow()
		return
	var dir: Vector3 = world.path_waypoint(global_position, target.global_position) - global_position
	dir.y = 0
	dir = dir.normalized()
	# keep apart from other monsters
	var sep := Vector3.ZERO
	for o in world.enemies():
		if o == self or not o.alive():
			continue
		var d: Vector3 = global_position - o.global_position
		d.y = 0
		if d.length() < 1.4 and d.length() > 0.01:
			sep += d.normalized() * (1.4 - d.length())
	var spd: float = cfg.run if dist > 3.0 else cfg.walk * 1.4
	var v := (dir + sep * 0.8).normalized() * spd
	velocity.x = lerpf(velocity.x, v.x, 1.0 - exp(-6.0 * delta))
	velocity.z = lerpf(velocity.z, v.z, 1.0 - exp(-6.0 * delta))
	_face(to, delta, 7.0)
	if attack_cd <= 0.0:
		for a in cfg.attacks:
			if dist <= a[2] + radius and (dist > 2.6 or a[0] != "leap"):
				_start_attack(a)
				break

func _start_attack(a: Array) -> void:
	cur_attack = a
	state = "attack"
	state_t = 0.0
	hit_done = false
	rig.play(a[0])
	attack_cd = (a[3] + randf_range(0.2, 1.0)) * Game.ENEMY_AGGRO[Game.difficulty]
	Audio.sfx3d(cfg.voice + "_attack", global_position + Vector3.UP, -2)

func _attack_tick(delta: float) -> void:
	var fwd := -global_transform.basis.z
	if cur_attack[0] == "leap":
		var pr := rig.progress()
		if pr > 0.25 and pr < 0.7:
			velocity.x = fwd.x * 9.0
			velocity.z = fwd.z * 9.0
		else:
			velocity.x = move_toward(velocity.x, 0, 30 * delta)
			velocity.z = move_toward(velocity.z, 0, 30 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0, 12 * delta)
		velocity.z = move_toward(velocity.z, 0, 12 * delta)
		if target and rig.progress() < 0.4:
			_face(target.global_position - global_position, delta, 6.0)
	if rig.in_hit_window() and not hit_done:
		for h in world.heroes():
			if h.is_down():
				continue
			var to: Vector3 = h.global_position - global_position
			var reach: float = 1.5 + radius if cur_attack[0] != "leap" else 1.3 + radius
			if Vector2(to.x, to.z).length() < reach and absf(to.y) < 1.8 and fwd.angle_to(Vector3(to.x, 0, to.z).normalized()) < deg_to_rad(70):
				hit_done = true
				h.take_damage(cur_attack[1], self, 4.0 if cur_attack[0] != "claw" else 2.0)
				Audio.sfx3d("claw_hit", h.global_position + Vector3.UP, -2)
	if rig.act_done:
		state = "chase"
		state_t = 0.0

func parried(_by: Node3D) -> void:
	if state == "dead":
		return
	state = "stagger"
	state_t = -0.8
	rig.play("stagger", 0.7)
	velocity = -(-global_transform.basis.z) * 3.0

func _anti_spam(dmg: float, from: Node3D, heavy: bool) -> float:
	## Monsters learn: mash the same light attack and a ghoul raises its arms and hits back,
	## a crawler or digger leaps out of reach. Heavy blows, the mace, parries and plunges break through.
	var hero := from as Hero
	var crushing := heavy or (hero != null and hero.weapon == "mace")
	if guard_t > 0.0:
		if heavy:
			guard_t = 0.0                       # guard broken
			return dmg * 1.25
		Audio.sfx3d("block", global_position + Vector3.UP * 1.2, -2, 0.8)
		world.spawn_dust(global_position + Vector3.UP * 1.0 - global_transform.basis.z * 0.4, 0.3)
		attack_cd = minf(attack_cd, 0.15)       # counter right away
		return dmg * (0.4 if crushing else 0.12)
	_hits_t = 2.0
	_hits_in_row += 1
	if heavy or state == "stagger":
		_hits_in_row = 0
		return dmg
	if _hits_in_row >= Game.GUARD_AFTER[Game.difficulty] + (1 if crushing else 0):
		_hits_in_row = 0
		if cfg.get("guard", false):
			guard_t = 1.8
			rig.play("block")
			attack_cd = 0.35
		elif cfg.get("evade", false) and from:
			var away := global_position - from.global_position
			away.y = 0.0
			velocity = away.normalized() * 8.0 + Vector3.UP * 2.5
			state = "stagger"
			state_t = 0.55
			attack_cd = 0.2
	return dmg

func take_hit(dmg: float, from: Node3D, hit_pos: Vector3, heavy: bool, light: bool) -> void:
	if state == "dead" or state == "burrowed":
		return
	if not boss and from:
		dmg = _anti_spam(dmg, from, heavy)
	if cfg.get("light_only", false) and not light:
		# the Veil's ghosts cannot be hurt by iron: only by light
		world.spawn_blood(global_position + Vector3.UP * cfg.h * 0.6, true)
		var away := global_position - from.global_position
		away.y = 0
		velocity = away.normalized() * 4.0
		if state != "stagger":
			state = "stagger"
			state_t = 0.4
		world.hint_once("shade_light", "Iron passes through them. Only light hurts the shades. Luka's crystal stones glow.")
		return
	hp -= dmg
	world.spawn_blood(hit_pos.lerp(global_position + Vector3.UP * aim_height(), 0.7), cfg.get("light_only", false))
	world.float_number(global_position + Vector3.UP * (cfg.h + 0.2), dmg)
	Audio.sfx3d(cfg.voice + "_hurt", global_position + Vector3.UP, -4)
	if hp <= 0.0:
		_die(from)
		return
	stagger_acc += dmg
	# while swinging, monsters shrug off light blows: no more interrupting everything by mashing
	if state == "attack" and not heavy:
		return
	if guard_t > 0.0:
		return
	if heavy or stagger_acc > max_hp * 0.55:
		stagger_acc = 0.0
		state = "stagger"
		state_t = 0.0
		rig.play("stagger")
		var away := global_position - from.global_position
		away.y = 0
		velocity = away.normalized() * (5.0 if heavy else 2.5)
	elif state in ["idle", "alert"]:
		state = "chase"
		target = from if from is Hero else target

func _die(_from: Node3D) -> void:
	state = "dead"
	state_t = 0.0
	collision_layer = 0
	collision_mask = 1
	rig.die()
	rig.twitchy = 0.0
	if eye_light:
		eye_light.queue_free()
	Audio.sfx3d(cfg.voice + "_death", global_position + Vector3.UP, 0)
	var c: Array = cfg.coins
	world.drop_coins(global_position, randi_range(c[0], c[1]))
	died.emit(self)
	var tw := create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(rig, "position:y", -1.2, 3.0)
	tw.tween_callback(queue_free)

# ------------------------------------------------------------------ burrowing
var _burrow_goal := Vector3.ZERO

func _burrow() -> void:
	state = "burrowed"
	state_t = 0.0
	collision_layer = 0
	world.spawn_dust(global_position, 0.8)
	Audio.sfx3d("burrow", global_position, 0)
	var tw := create_tween()
	tw.tween_property(rig, "position:y", -cfg.h, 0.5)
	tw.tween_callback(func(): rig.visible = false)

func _burrow_tick(delta: float) -> void:
	if target == null:
		pick_target()
	if target == null:
		return
	_burrow_goal = target.global_position + target.global_transform.basis.z * 2.0
	var to := _burrow_goal - global_position
	to.y = 0
	var v := to.normalized() * 7.0
	velocity.x = v.x
	velocity.z = v.z
	if fmod(state_t, 0.25) < delta:
		world.spawn_dust(global_position, 0.35)
	if to.length() < 0.8 or state_t > 5.0:
		state = "emerge"
		state_t = 0.6
		collision_layer = 4
		rig.visible = true
		rotation.y = atan2(-(target.global_position - global_position).x, -(target.global_position - global_position).z)
		var tw := create_tween()
		tw.tween_property(rig, "position:y", 0.0, 0.5)
		world.spawn_dust(global_position, 1.0)
		Audio.sfx3d("burrow", global_position, 2)
