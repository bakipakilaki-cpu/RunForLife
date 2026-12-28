class_name SonBot
extends RefCounted
## Luka's brain when no second player controls him: follows his father, keeps out of reach of monsters,
## shoots when told (or when it is safe), revives his father, climbs where his father climbed.

var me: Hero
var shoot_target: Node3D = null
var _order_t := 0.0
var _auto_t := 3.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _flee_t := 0.0
var _talk_t := 8.0
var _climbing := false
var _called_t := 0.0
var _climb_zone = null
var _climb_t := 0.0

func _init(h: Hero) -> void:
	me = h

func order_shoot(target: Node3D) -> void:
	shoot_target = target
	_order_t = 4.0
	if target == null:
		var e = me.world.nearest_enemy(me.partner.global_position, 18.0) if me.partner else null
		shoot_target = e
		if e == null:
			shoot_target = me.world.shoot_target_near(me.global_position, -me.partner.global_transform.basis.z) if me.partner else null
	if shoot_target:
		Game.say("Luka", ["On it!", "Got it!", "Here goes!", "Take this!"].pick_random(), 1.4)
	else:
		Game.say("Luka", "I don't see anything to hit, Dad.", 2.0)

func reset() -> void:
	_climbing = false
	_called_t = 0.0
	_stuck_t = 0.0
	shoot_target = null

func called() -> void:
	_called_t = 6.0
	shoot_target = null
	_order_t = 0.0
	var wait := Audio.voice_length() + 0.25
	me.get_tree().create_timer(wait).timeout.connect(func():
		Game.say("Luka", ["Coming, Dad!", "I'm here, I'm here!", "Wait for me!"].pick_random(), 1.6))

func think(delta: float) -> Dictionary:
	var out := {"world_dir": Vector3.ZERO}
	var dad := me.partner
	if dad == null or me.state in ["scripted", "carried", "cutscene", "down", "dead"]:
		return out
	# climbing the same rock his father climbed: hand over hand, never floating
	if me.state == "climb":
		out["move"] = Vector2(0, -1)
		return out
	# called by his father: drop everything and run to him
	if _called_t > 0.0 and not _climbing:
		_called_t -= delta
		var dpos := me.partner.global_position
		var to_dad := Vector3(dpos.x - me.global_position.x, 0, dpos.z - me.global_position.z)
		if to_dad.length() < 2.2:
			_called_t = 0.0
		elif to_dad.length() > 24.0 or (_stuck_t > 1.5 and to_dad.length() > 4.0):
			_teleport_near_dad()
			_called_t = 0.0
		else:
			var wp: Vector3 = me.world.path_waypoint(me.global_position, dpos) - me.global_position
			wp.y = 0.0
			out["world_dir"] = wp.normalized()
			out["sprint"] = true
			return out
	if _climbing and (_climb_zone.top as Vector3).distance_to(me.partner.global_position) > 9.0:
		_climbing = false                       # his father went elsewhere
	if _climbing:
		var zb: Vector3 = _climb_zone.base
		var to := Vector3(zb.x - me.global_position.x, 0, zb.z - me.global_position.z)
		if to.length() < 0.5 or _climb_t > 4.0:
			me.global_position = Vector3(zb.x, me.global_position.y, zb.z)
			me.start_climb(_climb_zone)
			_climbing = false
		else:
			_climb_t += delta
			out["world_dir"] = to.normalized()
		return out
	_order_t -= delta
	_auto_t -= delta
	_talk_t -= delta
	var pos := me.global_position
	# 1. father is down: run to him and help him up
	if dad.state == "down":
		var to := dad.global_position - pos
		if Vector2(to.x, to.z).length() > 1.3:
			out.world_dir = _nav_dir(dad.global_position)
			out.sprint = true
		else:
			me.rotation.y = atan2(-to.x, -to.z)
			if dad.help_revive(delta):
				Game.say("Luka", "Dad! Get up! Please, get up!", 2.5)
		return out
	# 2. danger: something close to me
	var threat = me.world.nearest_enemy(pos, 3.2)
	if threat and threat.alive() and threat.targets_heroes():
		var away: Vector3 = pos - threat.global_position
		away.y = 0
		var toward_dad := dad.global_position - pos
		toward_dad.y = 0
		out.world_dir = (away.normalized() * 1.0 + toward_dad.normalized() * 0.5).normalized()
		out.sprint = true
		_flee_t += delta
		if _flee_t > 0.6 and me.is_on_floor() and randf() < 0.03:
			out["j_dodge"] = true
		return out
	_flee_t = 0.0
	# 3. ordered (or chose) to shoot
	if shoot_target != null and (not is_instance_valid(shoot_target) or (shoot_target.has_method("alive") and not shoot_target.alive())):
		shoot_target = null
	if shoot_target == null and _auto_t <= 0.0:
		_auto_t = randf_range(4.0, 7.0) / (1.4 if Game.difficulty == 0 else 1.0)
		var e = me.world.nearest_enemy(dad.global_position, 9.0)
		if e and e.alive() and e.global_position.distance_to(pos) < 16.0:
			shoot_target = e
			_order_t = 2.5
	if shoot_target != null and _order_t > 0.0:
		var to := shoot_target.global_position - pos
		if to.length() > 17.0:
			out.world_dir = _nav_dir(shoot_target.global_position)
		elif me.shoot_cd <= 0.0 and me.state == "move":
			me.rotation.y = atan2(-to.x, -to.z)
			out["j_attack"] = true
			if not (shoot_target.has_method("alive")):
				shoot_target = null
		return out
	shoot_target = null
	# 4. follow: stay a few steps behind and to the side of the father
	var behind := dad.global_transform.basis.z * 1.8 + dad.global_transform.basis.x * -1.1
	var goal := dad.global_position + behind
	var d := Vector2(goal.x - pos.x, goal.z - pos.z).length()
	var dy := dad.global_position.y - pos.y
	# father climbed above us: walk to the roots and climb the same wall
	if dy > 1.6 and dad.is_on_floor() and not _climbing:
		var zone = me.world.climb_zone_near(pos, 4.0)
		# only the wall his father just went up: its foot is near Luka and its top is near his father
		if zone and (zone.base as Vector3).distance_to(pos) < 6.0 and (zone.top as Vector3).distance_to(dad.global_position) < 5.0:
			_climbing = true
			_climb_zone = zone
			_climb_t = 0.0
			return out
	if d > 30.0 or (_stuck_t > 3.5 and d > 5.0):
		_teleport_near_dad()
		return out
	if d > 1.2:
		out.world_dir = _nav_dir(goal) * clampf(d / 3.0, 0.3, 1.0)
		out.sprint = d > 7.0
	# stuck detection
	if out.world_dir.length() > 0.3 and pos.distance_to(_last_pos) < 0.02:
		_stuck_t += delta
		if _stuck_t > 1.0 and me.is_on_floor():
			out["j_jump"] = true
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta)
	_last_pos = pos
	if _talk_t <= 0.0:
		_talk_t = randf_range(40.0, 80.0)
		me.world.son_idle_line()
	return out

func _nav_dir(target: Vector3) -> Vector3:
	var pos := me.global_position
	var wp: Vector3 = me.world.path_waypoint(pos, target)
	var dir := wp - pos
	dir.y = 0
	return dir.normalized() if dir.length() > 0.01 else Vector3.ZERO

func _teleport_near_dad() -> void:
	var dad := me.partner
	var p: Vector3 = me.world.path_point_behind(dad.global_position, 3.0)
	me.global_position = p + Vector3.UP * 0.3
	me.velocity = Vector3.ZERO
	_stuck_t = 0.0
