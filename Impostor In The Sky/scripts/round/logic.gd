class_name RoundLogic
extends RefCounted
## One whole round. It runs only on the host's computer and it decides everything: a player only asks (act, move).
## seen(n) and view(n) give what player n may know, and nothing more: no list of roles ever leaves this file before
## the round is over. It needs no window and no network, so a test can play a hundred rounds in a few seconds.

const START := 500.0                # metres above the storm
const GOAL := 1000.0
const SINK := 0.7                   # metres in a second, the town is always a little too heavy
const SINK_ENGINE := 4.0            # more, while an engine is stopped
const TIRED := 600.0                # after so many seconds the engines get weaker and weaker: every round ends
const WORK := 260.0                 # metres all first job lists together are worth

const REACH := 2.6                  # to use something
const CATCH_REACH := 2.2
const FIND_REACH := 3.2
const SIGHT := 30.0
const SIGHT_STORM := 7.0
const SIGHT_STORM_IMPOSTOR := 14.0
const EYES := 6.0                   # so close a player sees the Impostor's eyes in the storm
const REVEAL_TIME := 5.0
const RESULT_TIME := 7.0
const FAIR := {4: 2.12, 5: 0.95, 6: 0.47, 7: 1.16, 8: 0.72}      # players -> times the chosen wait between catches
const BREAK_WAIT := 30.0            # between two sabotages
const BRIDGE_TIME := 30.0
const STORM_TIME := 20.0
const FACE_TIME := 20.0
const GHOST_SPEED := 1.4
const WORLD := 75.0                 # ghosts may fly over the storm, but not away
const LEAST := {"engine": 4.5, "bridge": 2.5}      # seconds nobody can be faster than
const LEAST_JOB := 4.0
const BREAK_ENGINE := 4             # 0 to 3 close a bridge
const BREAK_STORM := 5

const PHRASES := ["I was with %s.", "I saw %s there.", "I think it is %s.", "I trust %s.", "Where were you, %s?", "%s did a job. I saw it.",
	"I was at the Town Square.", "I was at the Lighthouse.", "I was at the Engine House.", "I was at the Market.", "I was at the Workshop.",
	"I was doing a job.", "I do not know.", "Let's skip the vote.", "Yes.", "No."]
const ABOUT := 6                    # the first six phrases need a player

var t := 0.0
var phase := "reveal"               # reveal, play, talk, vote, result, over
var phase_end := REVEAL_TIME
var height := START
var lift := 0.0                     # metres for one job
var played := 0.0                   # seconds without meetings
var people := {}                    # number -> Dictionary, see begin()
var clouds := {}                    # caught player -> place
var crates: Array = []
var engine_off := false
var bridge := -1
var bridge_end := 0.0
var storm_end := 0.0
var break_at := 0.0
var bell_at := 0.0
var known: Array = []               # who everybody knows is out
var meeting := {}
var votes := {}
var over := {}
var places := {}                    # number -> new place; the host sends these and clears them
var speed := 5.2
var rules := {}
var wait := 45.0                    # seconds between two catches in this round

## wish: practice only, {number: "crew" or "impostor"}
func begin(numbers: Array, settings: Dictionary, walk: float, wish := {}) -> void:
	rules = settings
	speed = walk
	crates = Harbor.CRATES.duplicate()
	var order := numbers.duplicate()
	order.shuffle()
	for n: int in wish:             # the first ones become Impostors
		order.erase(n)
		order.insert(0 if wish[n] == "impostor" else order.size(), n)
	var bad: int = 1 if numbers.size() < 7 else int(rules.impostors)
	lift = WORK / (float(rules.jobs) * maxi(1, numbers.size() - bad))
	# With few players two catches can end the round, with many it takes four or more. So the wait depends on the group,
	# measured with hundreds of rounds of computer players (scripts/test/rounds.gd), so that both sides win about half.
	wait = float(rules.catch) * float(FAIR.get(numbers.size(), 1.0))
	break_at = REVEAL_TIME + 15.0
	bell_at = REVEAL_TIME + 15.0
	for i in order.size():
		var n: int = order[i]
		people[n] = {
			"role": "impostor" if i < bad else "crew", "alive": true, "out": "", "pos": Vector2.ZERO, "yaw": 0.0, "moving": false,
			"jobs": [], "done": 0, "doing": -1, "doing_at": 0.0, "catch_at": REVEAL_TIME + wait,
			"bell": true, "wind": true, "face": true, "face_of": 0, "face_end": 0.0, "ride": [], "said_at": 0.0, "budget": 1.0, "budget_at": 0.0,
		}
		_new_jobs(people[n])
	_gather()

