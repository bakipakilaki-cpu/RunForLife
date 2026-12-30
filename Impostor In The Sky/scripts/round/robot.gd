class_name Robot
extends RefCounted
## A computer player. It knows only what a real player in its place knows: its own view and what it sees now. It
## remembers who was where, does its jobs, looks for liars, and as the Impostor it waits for lonely players.

var act: Callable                   # act.call(what, arg)
var way := Vector2.ZERO             # where it wants to walk now, length 0 to 1
var me := 0
var skill := randf_range(0.8, 1.2)  # how fast it does a job
var sharp := randf_range(0.35, 0.8)  # how much it notices and remembers
var walk := 5.2                     # metres in a second, to know if a ride is quicker

const SURE := 1.9                   # so strange that it runs to the bell
const VOTE := 0.8                   # so strange that it votes

var _doubt := {}                    # player -> how strange they look, 0 = not at all
var _with := {}                     # player -> seconds we were together since the last meeting
var _last := {}                     # player -> [time, island]
var _near := {}                     # who stood close a moment ago
var _clouds := {}
var _place := ""                    # the island I was on last

var _phase := ""
var _talk: Array = []
var _plan: Array = []               # what I want to say: [when, phrase, about]
var _named := {}                    # player -> how many times somebody said "I think it is ..."
var _vote_at := 0.0

var _to := Vector2.INF
var _path := PackedVector2Array()
var _bridge := -1
var _via := Vector2.INF             # the end of a ride I walk to
var _goal := ""                     # job, repair, look, bell, hunt, away
var _station := -1
var _busy := -1
var _until := 0.0
var _stuck := 0.0
var _was := Vector2.ZERO
var _calm := 0.0                    # the Impostor does nothing strange before this time
var _report := false

func think(dt: float, t: float, at: Vector2, v: Dictionary, spots: Dictionary, clouds: Dictionary) -> void:
	way = Vector2.ZERO
	if v.is_empty():
		return
	if v.phase != _phase:
		_new_phase(t, v)
	match v.phase:
		"talk", "vote":
			_meeting(t, v)
		"play":
			_place = Harbor.island_at(at) if Harbor.island_at(at) != "" else _place
			_look(dt, t, at, v, spots, clouds)
			if v.ride.is_empty() and _phase == v.phase:
				_play(dt, t, at, v, spots, clouds)

func _new_phase(t: float, v: Dictionary) -> void:
	var was := _phase
	_phase = v.phase
	_busy = -1
	_drop()
	match _phase:
		"talk":
			_talk = []
			_named = {}
			_plan_talk(t, v)
		"vote":
			_vote_at = t + randf_range(2.0, 9.0)
		"play":
			_with = {}
			_near = {}
			_clouds = {}
			_calm = t + randf_range(4.0, 12.0)
			if was == "result":
				for n: int in _doubt:
					_doubt[n] *= 0.8 # nobody is angry forever

# ---------------------------------------------------------------- looking

func _add(n: int, much: float) -> void:
	_doubt[n] = clampf(float(_doubt.get(n, 0.0)) + much, -1.0, 4.0)

func _look(dt: float, t: float, at: Vector2, v: Dictionary, spots: Dictionary, clouds: Dictionary) -> void:
	for c: int in clouds:
		if _clouds.has(c):
			continue
		_clouds[c] = true
		if v.role == "impostor" or not v.alive:
			continue
		var close: Array = []
		for n: int in spots:
			if n != c and not spots[n].ghost and (spots[n].pos as Vector2).distance_to(clouds[c]) < 5.0:
				close.append(n)
		for n: int in close:        # seen a moment ago and now a cloud: it happened in front of me
			_add(n, (2.2 if _near.has(c) else 1.0) * sharp / close.size())
	_near = {}
	for n: int in spots:
		var s: Dictionary = spots[n]
		if s.ghost:
			continue
		var far: float = (s.pos as Vector2).distance_to(at)
		if s.eyes:
			_add(n, 3.0)
		if far < 16.0 or randf() < sharp * dt:
			_last[n] = [t, Harbor.island_at(s.pos)]
		if far < 16.0:
			_near[n] = true
		if far < 9.0:
			_with[n] = float(_with.get(n, 0.0)) + dt

