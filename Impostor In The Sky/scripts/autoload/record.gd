extends Node
## What this player has done in all rounds so far, kept in user://save_1.json on this computer.
## The PB Studios app reads that file and gives the trophies (the list is in the game's catalog entry).
## It only listens to what the host tells this player anyway, so it knows no secrets and sends nothing.

const EMPTY := {"rounds": 0, "wins_crew": 0, "wins_impostor": 0, "survived": 0, "full_rounds": 0, "jobs": 0, "job_kinds": {}, "ghost_jobs": 0,
	"engines": 0, "bridges": 0, "found": 0, "bells": 0, "right_votes": 0, "caught": 0, "faces": 0, "winds": 0, "rides": 0}

var path := "user://save_1.json"
var data := EMPTY.duplicate(true)

var _was := {}
var _asked := 0                     # the player I tried to catch
var _voted := 0
var _counted := false               # this round is in "rounds" already

func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--test=") and a != "--test=record":
			path = ""               # tests never touch the player's file
	read()
	Net.round_started.connect(_new_round)
	Net.view_changed.connect(_look)
	Net.asked.connect(_on_asked)

func read() -> void:
	data = EMPTY.duplicate(true)
	if path == "" or not FileAccess.file_exists(path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		for k: String in EMPTY:
			if typeof(EMPTY[k]) == TYPE_DICTIONARY:
				if d.get(k) is Dictionary:
					data[k] = d[k]
			elif d.get(k) is float:
				data[k] = maxi(0, int(d[k]))

func write() -> void:
	if path == "":
		return
	data.saved_at = Time.get_datetime_string_from_system(true)
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)      # first a new file: a power cut never leaves half of it
	if not f:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)

func _new_round() -> void:
	_was = {}
	_asked = 0
	_voted = 0
	_counted = false

func _on_asked(what: String, arg: int) -> void:
	match what:
		"catch": _asked = arg
		"vote": _voted = arg

func _add(what: String) -> void:
	data[what] = int(data[what]) + 1

func _look() -> void:
	if _people() < 2:               # practice, or alone with computer players: nothing is counted
		return
	var v: Dictionary = Net.view
	var was := _was
	_was = v
	if v.is_empty():
		return
	var before := JSON.stringify(data)
	if not was.is_empty():
		_compare(was, v)
	if v.phase == "over" and not _counted:
		_counted = true
		_end(v)
	if JSON.stringify(data) != before:
		write()

func _people() -> int:
	return Net.cast.values().filter(func(p: Dictionary) -> bool: return not p.get("bot", false)).size()

func _compare(was: Dictionary, v: Dictionary) -> void:
	var kind := ""                  # the job I was doing a moment ago
	if was.doing >= 0 and v.doing < 0:
		kind = Harbor.STATIONS[was.doing][0]
	if v.role == "crew" and v.done > was.done:
		_add("jobs")
		if kind in Harbor.JOBS:
			data.job_kinds[kind] = int(data.job_kinds.get(kind, 0)) + 1
		if not v.alive:
			_add("ghost_jobs")
	if kind == "engine" and was.engine_off and not v.engine_off:
		_add("engines")
	if kind == "bridge" and v.phase == "play" and was.bridge >= 0 and v.bridge < 0 and Net.clock() < was.bridge_end - 0.2:
		_add("bridges")
	if was.ride.is_empty() and not v.ride.is_empty():
		_add("rides")
	if v.has("wind") and was.get("wind", false) and not v.wind:
		_add("winds")
	if v.role == "impostor":
		if v.face_of and not was.face_of:
			_add("faces")
		if _asked and v.caught.has(_asked) and not was.caught.has(_asked):
			_add("caught")
			_asked = 0
	if v.has("meeting"):
		if was.phase == "play" and v.phase == "talk":
			_voted = 0
			if v.meeting.by == Net.me:
				_add("found" if v.meeting.found else "bells")
		if v.phase == "result" and was.phase != "result" and v.role == "crew":
			var r: Dictionary = v.meeting.result
			if r.out and r.out == _voted and r.was == "impostor" and v.meeting.voted.has(Net.me):
				_add("right_votes")

func _end(v: Dictionary) -> void:
	_add("rounds")
	if _people() >= 8:
		_add("full_rounds")
	if v.over.winner == v.role:
		_add("wins_" + str(v.role))
		if v.alive:
			_add("survived")