func _new_jobs(p: Dictionary) -> void:
	var kinds := Harbor.JOBS.duplicate()
	kinds.shuffle()
	p.jobs = []
	for i in int(rules.jobs):
		var where := []
		for s in Harbor.STATIONS.size():
			if Harbor.STATIONS[s][0] == kinds[i]:
				where.append(s)
		p.jobs.append({"s": where.pick_random(), "done": false})

func _gather() -> void:
	var all := people.keys()
	for i in all.size():
		var a := TAU * i / all.size()
		_place(all[i], Vector2(cos(a), sin(a)) * 4.0)

func _place(n: int, at: Vector2) -> void:
	people[n].pos = at
	people[n].moving = false
	people[n].ride = []
	places[n] = at

func alive(role := "") -> Array:
	return people.keys().filter(func(n: int) -> bool: return people[n].alive and (role == "" or people[n].role == role))

func storm() -> bool:
	return phase == "play" and t < storm_end

# ---------------------------------------------------------------- time

func tick(dt: float) -> void:
	t += dt
	match phase:
		"reveal":
			if t >= phase_end:
				phase = "play"
		"play":
			_play(dt)
		"talk":
			if t >= phase_end:
				phase = "vote"
				phase_end = t + float(rules.vote)
		"vote":
			if t >= phase_end or votes.size() >= alive().size():
				_count()
		"result":
			if t >= phase_end:
				_after_meeting()

func _play(dt: float) -> void:
	played += dt
	var down := SINK + maxf(0.0, played - TIRED) * 0.01
	if engine_off:
		down += SINK_ENGINE
	height = clampf(height - down * dt, 0.0, GOAL)
	if bridge >= 0 and t >= bridge_end:
		bridge = -1
	for n: int in people:
		var p: Dictionary = people[n]
		if p.face_of != 0 and t >= p.face_end:
			p.face_of = 0
		if not p.ride.is_empty():
			var k := clampf((t - float(p.ride[2])) / (float(p.ride[3]) - float(p.ride[2])), 0.0, 1.0)
			p.pos = (p.ride[0] as Vector2).lerp(p.ride[1], k)
			if k >= 1.0:
				_place(n, p.ride[1])
	_check()

func _check(left := false) -> void:
	if phase == "over":
		return
	var bad := alive("impostor").size()
	var good := alive("crew").size()
	if bad == 0:
		_finish("crew", "left" if left else "found")
	elif good == 0 or bad >= good:
		_finish("impostor", "few")
	elif height >= GOAL:
		_finish("crew", "height")
	elif height <= 0.0:
		_finish("impostor", "storm")

func _finish(winner: String, why: String) -> void:
	phase = "over"
	phase_end = t
	var roles := {}
	var done := {}
	for n: int in people:
		roles[n] = people[n].role
		done[n] = people[n].done
	over = {"winner": winner, "why": why, "roles": roles, "done": done, "seconds": int(t)}

## A player left the room. Whatever was going on goes on without them.
func leave(n: int) -> void:
	if not people.has(n):
		return
	people.erase(n)
	clouds.erase(n)
	votes.erase(n)
	for v: int in votes.keys():
		if votes[v] == n:
			votes.erase(v)          # may vote again
	known.erase(n)
	for p: Dictionary in people.values():
		if p.face_of == n:
			p.face_of = 0
	if people.is_empty() or phase == "over":
		return
	_check(true)

# ---------------------------------------------------------------- what a player asks for