func _alone_with(at: Vector2, target: int, spots: Dictionary, v: Dictionary) -> bool:
	for n: int in spots:
		if n == target or spots[n].ghost or (v.has("mates") and v.mates.has(n)):
			continue
		var p: Vector2 = spots[n].pos
		if p.distance_to(spots[target].pos) < 15.0 or p.distance_to(at) < 12.0:
			return false
	return true

# ---------------------------------------------------------------- playing

func _drop() -> void:
	_goal = ""
	_station = -1
	_go(Vector2.INF)

func _go(to: Vector2) -> void:
	if to != _to:
		_to = to
		_via = Vector2.INF
		_path = PackedVector2Array()

func _want(goal: String, to: Vector2, station := -1) -> void:
	_goal = goal
	_station = station
	_go(to)

func _play(dt: float, t: float, at: Vector2, v: Dictionary, spots: Dictionary, clouds: Dictionary) -> void:
	if v.alive and v.role == "impostor":
		if _hunt(dt, t, at, v, spots):
			return
	elif v.alive:
		if _watch(dt, at, v, clouds):
			return
	elif v.wind and randf() < dt * 0.05:
		for c in v.crates.size():
			if (v.crates[c] as Vector2).distance_to(at) < 3.5:
				act.call("wind", c)
				break
	if _busy >= 0:                  # working
		if t >= _until:
			act.call("job_done", _busy)
			_busy = -1
			_drop()
		return
	if _goal == "":
		_next_job(at, v)
		if _goal == "":
			return
	if _via == Vector2.INF and at.distance_to(_to) < 1.2:
		if _station >= 0:
			_busy = _station
			var kind: String = Harbor.STATIONS[_station][0]
			_until = t + (RoundLogic.LEAST[kind] + randf_range(0.6, 1.6) if RoundLogic.LEAST.has(kind) else randf_range(6.0, 10.0) / skill)
			act.call("job", _station)
		elif _goal == "bell":
			act.call("bell", 0)
			_drop()
		else:
			_drop()
		return
	_walk(dt, at, v)

func _next_job(at: Vector2, v: Dictionary) -> void:
	var open: Array = v.jobs.filter(func(j: Dictionary) -> bool: return not j.done)
	if open.is_empty():
		return
	var s: int = open.pick_random().s
	if randf() < 0.6:               # mostly the closest one
		for j: Dictionary in open:
			if (Harbor.STATIONS[j.s][2] as Vector2).distance_to(at) < (Harbor.STATIONS[s][2] as Vector2).distance_to(at):
				s = j.s
	_want("job", Harbor.STATIONS[s][2], s)

## Crew: scarves, alarms and people who look very strange come before the jobs.
func _watch(dt: float, at: Vector2, v: Dictionary, clouds: Dictionary) -> bool:
	for c: int in clouds:
		var far: float = (clouds[c] as Vector2).distance_to(at)
		if far < 2.8 and Harbor.clear(at, clouds[c]):
			act.call("find", 0)
			return true
		if far < 14.0 and _goal != "look":
			_busy = -1
			_want("look", clouds[c])
	if _goal == "look":
		return false
	if v.bell and _goal != "bell" and _doubt.keys().any(func(n: int) -> bool: return _doubt[n] >= SURE and not v.known.has(n)):
		_busy = -1
		_want("bell", Harbor.BELL)
	if _goal == "repair" and not v.engine_off and _station == 12:
		_busy = -1
		_drop()
	if v.engine_off and not _goal in ["repair", "bell"]:
		var far := at.distance_to(Harbor.STATIONS[12][2])
		if randf() < dt * (0.5 if far < 30.0 else 0.1):
			_busy = -1
			_want("repair", Harbor.STATIONS[12][2], 12)
	return false

