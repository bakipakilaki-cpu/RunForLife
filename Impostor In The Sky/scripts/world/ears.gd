class_name Ears
extends Node3D
## What this player hears during a round. It only knows what the player may know anyway: nobody can hear a secret role.

const BEAT := 1.75                  # metres for one step

var _round: Round
var _was := {}
var _walked := {}                   # number -> [place, metres since the last step]
var _near := {}                     # number -> when I last saw this player
var _clouds := {}
var _me := AudioListener3D.new()    # I hear with the ears of my figure, not where the camera is
var _engine := AudioStreamPlayer3D.new()
var _bird := 4.0
var _thunder := 2.0
var _groan := 6.0
var _tick := 0

func _init(r: Round) -> void:
	_round = r

func _ready() -> void:
	add_child(_me)
	_me.make_current()
	var s := load(Sound.DIR + "engine.ogg") as AudioStreamOggVorbis
	s.loop = true
	_engine.stream = s
	_engine.bus = "Effects"
	_engine.volume_db = Sound.LOUD.engine
	_engine.unit_size = 5.0
	_engine.max_distance = 45.0
	_engine.position = Vector3(48, 1.5, -3)
	add_child(_engine)
	Net.view_changed.connect(_look)
	Net.refused.connect(_no)
	_look()

func _exit_tree() -> void:
	for n: String in ["wind", "storm", "ride"]:
		Sound.loop(n, 0.0, 1.0)

func _no(_why: String) -> void:
	Sound.play("no")

func _look() -> void:
	var v: Dictionary = Net.view
	var was := _was
	_was = v
	if v.is_empty():
		return
	if was.is_empty():
		if v.phase == "reveal":
			Sound.play("reveal")        # the same for the Crew and for the Impostor
		return
	if v.engine_off != was.engine_off:
		Sound.play("engine_stop" if v.engine_off else "engine_start")
	if v.bridge != was.bridge:
		Sound.play("gate_open" if v.bridge < 0 else "gate_close")
	if v.storm_end > was.storm_end:
		Sound.play("storm_comes")
		_thunder = 6.0
	if was.alive and not v.alive and v.out == "caught":
		Sound.play("caught")
	for i in v.crates.size():
		if v.crates[i] != was.crates[i]:
			Sound.at("slide", Vector3(v.crates[i].x, 0.4, v.crates[i].y))
	if v.has("meeting"):
		var m: Dictionary = v.meeting
		if v.phase == "talk" and was.phase == "play":
			Sound.play("alarm" if m.found else "bell")
		elif was.has("meeting"):
			if m.talk.size() > was.meeting.talk.size():
				Sound.play("say", 0.0, 0.12)
			if m.voted.size() > was.meeting.voted.size() and v.phase == "vote":
				Sound.play("stamp", 0.0, 0.06)
		if v.phase == "result" and was.phase != "result":
			Sound.play("balloon" if m.result.out else "no")
	if v.phase == "over" and was.phase != "over":
		Sound.play("win" if v.over.winner == v.role else "lose")

func _process(dt: float) -> void:
	var v: Dictionary = Net.view
	if v.is_empty():
		return
	var t := Net.clock()
	var here := Vector3(Net.my_pos.x, 1.6, Net.my_pos.y)
	_me.global_transform = Transform3D(Basis(Vector3.UP, _round.look_way()), here)
	var play: bool = v.phase == "play"
	var storm: bool = play and t < v.storm_end
	Sound.loop("storm", 1.0 if storm else 0.0, 2.0)
	Sound.loop("wind", (0.35 if storm else 1.0) if v.phase in ["play", "reveal"] else 0.3, 2.0)
	Sound.loop("ride", 1.0 if play and not v.ride.is_empty() else 0.0, 0.5)
	var runs: bool = play and not v.engine_off
	if runs != _engine.playing:
		_engine.playing = runs
	if v.phase in ["talk", "vote"]:     # the last seconds
		var left := ceili(float(v.phase_end) - t)
		if left != _tick and left in range(1, 6):
			Sound.play("tick")
		_tick = left
	_steps(play)
	_puffs()
	if not play:
		return
	_bird -= dt
	if _bird < 0.0:
		_bird = randf_range(5.0, 14.0)
		if not storm:
			Sound.at("bird", here + Vector3(randf_range(-16, 16), 7, randf_range(-16, 16)), 0.0, 0.15)
	_thunder -= dt
	if _thunder < 0.0:                  # loud when the storm is here, else far below
		_thunder = randf_range(4.0, 8.0) if storm else randf_range(18.0, 40.0)
		Sound.play("thunder", 0.0 if storm else -15.0, 0.15)
	_groan -= dt
	if _groan < 0.0:                    # the town is low and one can hear it
		_groan = randf_range(8.0, 15.0)
		if Net.height < 250.0:
			Sound.play("groan", clampf((250.0 - Net.height) / 30.0, 0.0, 6.0), 0.12)

func _steps(play: bool) -> void:
	for n: int in _round.figures:
		var f: Figure = _round.figures[n]
		var at := Vector2(f.position.x, f.position.z)
		var w: Array = _walked.get(n, [at, 0.0])
		var d := at.distance_to(w[0])
		w[0] = at
		_walked[n] = w
		var ghost: bool = not Net.view.alive if n == Net.me else Net.spots.get(n, {}).get("ghost", true)
		if not play or ghost or d > 2.0 or not Harbor.can_stand(at):      # ghosts and riders make no steps
			w[1] = 0.0
			continue
		w[1] += d
		if w[1] > BEAT:
			w[1] = 0.0
			var on := "stone" if Harbor.island_at(at) != "" else "wood"
			if n == Net.me:
				Sound.play(on, -10.0, 0.07)
			else:
				Sound.at(on, f.position, 0.0, 0.07, 22.0)
	for n: int in _walked.keys():
		if not _round.figures.has(n):
			_walked.erase(n)

## A player I saw a moment ago is a cloud now. An old cloud that I walk up to makes no sound.
func _puffs() -> void:
	var now := Net.now()
	for n: int in Net.clouds:
		if not _clouds.has(n):
			_clouds[n] = true
			if n != Net.me and now - _near.get(n, -9.0) < 1.0:
				Sound.at("puff", Vector3(Net.clouds[n].x, 0.6, Net.clouds[n].y))
	for n: int in Net.spots:
		if not Net.spots[n].ghost and not Net.clouds.has(n):
			_near[n] = now