## The host's judge of walking: nobody is faster than the rules, nobody stands in the sky.
func move(n: int, to: Vector2, yaw: float, moving: bool, at: float) -> bool:
	if not people.has(n) or not to.is_finite() or not is_finite(yaw):
		return true
	var p: Dictionary = people[n]
	if phase != "play" or not p.ride.is_empty():
		p.budget_at = at
		return true                 # nobody walks now; the old place stays
	var fast := speed if p.alive else speed * GHOST_SPEED
	p.budget = minf(fast * 0.8 + 0.5, float(p.budget) + fast * 1.15 * maxf(0.0, at - float(p.budget_at)))
	p.budget_at = at
	var far: float = to.distance_to(p.pos)
	var stands := Harbor.can_stand(to, bridge) if p.alive else (absf(to.x) < WORLD and absf(to.y) < WORLD)
	if far > p.budget or not (stands or far < 0.01):
		return false
	p.budget -= far
	p.pos = to
	p.yaw = wrapf(yaw, -PI, PI)
	p.moving = moving
	if p.doing >= 0 and to.distance_to(Harbor.STATIONS[p.doing][2]) > REACH:
		p.doing = -1
	return true

## Returns "" when it happened, or why not (a short word, never a secret).
func act(n: int, what: String, arg: int) -> String:
	if not people.has(n):
		return "no"
	var p: Dictionary = people[n]
	if what == "say":
		return _say(n, p, arg)
	if what == "vote":
		return _vote(n, p, arg)
	if phase != "play" or not p.ride.is_empty():
		return "now"
	match what:
		"job": return _job(p, arg)
		"job_done": return _job_done(p, arg)
		"job_stop":
			p.doing = -1
			return ""
		"wind": return _wind(p, arg)
	if not p.alive:
		return "ghost"
	match what:
		"catch": return _catch(p, arg)
		"find": return _find(n, p)
		"bell": return _bell(n, p)
		"ride": return _ride(p)
		"break": return _break(p, arg)
		"face": return _face(p, arg)
	return "no"

func _near(p: Dictionary, at: Vector2, reach: float) -> bool:
	return (p.pos as Vector2).distance_to(at) <= reach

func _job(p: Dictionary, s: int) -> String:
	if s < 0 or s >= Harbor.STATIONS.size() or not _near(p, Harbor.STATIONS[s][2], REACH):
		return "far"
	if not _wanted(p, s):
		return "no"
	p.doing = s
	p.doing_at = t
	return ""

## Is there something for this player to do here?
func _wanted(p: Dictionary, s: int) -> bool:
	match Harbor.STATIONS[s][0]:
		"engine": return engine_off and p.alive
		"bridge": return bridge >= 0 and p.alive and (s - Harbor.FIRST_LEVER) / 2 == bridge
	return p.jobs.any(func(j: Dictionary) -> bool: return j.s == s and not j.done)

func _job_done(p: Dictionary, s: int) -> String:
	if s < 0 or p.doing != s:
		return "no"
	if not _near(p, Harbor.STATIONS[s][2], REACH):
		return "far"
	var kind: String = Harbor.STATIONS[s][0]
	if t - p.doing_at < float(LEAST.get(kind, LEAST_JOB)):
		return "fast"
	p.doing = -1
	if not _wanted(p, s):
		return ""                   # somebody else repaired it first
	if kind == "engine":
		engine_off = false
		return ""
	if kind == "bridge":
		bridge = -1
		return ""
	for j: Dictionary in p.jobs:
		if j.s == s and not j.done:
			j.done = true
			break
	if p.role == "crew":            # an Impostor only pretends: the town does not rise
		p.done += 1
		height = minf(GOAL, height + lift)
	if p.jobs.all(func(j: Dictionary) -> bool: return j.done):
		_new_jobs(p)
	_check()
	return ""

func _catch(p: Dictionary, target: int) -> String:
	if p.role != "impostor":
		return "no"
	if t < p.catch_at:
		return "wait"
	if not people.has(target):
		return "far"
	var q: Dictionary = people[target]
	if not q.alive or not q.ride.is_empty() or not _near(p, q.pos, CATCH_REACH) or not Harbor.clear(p.pos, q.pos):
		return "far"
	if q.role == "impostor":
		return "no"
	q.alive = false
	q.out = "caught"
	q.doing = -1
	clouds[target] = q.pos
	p.doing = -1
	for o: Dictionary in people.values():      # all Impostors wait: two of them are not twice as fast
		o.catch_at = maxf(o.catch_at, t + wait)
	_check()
	return ""

func _find(n: int, p: Dictionary) -> String:
	for v: int in clouds:
		if _near(p, clouds[v], FIND_REACH) and Harbor.clear(p.pos, clouds[v]):
			_meet(n, v, Harbor.island_at(clouds[v]))
			return ""
	return "far"