## The Impostor. Returns true when there is nothing more to do now.
func _hunt(dt: float, t: float, at: Vector2, v: Dictionary, spots: Dictionary) -> bool:
	if t >= v.break_at and not v.engine_off and v.bridge < 0 and randf() < dt * 0.045:
		var what: int = [4, 4, 5, randi_range(0, 3)].pick_random()
		act.call("break", what)
	if _report and randf() < dt * 0.8:       # "look what I found"
		_report = false
		act.call("find", 0)
		return true
	if t < v.catch_at or t < _calm:
		if _goal == "hunt":
			_drop()
		return false
	var target := 0
	var far := 17.0
	for n: int in spots:
		if spots[n].ghost or v.mates.has(n):
			continue
		var d: float = (spots[n].pos as Vector2).distance_to(at)
		if d < far and _alone_with(at, n, spots, v):
			far = d
			target = n
	if target == 0:
		if _goal == "hunt":
			_drop()
			_calm = t + randf_range(1.0, 5.0)
		return false
	if far < 1.9 and Harbor.clear(at, spots[target].pos):
		act.call("catch", target)
		_busy = -1
		_calm = t + randf_range(8.0, 16.0)
		_report = randf() < 0.12
		if v.face and randf() < 0.35:
			act.call("face", target)
		var away: Array = range(12).filter(func(s: int) -> bool: return (Harbor.STATIONS[s][2] as Vector2).distance_to(at) > 25.0)
		if not _report:
			_want("away", Harbor.STATIONS[away.pick_random()][2])
		return false
	if _goal != "hunt" and randf() > dt * 0.6:      # it does not jump on everybody at once
		return false
	_busy = -1
	_goal = "hunt"
	_station = -1
	if _to == Vector2.INF or _to.distance_to(spots[target].pos) > 0.5:
		_go(spots[target].pos)
	return false

# ---------------------------------------------------------------- walking

func _walk(dt: float, at: Vector2, v: Dictionary) -> void:
	if not v.alive:
		way = (_to - at).normalized()
		return
	if _path.is_empty() or v.bridge != _bridge:
		_bridge = v.bridge
		if not _find_way(at, v):
			return
	if _via != Vector2.INF and at.distance_to(_via) < 1.0:
		_via = Vector2.INF
		_path = PackedVector2Array()
		act.call("ride", 0)
		return
	while _path.size() > 1 and at.distance_to(_path[0]) < 0.5:
		_path.remove_at(0)
	way = _path[0] - at
	if way.length() > 0.05:
		way = way.normalized() * minf(1.0, at.distance_to(_path[0]) * 4.0)
	_stuck = _stuck + dt if at.distance_to(_was) < 0.02 else 0.0
	_was = at
	if _stuck > 1.5:
		_stuck = 0.0
		_path = PackedVector2Array()
		way = Vector2.from_angle(randf() * TAU)

static func _long(from: Vector2, p: PackedVector2Array) -> float:
	var sum := 0.0
	for q in p:
		sum += from.distance_to(q)
		from = q
	return sum

## Over the bridges, or with the cable car or the wind lift when that is quicker.
func _find_way(at: Vector2, v: Dictionary) -> bool:
	_via = Vector2.INF
	_path = Paths.find(at, _to, v.bridge)
	var best := _long(at, _path) if not _path.is_empty() else INF
	if best > 45.0 and _goal != "hunt":
		for r: Array in Harbor.RIDES:
			for i in 2:
				var a: Vector2 = r[1 + i]
				var b: Vector2 = r[2 - i]
				if at.distance_to(a) + b.distance_to(_to) + float(r[3]) * walk > best:
					continue
				var there := Paths.find(at, a, v.bridge)
				var on := Paths.find(b, _to, v.bridge)
				if there.is_empty() or on.is_empty():
					continue
				var all := _long(at, there) + _long(b, on) + float(r[3]) * walk
				if all < best:
					best = all
					_path = there
					_via = a
	if not _path.is_empty():
		return true
	if v.bridge >= 0 and v.role == "crew" and _goal != "repair":      # closed in: open the bridge
		for i in 2:
			var s := Harbor.FIRST_LEVER + 2 * int(v.bridge) + i
			if not Paths.find(at, Harbor.STATIONS[s][2], v.bridge).is_empty():
				_want("repair", Harbor.STATIONS[s][2], s)
				return false
	_drop()
	return false

# ---------------------------------------------------------------- the meeting

func _living(v: Dictionary) -> Array:
	return _doubt.keys().filter(func(n: int) -> bool: return not v.known.has(n))

func _strangest(v: Dictionary) -> int:
	var best := 0
	for n: int in _living(v):
		if best == 0 or _doubt[n] > _doubt[best]:
			best = n
	return best

