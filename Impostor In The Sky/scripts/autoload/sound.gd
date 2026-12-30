extends Node
## Everything one can hear. The sounds are made by tools/make_sounds.py.

const DIR := "res://assets/sound/"
## How loud each sound is, in decibels; what is not here is played as it is.
const LOUD := {"click": -17.0, "move": -25.0, "no": -14.0, "say": -14.0, "stamp": -9.0, "tick": -16.0, "good": -16.0, "bad": -12.0, "job_done": -10.0,
	"stone": -7.0, "wood": -7.0, "bird": -20.0, "bell": -6.0, "alarm": -6.0, "thunder": -7.0, "storm_comes": -4.0, "puff": -4.0, "caught": -3.0, "engine_stop": -6.0, "engine_start": -8.0,
	"gate_close": -7.0, "gate_open": -9.0, "groan": -13.0, "slide": -6.0, "balloon": -8.0, "valve": -10.0, "flap": -8.0, "spark": -7.0, "shovel": -9.0, "wipe": -12.0, "rope": -10.0,
	"reveal": -6.0, "win": -5.0, "lose": -5.0, "wind": -14.0, "storm": -7.0, "menu": -4.0, "ride": -12.0, "static": -16.0, "tune": -17.0, "engine": -4.0}
const MANY := {"stone": 4, "wood": 4, "bird": 3, "thunder": 2}      # several kinds, so it never sounds like a machine
const MOST := 40                    # so many at the same time

var heard: Array[String] = []       # the last sounds, for tests

var _loops := {}                    # name -> [player, wanted 0 to 1, now 0 to 1, how fast]
var _last := {}
var _busy := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b: String in ["Effects", "Music"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())      # many sounds at once never crackle
	for w: String in ["effects", "music"]:
		_loud(w)

## 0 to 10, "effects" or "music"
func volume(what: String) -> int:
	return clampi(Prefs.read("sound", what, 8 if what == "effects" else 6), 0, 10)

func set_volume(what: String, v: int) -> void:
	Prefs.write("sound", what, clampi(v, 0, 10))
	_loud(what)

func _loud(what: String) -> void:
	var b := AudioServer.get_bus_index(what.capitalize())
	AudioServer.set_bus_mute(b, volume(what) == 0)
	AudioServer.set_bus_volume_db(b, linear_to_db(pow(maxi(1, volume(what)) / 10.0, 1.7)) + 3.0)

func _stream(n: String) -> AudioStream:
	if MANY.has(n):                 # never the same one twice
		var i := randi_range(1, MANY[n])
		if i == _last.get(n):
			i = i % int(MANY[n]) + 1
		_last[n] = i
		return load(DIR + n + str(i) + ".wav")
	return load(DIR + n + ".wav")

func _note(n: String) -> bool:
	heard.append(n)
	if heard.size() > 400:
		heard = heard.slice(200)
	if _busy >= MOST:
		return false
	_busy += 1
	return true

## Heard everywhere, for example a button.
func play(n: String, louder := 0.0, change := 0.0) -> void:
	if not _note(n):
		return
	var p := AudioStreamPlayer.new()
	p.stream = _stream(n)
	p.bus = "Effects"
	p.volume_db = LOUD.get(n, 0.0) + louder
	p.pitch_scale = 1.0 + randf_range(-change, change)
	_run(p, self)

## Heard from one place in the town.
func at(n: String, where: Vector3, louder := 0.0, change := 0.0, far := 40.0) -> void:
	if not _note(n):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _stream(n)
	p.bus = "Effects"
	p.volume_db = LOUD.get(n, 0.0) + louder
	p.max_db = 6.0
	p.unit_size = 5.0
	p.max_distance = far
	p.pitch_scale = 1.0 + randf_range(-change, change)
	p.position = where
	_run(p, self)

func _run(p: Node, to: Node) -> void:
	to.add_child(p)
	p.connect("finished", p.queue_free)
	p.tree_exited.connect(func() -> void: _busy -= 1)
	p.call("play")

## Something that goes on: 0 is quiet, 1 is loud. It changes slowly, in about so many seconds.
func loop(n: String, wanted: float, seconds := 1.5) -> void:
	if not _loops.has(n):
		if wanted <= 0.0:
			return
		var p := AudioStreamPlayer.new()
		var s := load(DIR + n + ".ogg") as AudioStreamOggVorbis
		s.loop = true
		p.stream = s
		p.bus = "Music" if n == "menu" else "Effects"
		p.volume_db = -80.0
		add_child(p)
		_loops[n] = [p, 0.0, 0.0, 1.0]
	_loops[n][1] = clampf(wanted, 0.0, 1.0)
	_loops[n][3] = 1.0 / maxf(0.05, seconds)

## Before the game closes: everything stops, and the sound card gets a moment to let go.
func hush() -> void:
	_loops.clear()
	for p in get_tree().root.find_children("*", "AudioStreamPlayer", true, false) + get_tree().root.find_children("*", "AudioStreamPlayer3D", true, false):
		p.call("stop")
	set_process(false)
	_busy = MOST
	await get_tree().create_timer(0.12).timeout

func level(n: String) -> float:
	return _loops[n][1] if _loops.has(n) else 0.0

func _process(dt: float) -> void:
	for n: String in _loops:
		var l: Array = _loops[n]
		l[2] = move_toward(l[2], l[1], dt * l[3])
		var p: AudioStreamPlayer = l[0]
		if l[2] <= 0.0 and p.playing:
			p.stop()
		elif l[2] > 0.0 and not p.playing:
			p.play()
		p.volume_db = LOUD.get(n, 0.0) + linear_to_db(maxf(0.0001, l[2]))