func _bell(n: int, p: Dictionary) -> String:
	if not _near(p, Harbor.BELL, FIND_REACH):
		return "far"
	if not p.bell:
		return "used"
	if t < bell_at:
		return "wait"
	p.bell = false
	_meet(n, 0, "Town Square")
	return ""

func _ride(p: Dictionary) -> String:
	for r: Array in Harbor.RIDES:
		for i in 2:
			if _near(p, r[1 + i], REACH):
				p.doing = -1
				p.moving = false
				p.ride = [p.pos, r[2 - i], t, t + float(r[3])]
				return ""
	return "far"

func _break(p: Dictionary, what: int) -> String:
	if p.role != "impostor" or what < 0 or what > BREAK_STORM or (what == BREAK_STORM and not rules.storms):
		return "no"
	if t < break_at or engine_off or bridge >= 0 or storm():
		return "wait"
	break_at = t + BREAK_WAIT
	if what == BREAK_ENGINE:
		engine_off = true
	elif what == BREAK_STORM:
		storm_end = t + STORM_TIME
	else:
		bridge = what
		bridge_end = t + BRIDGE_TIME
		var g := Harbor.gate(what)
		for n: int in people:       # nobody gets stuck in the gate
			var q: Dictionary = people[n]
			if q.alive and q.ride.is_empty() and g.has_point(q.pos):
				var c := g.get_center()
				var to: Vector2 = q.pos
				if Harbor.BRIDGES[what].size.x > Harbor.BRIDGES[what].size.y:
					to.x = c.x + (Harbor.GATE + 0.1) * (1.0 if to.x >= c.x else -1.0)
				else:
					to.y = c.y + (Harbor.GATE + 0.1) * (1.0 if to.y >= c.y else -1.0)
				_place(n, to)
	return ""

func _face(p: Dictionary, victim: int) -> String:
	if p.role != "impostor" or not people.has(victim) or people[victim].out != "caught":
		return "no"
	if not p.face:
		return "used"
	p.face = false
	p.face_of = victim
	p.face_end = t + FACE_TIME
	return ""

func _wind(p: Dictionary, c: int) -> String:
	if p.alive or c < 0 or c >= crates.size():
		return "no"
	if not p.wind:
		return "used"
	var way: Vector2 = crates[c] - p.pos
	if way.length() > 4.0:
		return "far"
	way = way.normalized() if way.length() > 0.1 else Vector2.RIGHT
	var to: Vector2 = crates[c]
	for i in 8:                     # it slides up to 4 metres, but never off the island
		to = Harbor.step(to, way * 0.5)
	if to.distance_to(crates[c]) < 0.5:
		return "far"
	p.wind = false
	crates[c] = to
	return ""

# ---------------------------------------------------------------- the meeting

func _meet(by: int, found: int, place: String) -> void:
	phase = "talk"
	phase_end = t + float(rules.meet)
	for v: int in people:
		if not people[v].alive and not known.has(v):
			known.append(v)         # now everybody sees who is missing
	clouds.clear()
	votes.clear()
	storm_end = 0.0
	bridge = -1
	meeting = {"by": by, "found": found, "place": place, "began": t, "talk": [], "ghosts": [], "result": {}}
	for p: Dictionary in people.values():
		p.doing = -1
		p.face_of = 0
	_gather()

func _say(n: int, p: Dictionary, arg: int) -> String:
	if phase != "talk" and phase != "vote":
		return "now"
	var phrase := arg / 10
	var about := arg % 10
	if arg < 0 or phrase >= PHRASES.size() or (phrase < ABOUT) != people.has(about):
		return "no"
	if t < p.said_at:
		return "wait"
	p.said_at = t + 0.8
	var list: Array = meeting.talk if p.alive else meeting.ghosts
	list.append([n, phrase, about])
	if list.size() > 12:
		list.pop_front()
	return ""

func _vote(n: int, p: Dictionary, target: int) -> String:
	if phase != "vote":
		return "now"
	if not p.alive:
		return "ghost"
	if votes.has(n):
		return "used"
	if target != 0 and not (people.has(target) and people[target].alive):
		return "no"
	votes[n] = target
	return ""

