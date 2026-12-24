class_name Boss
extends Monster
## The Foreman, the Weeper and the Hollow Warden.

signal boss_hp(hp: float, max_hp: float)

var boss_type := "foreman"
var phase := 1
var summoned := {}
var grabbed: Hero = null
var grab_dmg := 0.0
var grab_t := 0.0
var _move_t := 0.0
var arena_center := Vector3.ZERO
var arena_radius := 12.0
var _vanish_t := 0.0
var _cry_t := 0.0
var _rage_hits := 0
var _rage_t := 0.0

const BOSSES := {
	"foreman": {"model": "foreman", "kind": "brute", "h": 2.15, "hp": 900.0, "walk": 1.5, "run": 3.4, "radius": 0.7,
		"attacks": [["slam", 26.0, 3.2, 2.6], ["sweep", 18.0, 3.4, 2.0]], "coins": [60, 60], "voice": "foreman",
		"name": "THE FOREMAN", "weapon": "pickaxe", "minion": "digger"},
	"weeper": {"model": "weeper", "kind": "tall", "h": 2.45, "hp": 820.0, "walk": 1.3, "run": 3.0, "radius": 0.55,
		"attacks": [["grab", 0.0, 4.6, 3.6], ["claw2", 20.0, 2.8, 2.2]], "coins": [80, 80], "voice": "weeper",
		"name": "THE WEEPER", "minion": "drip"},
	"warden": {"model": "warden", "kind": "tall", "h": 2.6, "hp": 1300.0, "walk": 1.4, "run": 3.2, "radius": 0.65,
		"attacks": [["sweep", 22.0, 3.6, 2.2], ["slam", 28.0, 3.0, 3.0], ["grab", 0.0, 4.2, 6.0]], "coins": [120, 120],
		"voice": "warden", "name": "THE HOLLOW WARDEN", "minion": "shade"},
}

func setup_boss(p_type: String, p_world: Node, center: Vector3, radius_: float) -> void:
	boss_type = p_type
	boss = true
	var c: Dictionary = BOSSES[p_type]
	setup(p_type, p_world, c)
	display_name = c.name
	arena_center = center
	arena_radius = radius_
	if c.has("weapon"):
		rig.give_weapon(c.weapon)
	rig.twitchy = 0.5 if p_type != "foreman" else 0.0
	aggro_range = 40.0
	add_to_group("boss")

func take_hit(dmg: float, from: Node3D, hit_pos: Vector3, heavy: bool, light: bool) -> void:
	if state == "custom" and boss_type == "weeper" and _vanish_t > 0.0:
		return
	var before := hp
	# mashing a boss makes it angry: after a quick string of blows it throws everyone back
	_rage_hits += 1
	_rage_t = 2.2
	if _rage_hits >= 5 and state != "custom":
		_rage_hits = 0
		rig.play("scream")
		Audio.sfx3d(cfg.voice + "_alert", global_position + Vector3.UP * 2, 2)
		world.shockwave(global_position, 4.2, 16.0, self)
		for c in world.cams:
			c.add_shake(0.5)
	# bosses only stagger from heavy blows and plunges
	super.take_hit(dmg, from, hit_pos, heavy and randf() < 0.35, light)
	if grabbed and hp < before:
		grab_dmg += before - hp
		if grab_dmg >= 55.0:
			_release(true)
	boss_hp.emit(hp, max_hp)
	_check_phase()

func _burn_damage(dmg: float) -> void:
	if state == "custom" and boss_type == "weeper" and _vanish_t > 0.0:
		return
	super._burn_damage(dmg)
	if state != "dead":
		boss_hp.emit(hp, max_hp)
		_check_phase()

func _check_phase() -> void:
	var f := hp / max_hp
	if f < 0.75 and not summoned.has(1):
		summoned[1] = true
		_summon(2 + Game.difficulty)
	if f < 0.5 and not summoned.has(2):
		summoned[2] = true
		phase = 2
		_summon(3 + Game.difficulty)
	if f < 0.25 and not summoned.has(3):
		summoned[3] = true
		phase = 3
		_summon(3 + Game.difficulty)
		Audio.sfx3d(cfg.voice + "_alert", global_position + Vector3.UP * 2, 4)

func _summon(n: int) -> void:
	state = "attack"
	state_t = 0.0
	cur_attack = ["summon", 0.0, 0.0, 2.0]
	hit_done = true
	rig.play("summon")
	world.boss_summon(self, cfg.minion, n)

func _die(from: Node3D) -> void:
	_release(false)
	super._die(from)
	boss_hp.emit(0.0, max_hp)
	world.boss_defeated(self)

func think(delta: float) -> void:
	if grabbed:
		_hold_grab(delta)
	match boss_type:
		"weeper":
			_cry_t -= delta
			if _cry_t <= 0.0:
				_cry_t = randf_range(4.0, 7.0)
				Audio.sfx3d("weeper_cry", global_position + Vector3.UP * 2.0, 0, randf_range(0.9, 1.05), 50)
			if _vanish_t > 0.0:
				_vanish_tick(delta)
				move_and_slide()
				return
			if state == "chase" and state_t > 6.0 and randf() < 0.004 * (2 if phase >= 2 else 1):
				_vanish()
				return
	_rage_t -= delta
	if _rage_t <= 0.0:
		_rage_hits = 0
	super.think(delta)
	if phase >= 2:
		attack_cd -= delta * (0.4 if phase == 2 else 0.8)