func _plan_talk(t: float, v: Dictionary) -> void:
	_plan = []
	if not v.alive:
		return
	var m: Dictionary = v.meeting
	var at := t + randf_range(2.0, 12.0)
	var bad: bool = v.role == "impostor"
	if m.found and not bad:         # who was close to that place just now?
		for n: int in _last:
			if n != m.by and not v.known.has(n) and _last[n][1] == m.place and t - float(_last[n][0]) < 14.0 and randf() < sharp:
				_add(n, 0.45)
				_plan.append([at + 1.5, 1, n])
				break
	if m.by == me and m.found and not bad:
		for n: int in _with:
			if _with[n] > 25.0 and not v.known.has(n) and float(_doubt.get(n, 0.0)) < 0.3:
				_add(n, -0.4)
	var says := Harbor.ISLANDS.keys().find(_place)
	if bad and randf() < 0.4:       # a lie; somebody may have seen it
		says = randi() % 5
	_plan.append([at, 6 + says if says >= 0 else 11, 0])
	var s := _strangest(v)
	if not bad and s and _doubt[s] > VOTE:
		_plan.append([at + randf_range(1.0, 4.0), 2, s])
	else:
		for n: int in _with:
			if _with[n] > 30.0 and not v.known.has(n) and randf() < 0.5:
				_plan.append([at + randf_range(2.0, 7.0), 0, n])
				break
	if bad and randf() < 0.3:
		var others: Array = _last.keys().filter(func(n: int) -> bool: return not v.known.has(n) and not v.mates.has(n) and n != me)
		if not others.is_empty():
			_plan.append([at + randf_range(3.0, 10.0), [1, 2, 4].pick_random(), others.pick_random()])

func _meeting(t: float, v: Dictionary) -> void:
	var talk: Array = v.meeting.talk
	if talk != _talk:
		for i in _talk.size() + 1:  # the list is short: old sentences fall out at the beginning
			var rest := _talk.slice(i)
			if talk.slice(0, rest.size()) == rest:
				for l: Array in talk.slice(rest.size()):
					_hear(t, l, v)
				break
		_talk = talk.duplicate(true)
	if not v.alive:
		return
	for p: Array in _plan:
		if t >= p[0]:
			_plan.erase(p)
			if p[1] >= RoundLogic.ABOUT or not v.known.has(p[2]):
				act.call("say", int(p[1]) * 10 + int(p[2]))
			break
	if v.phase == "vote" and t >= _vote_at:
		_vote_at = INF
		act.call("vote", _choose(v))

func _hear(t: float, l: Array, v: Dictionary) -> void:
	var who: int = l[0]
	var about: int = l[2]
	if who == me:
		return
	var trust := clampf(0.9 - float(_doubt.get(who, 0.0)), 0.0, 1.0)
	match int(l[1]):
		0, 3, 5:                    # somebody stands up for a player
			if about != me:
				_add(about, -0.15 * trust)
		1:
			if about == me and v.alive:
				_plan.append([t + randf_range(1.5, 4.0), 11, 0])
			elif v.meeting.found:
				_add(about, 0.2 * trust)
		2:
			_named[about] = int(_named.get(about, 0)) + 1
			if about == me:
				_add(who, 0.25)
				if v.alive:
					_plan.append([t + randf_range(1.0, 3.0), 15, 0])
			elif float(_with.get(about, 0.0)) > 30.0:
				_add(who, 0.15)     # but that one was with me
			else:
				_add(about, 0.4 * trust)
		4:
			if about == me and v.alive:
				var i := Harbor.ISLANDS.keys().find(_place)
				_plan.append([t + randf_range(1.0, 3.5), 6 + i if i >= 0 else 11, 0])
		6, 7, 8, 9, 10:             # was that true?
			var said: String = Harbor.ISLANDS.keys()[int(l[1]) - 6]
			if _last.has(who) and _last[who][1] != "" and _last[who][1] != said and float(v.meeting.began) - float(_last[who][0]) < 7.0:
				_add(who, 0.9 * sharp)
				if v.alive and v.role == "crew" and _doubt[who] > VOTE:
					_plan.append([t + randf_range(1.5, 4.0), 2, who])

func _choose(v: Dictionary) -> int:
	if v.role == "impostor":        # with the others, against somebody who is not one of us
		var best := 0
		for n: int in _named:
			if n != me and not v.known.has(n) and not v.mates.has(n) and (best == 0 or _named[n] > _named[best]):
				best = n
		return best if randf() < 0.75 else 0
	var s := _strangest(v)
	return s if s and _doubt[s] > VOTE else 0
