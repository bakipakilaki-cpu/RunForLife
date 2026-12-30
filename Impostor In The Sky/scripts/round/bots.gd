class_name Bots
extends RefCounted
## All computer players of one round. It runs next to RoundLogic on the host's computer, but every robot gets only its
## own seen() and view(), the same as a real player would, and asks for everything with act() and move().

const THINK := 0.1
const NAMES := ["Bolt", "Cog", "Rivet", "Gizmo", "Piston", "Sprocket", "Tinker", "Gasket"]

var team := {}                      # number -> Robot
var refused := 0                    # steps the round did not accept (tests)
var _next := {}

func add(g: RoundLogic, n: int) -> void:
	var r := Robot.new()
	r.me = n
	r.walk = g.speed
	r.act = func(what: String, arg: int) -> void: g.act(n, what, arg)
	team[n] = r
	_next[n] = randf() * THINK

func tick(g: RoundLogic, dt: float) -> void:
	for n: int in team.keys():
		if not g.people.has(n) or g.phase == "over":
			continue
		var p: Dictionary = g.people[n]
		var r: Robot = team[n]
		_next[n] -= dt
		if _next[n] <= 0.0:
			_next[n] = maxf(0.0, _next[n] + THINK)
			var got := RoundLogic.read(g.seen(n))
			r.think(maxf(THINK, dt), g.t, p.pos, g.view(n), got.spots, got.clouds)
		if g.phase != "play" or not p.ride.is_empty():
			continue
		var step := r.way * g.speed * dt * (1.0 if p.alive else RoundLogic.GHOST_SPEED)
		var to: Vector2 = Harbor.step(p.pos, step, g.bridge) if p.alive else p.pos + step
		if not g.move(n, to, atan2(step.x, step.y) if step.length() > 0.001 else p.yaw, step.length() > 0.01, g.t):
			refused += 1