func _count() -> void:
	var count := {}
	for v: int in votes.values():
		count[v] = int(count.get(v, 0)) + 1
	var most := 0
	var out := 0
	var tie := false
	for v: int in count:
		if count[v] > most:
			most = count[v]
			out = v
			tie = false
		elif count[v] == most:
			tie = true
	if tie:
		out = 0
	meeting.result = {"count": count, "out": out, "tie": tie, "was": people[out].role if out else ""}
	if out:
		people[out].alive = false
		people[out].out = "voted"
		known.append(out)
	phase = "result"
	phase_end = t + RESULT_TIME

func _after_meeting() -> void:
	phase = "play"
	meeting = {}
	votes.clear()
	bell_at = t + 20.0
	break_at = maxf(break_at, t + 15.0)
	for p: Dictionary in people.values():
		p.catch_at = maxf(p.catch_at, t + wait)
	_check()

# ---------------------------------------------------------------- what player n may know

## The figures player n can see now, as a small packet: time, height, then number, x, y, yaw, flags for each.
## Flags: 1 walking, 2 ghost, 4 glowing eyes, 8 working, 16 a cloud (a caught player's scarf).
func seen(n: int) -> PackedFloat32Array:
	var a := PackedFloat32Array([t, height])
	if not people.has(n):
		return a
	var me: Dictionary = people[n]
	var together := phase != "play"
	var sight := SIGHT
	if storm():
		sight = SIGHT_STORM_IMPOSTOR if me.role == "impostor" else SIGHT_STORM
	for o: int in people:
		var p: Dictionary = people[o]
		if o == n or (me.alive and not p.alive):
			continue
		var far: float = (p.pos as Vector2).distance_to(me.pos)
		if me.alive and not together and far > sight:
			continue
		var flags := (1 if p.moving else 0) + (0 if p.alive else 2) + (8 if p.doing >= 0 else 0)
		if storm() and p.alive and p.role == "impostor" and far < EYES:
			flags += 4
		var shown: int = p.face_of if p.face_of != 0 and me.alive else o
		if shown == n:
			shown = o
		a.append_array([shown, p.pos.x, p.pos.y, p.yaw, flags])
	for v: int in clouds:
		if not me.alive or (clouds[v] as Vector2).distance_to(me.pos) <= sight:
			a.append_array([v, clouds[v].x, clouds[v].y, 0.0, 16])
	return a

static func read(a: PackedFloat32Array) -> Dictionary:
	var spots := {}
	var found := {}
	for i in range(2, a.size() - 4, 5):
		var at := Vector2(a[i + 1], a[i + 2])
		var f := int(a[i + 4])
		if f & 16:
			found[int(a[i])] = at
		else:
			spots[int(a[i])] = {"pos": at, "yaw": a[i + 3], "moving": f & 1 != 0, "ghost": f & 2 != 0, "eyes": f & 4 != 0, "busy": f & 8 != 0}
	return {"t": a[0], "height": a[1], "spots": spots, "clouds": found}

## Everything else player n may know. Sent only when it changes.
func view(n: int) -> Dictionary:
	if not people.has(n):
		return {}
	var p: Dictionary = people[n]
	var v := {
		"phase": phase, "phase_end": phase_end, "engine_off": engine_off, "bridge": bridge, "bridge_end": bridge_end, "storm_end": storm_end,
		"crates": crates.duplicate(), "known": known.duplicate(), "bell_at": bell_at, "speed": speed,
		"role": p.role, "alive": p.alive, "out": p.out, "jobs": p.jobs.duplicate(true), "done": p.done, "doing": p.doing, "ride": p.ride.duplicate(), "bell": p.bell,
	}
	if not p.alive:
		v.wind = p.wind
	if p.role == "impostor":
		v.mates = people.keys().filter(func(o: int) -> bool: return o != n and people[o].role == "impostor")
		v.catch_at = p.catch_at
		v.break_at = break_at
		v.face = p.face
		v.face_end = p.face_end
		v.face_of = p.face_of
		v.caught = people.keys().filter(func(o: int) -> bool: return people[o].out == "caught")
	if not meeting.is_empty():
		v.meeting = {"by": meeting.by, "found": meeting.found, "place": meeting.place, "began": meeting.began, "talk": meeting.talk.duplicate(true), "voted": votes.keys(), "result": meeting.result.duplicate(true)}
		if not p.alive:
			v.meeting.ghosts = meeting.ghosts.duplicate(true)
	if phase == "over":
		v.over = over
	return v
