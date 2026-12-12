extends Node
## Music, sound effects and the spoken voices of the father, the son and the narrator.

const DIR := "res://assets/audio/"
var _music: Array[AudioStreamPlayer] = []
var _music_on := 0
var _music_name := ""
var _sfx_pool: Array[AudioStreamPlayer] = []
var _cache := {}
var _voices := {}
var _tts_ok := false
var _heart: AudioStreamPlayer
var _voice: AudioStreamPlayer

var spatial_parent: Node = null     # the level (3D sounds must live in the world the cameras see)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	# a little cave reverb on effects
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.75
		rv.damping = 0.55
		rv.wet = 0.18
		rv.dry = 0.9
		AudioServer.add_bus_effect(sfx, rv)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		add_child(p)
		_music.append(p)
	for i in 16:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)
	_heart = AudioStreamPlayer.new()
	_heart.bus = "SFX"
	add_child(_heart)
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voice"
	add_child(_voice)
	apply_volumes()
	_setup_tts()

func apply_volumes() -> void:
	var s: Dictionary = Game.settings
	_set_bus("Master", s.master)
	_set_bus("Music", s.music)
	_set_bus("SFX", s.sfx)
	_set_bus("Voice", s.voice)

func _set_bus(n: String, v: float) -> void:
	var i := AudioServer.get_bus_index(n)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)

func stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var s: AudioStream = null
	for ext in [".ogg", ".wav", ".mp3"]:
		if ResourceLoader.exists(DIR + name + ext):
			s = load(DIR + name + ext)
			break
	_cache[name] = s
	return s

func music(name: String, fade := 2.0) -> void:
	if name == _music_name:
		return
	_music_name = name
	var old := _music[_music_on]
	_music_on = 1 - _music_on
	var nu := _music[_music_on]
	if old.playing:
		var tw := create_tween()
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.tween_callback(old.stop)
	var s := stream(name) if name != "" else null
	if s:
		if s is AudioStreamOggVorbis:
			s.loop = true
		elif s is AudioStreamWAV:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(s.get_length() * s.mix_rate)
		nu.stream = s
		nu.volume_db = -60.0
		nu.play()
		var tw2 := create_tween()
		tw2.tween_property(nu, "volume_db", 0.0, fade)

func sfx(name: String, vol_db := 0.0, pitch := 1.0) -> void:
	var s := stream(name)
	if s == null:
		return
	for p in _sfx_pool:
		if not p.playing:
			p.stream = s
			p.volume_db = vol_db
			p.pitch_scale = pitch * randf_range(0.95, 1.05)
			p.play()
			return

func sfx3d(name: String, pos: Vector3, vol_db := 0.0, pitch := 1.0, max_dist := 40.0) -> void:
	var s := stream(name)
	var tree := get_tree()
	var parent: Node = spatial_parent if is_instance_valid(spatial_parent) else tree.current_scene
	if s == null or parent == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.bus = "SFX"
	p.volume_db = vol_db
	p.unit_size = 6.0
	p.max_distance = max_dist
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.attenuation_filter_cutoff_hz = 9000
	parent.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)

func heartbeat(on: bool) -> void:
	if on and not _heart.playing:
		var s := stream("heartbeat")
		if s:
			if s is AudioStreamWAV:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_end = int(s.get_length() * s.mix_rate)
			_heart.stream = s
			_heart.play()
	elif not on and _heart.playing:
		_heart.stop()

# ------------------------------------------------------------------ voices
func _setup_tts() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var all := DisplayServer.tts_get_voices()
	if all.is_empty():
		return
	_tts_ok = true
	var en := DisplayServer.tts_get_voices_for_language("en")
	if en.is_empty():
		en = PackedStringArray([all[0].id])
	var male := _pick(all, ["Daniel", "Alex", "Fred", "David", "George", "Ralph", "male", "Male"], en[0])
	var young := _pick(all, ["Junior", "Rishi", "Aaron", "Arthur", "Oliver", "Tom", "child"], en[min(1, en.size() - 1)])
	var narr := _pick(all, ["Moira", "Karen", "Serena", "Samantha", "Kate", "Zira", "female", "Female"], en[0])
	_voices = {
		"Vuk": {"id": male, "pitch": 0.78, "rate": 0.95},
		"Stefan": {"id": male, "pitch": 0.9, "rate": 1.0},
		"Luka": {"id": young, "pitch": 1.55, "rate": 1.08},
		"Narrator": {"id": narr, "pitch": 0.85, "rate": 0.9},
	}

func _pick(all: Array, wanted: Array, fallback: String) -> String:
	for w in wanted:
		for v in all:
			if String(v.name).contains(w) and String(v.language).begins_with("en"):
				return v.id
	return fallback

func speak(who: String, text: String) -> void:
	if not Game.settings.voices or Game.settings.voice <= 0.01:
		return
	if who == "Dad":
		who = Game.hero_info().name
	# pre-recorded line (tools/make_voices.py); live text-to-speech only as a fallback
	var path := DIR + "vo/" + who + "_" + (who + "|" + text).md5_text().substr(0, 12) + ".mp3"
	if OS.has_feature("editor") and OS.get_cmdline_user_args().has("--vo"):
		print("VO ", who, " ", ResourceLoader.exists(path), " ", text)
	if ResourceLoader.exists(path):
		stop_voice()
		_voice.stream = load(path)
		_voice.play()
		return
	if not _tts_ok:
		return
	var v: Dictionary = _voices.get(who, _voices.get("Narrator", {}))
	if v.is_empty():
		return
	DisplayServer.tts_speak(text, v.id, int(Game.settings.voice * Game.settings.master * 100), v.pitch, v.rate, 0, false)

func voice_playing() -> bool:
	return _voice.playing

func voice_length() -> float:
	return _voice.stream.get_length() if _voice.playing and _voice.stream else 0.0

func stop_voice() -> void:
	_voice.stop()
	if _tts_ok:
		DisplayServer.tts_stop()