func _start_attack(a: Array) -> void:
	if a[0] == "grab":
		var son: Hero = world.son
		if son == null or son.is_down() or son.state == "carried" or global_position.distance_to(son.global_position) > a[2] + 0.8:
			return   # she only reaches for the boy
		target = son
	super._start_attack(a)

func _attack_tick(delta: float) -> void:
	var name: String = cur_attack[0]
	if name == "summon":
		velocity = Vector3.ZERO
		if rig.act_done:
			state = "chase"
		return
	if name == "grab":
		velocity.x = 0
		velocity.z = 0
		if target and rig.progress() < 0.4:
			_face(target.global_position - global_position, delta, 5.0)
		if rig.in_hit_window() and not hit_done:
			hit_done = true
			var son: Hero = world.son
			if son and not son.is_down() and son.global_position.distance_to(global_position) < cur_attack[2] + 1.0:
				_grab(son)
		if rig.act_done:
			state = "chase"
		return
	if (name == "slam") and rig.in_hit_window() and not hit_done:
		hit_done = true
		var p := global_position + (-global_transform.basis.z) * 2.2
		world.shockwave(p, 3.6 if phase == 1 else (4.4 if phase == 2 else 5.0), cur_attack[1], self)
		if boss_type == "foreman":
			world.rockfall(arena_center, arena_radius, 5 if phase == 1 else (9 if phase == 2 else 12))
		elif boss_type == "warden":
			world.veil_pulse(global_position)
		return
	super._attack_tick(delta)

func _grab(h: Hero) -> void:
	grabbed = h
	grab_dmg = 0.0
	grab_t = 0.0
	h.state = "carried"
	h.velocity = Vector3.ZERO
	Game.say("Luka", "DAD! HELP ME!", 2.2)
	world.hint_once("grab_" + boss_type, "She has Luka! Hit her hard to make her let go.")
	Audio.sfx3d("luka_scream", h.global_position + Vector3.UP, 2)
	state = "custom"
	state_t = 0.0
	rig.play("grab")

func _hold_grab(delta: float) -> void:
	if not is_instance_valid(grabbed):
		grabbed = null
		return
	grab_t += delta
	var hand := rig.bone_global("hand_R")
	grabbed.global_position = grabbed.global_position.lerp(hand - Vector3(0, 1.0, 0), 1.0 - exp(-10.0 * delta))
	if fmod(grab_t, 1.0) < delta:
		grabbed.hp = maxf(1.0, grabbed.hp - 4.0 * Game.enemy_damage())
		grabbed.health_changed.emit(grabbed.hp, grabbed.max_hp)
	if state == "custom":
		velocity.x = 0
		velocity.z = 0
		# drag him away from his father
		var away: Vector3 = global_position - world.dad.global_position
		away.y = 0
		if away.length() < arena_radius * 0.8:
			var v: Vector3 = away.normalized() * 1.0
			velocity.x = v.x
			velocity.z = v.z
		_face(-away, delta, 3.0)
	if grab_t > 9.0:
		var h := grabbed
		_release(false)
		h.go_down()

func _release(by_force: bool) -> void:
	if grabbed == null:
		return
	var h := grabbed
	grabbed = null
	h.state = "move"
	h.velocity = Vector3(0, 2.0, 0)
	h.global_position = global_position + (-global_transform.basis.z) * 1.3 + Vector3.UP * 0.2
	if by_force:
		state = "stagger"
		state_t = -0.6
		rig.play("stagger")
		Game.say(world.dad.hero_name(), "Let go of my son!", 2.0)
	elif state == "custom":
		state = "chase"

func _vanish() -> void:
	_vanish_t = 2.2
	state = "custom"
	collision_layer = 0
	Audio.sfx3d("weeper_cry", global_position + Vector3.UP * 2.0, 3, 0.8, 60)
	var tw := create_tween()
	tw.tween_property(rig, "scale", Vector3(1.0, 0.02, 1.0), 0.6)
	tw.tween_callback(func(): rig.visible = false)

func _vanish_tick(delta: float) -> void:
	_vanish_t -= delta
	velocity = Vector3.ZERO
	if _vanish_t <= 0.0:
		# reappear behind the father
		var dad: Hero = world.dad
		var p := dad.global_position + dad.global_transform.basis.z * 3.2
		p = world.clamp_to_floor(p, arena_center, arena_radius)
		global_position = p
		rotation.y = atan2(-(dad.global_position - p).x, -(dad.global_position - p).z)
		rig.visible = true
		rig.scale = Vector3.ONE
		collision_layer = 4
		state = "chase"
		attack_cd = 0.3
		Audio.sfx3d("weeper_scream", global_position + Vector3.UP * 2.0, 4)
		if dad.cam:
			dad.cam.add_shake(0.3)
