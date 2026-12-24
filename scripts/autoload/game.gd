extends Node
## Game state, settings, saves, difficulty, coins, upgrades, hints and stories.

signal coins_changed(amount: int)
signal objective_changed(text: String)
signal subtitle(who: String, text: String, seconds: float)
signal settings_changed
signal hint_ready_changed(ready: bool)

## There is one father, Stefan. At the start you choose his weapon.
const WEAPONS := {
	"mace": {
		"name": "Stefan", "weapon": "mace", "title": "MACE", "label": "Mace",
		"desc": "A heavy iron mace. Huge damage when you jump down on monsters from a height.",
		"plunge_mult": 2.6, "ground_mult": 1.0, "speed": 1.0, "defense": 1.15, "combo_speed": 0.85,
	},
	"sword": {
		"name": "Stefan", "weapon": "sword", "title": "SWORD OF LIGHT", "label": "Sword of Light",
		"desc": "A blade that glows in the dark. Steady, precise cuts and the most damage on the ground.",
		"plunge_mult": 1.2, "ground_mult": 1.35, "speed": 1.06, "defense": 1.0, "combo_speed": 0.92,
	},
}
const DIFFICULTY_NAMES := ["Easy", "Medium", "Hard"]
const ENEMY_DAMAGE := [0.75, 1.25, 1.75]
const ENEMY_HEALTH := [0.9, 1.3, 1.7]
const ENEMY_AGGRO := [1.25, 0.85, 0.6]     # attack cooldown factor
const GUARD_AFTER := [4, 3, 2]             # light hits in a row before a monster raises its guard
const HERBS_MAX := [4, 3, 2]
const COIN_GAIN := [1.25, 1.0, 0.85]
const UPGRADE_COST := [60, 120, 200, 320, 480, 650, 850]
const MAX_UPGRADE := 5                     # New Game+ opens two more levels
const NG_HEALTH := 0.35                    # New Game+: monsters get this much more health per round
const NG_DAMAGE := 0.25                    # ... and hit this much harder
## Abilities bought once at a shrine: [id, title, description, cost]
const SKILLS := [
	["fire_stones", "LUKA'S BURNING STONES", "Luka's stones set monsters on fire. Fire is light: it burns the shades too.", 250],
	["slam", "FATHER'S GROUND SLAM", "Hold the heavy attack to charge it, let go to shake the ground and throw back every monster around you.", 300],
	["pouch", "HERB POUCH", "Carry one more bunch of healing herbs.", 150],
]
## Pages left behind in the caves: they tell what happened here. "at" = [mark, offset, side (-1 left wall .. 1 right wall)]
const NOTES := [
	{"title": "Shift log, the Black Mine", "at": ["hall1", -2, 0.85],
		"text": "\"Day 41. We broke into a hollow that is on no map. The air in it is warm and the rock hums like a beehive. The foreman says we keep digging. Double pay.\""},
	{"title": "A miner's last page", "at": ["hall2", 0, 0.42],
		"text": "\"We lit the three lamps the way the old foreman taught us. First the one by the cart, then the one by the bones, last the one by the water. The gate rose. Then the singing started.\""},
	{"title": "The foreman's order", "at": ["shrine1", 4, -0.9],
		"text": "\"No man leaves the shaft before the quota is met. Whoever hears singing in the deep tunnel reports to me and to no one else. Whoever runs, I will find.\""},
	{"title": "A letter, never sent", "at": ["weep1", -3, 0.85],
		"text": "\"My love, they say the shaft fell in on you. But every night I hear you calling from under the floor of our house. I am coming down to bring you home. Wait for me.\""},
	{"title": "Three stones", "at": ["gate4", -4, -0.85],
		"text": "\"The three stones wake only together. Two a man can reach. The third sits too high on the wall. The water boy could hit it with a pebble from his sling, so we sent the water boy.\""},
	{"title": "Rescue party, last entry", "at": ["shrine2", 4, -0.9],
		"text": "\"Twelve of us came down for the lost crew. Four are left. A woman walks ahead of us, crying, and each time we follow her one more of us is gone. Do not follow the crying.\""},
	{"title": "A child's drawing", "at": ["bone1", -2, 0.85],
		"text": "A drawing in charcoal: a man, a boy and a big sun over a mountain. Under it, in a child's hand: \"Dad says we will see the sun again.\""},
	{"title": "The carver's confession", "at": ["statues", -7, 0.85],
		"text": "\"He made us carve them. Every face turned to the gate, so he would always know when someone tries to leave. I carved my own face last. It is the one that does not look away.\""},
	{"title": "The first man's journal", "at": ["veil1", -2, 0.85],
		"text": "\"Year three? Four? I have forgotten my wife's face. I only remember that I had a son. If the portal opens again and brings a boy, I will keep him. I will not be alone in here anymore.\""},
	{"title": "The last page", "at": ["shrine4", 3, -0.9],
		"text": "\"The Veil is held together by the one who keeps the gate. If he falls, everything falls. Then run toward the cold air, and do not stop for anything.\""},
]
const HINT_INTERVAL := 3600.0
const AREAS := ["The Black Mine", "The Weeping Caves", "The Bone Hollow", "The Veil Gate", "The Way Out"]

const STORIES := [
	{"id": "intro", "title": "The Portal", "lines": [
		["Narrator", "Long ago, the miners of the Black Mine dug too deep."],
		["Narrator", "A portal opened in the rock, and a man was pulled through it. They called that place the Veil."],
		["Narrator", "Last night it opened again. It took a father and his son."],
		["Stefan", "Luka. Stay close to me. Whatever happens, we walk out of here together."],
		["Luka", "I can hear something breathing in the dark, Dad."],
	]},
	{"id": "foreman", "title": "The Foreman", "lines": [
		["Narrator", "The Foreman led the last crew of the Black Mine. The Veil kept him digging, long after he died."],
		["Luka", "He is still holding his pickaxe. Like he never stopped working."],
	]},
	{"id": "weeper", "title": "The Weeper", "lines": [
		["Narrator", "She came looking for her husband the night the portal opened. She is still crying for him."],
		["Stefan", "She wanted to take you, Luka. I will never let that happen."],
	]},
	{"id": "hollow", "title": "The Bone Hollow", "lines": [
		["Narrator", "Everyone the Veil kept ends up here. The crawlers nest in their bones."],
		["Luka", "Dad, the statues. They all look the same way. Toward the gate."],
	]},
	{"id": "warden", "title": "The Hollow Warden", "lines": [
		["Narrator", "The man who was trapped first. Years in the Veil hollowed him out until only the hunger was left."],
		["Narrator", "He keeps the gate. He wants a son to stay with him forever."],
		["Narrator", "With the Warden gone, nothing held the Veil together. The portal died, and the mountain began to fall."],
	]},
	{"id": "ending", "title": "Home", "lines": [
		["Narrator", "Behind them the mountain swallowed the Veil, and the portal with it."],
		["Narrator", "Ahead was a cold grey dawn, wet grass and the smell of rain. The real world."],
		["Luka", "We made it, Dad. We're really outside."],
		["Stefan", "We did it together. Now let's go home."],
	]},
]

# --- per-run state (saved) ---
const FATHER := "stefan"                  # the father's model
var weapon := "mace"
var difficulty := 1
var coop := false
var tutorial := true
var watch_story := true
var coins := 0
var herbs := 3
var upgrades := {"dad_str": 0, "dad_hp": 0, "son_str": 0, "son_hp": 0}
var skills := []               # abilities bought at the shrines (see SKILLS)
var ng := 0                   # New Game+ round: 0 = first time through
var stats := {}               # this run: kills, falls, parries, coins
var checkpoint := "start"
var area := 0
var playtime := 0.0
var hint_time := 0.0          # playtime when the next hint becomes available
var solved := {}              # puzzle / door / boss ids
var stories_seen := ["intro"]
var notes_found := []
var objective := ""
var hint_text := ""
var hint_target := Vector3.ZERO
var slot := 1
var playing := false
var cheated := false          # the admin helped in this run: it is saved, and it unlocks no trophies
var cheats := {}              # what the admin has switched on right now (never saved)

# --- settings (saved separately) ---
var settings := {
	"master": 0.9, "music": 0.7, "sfx": 0.9, "voice": 1.0,
	"fullscreen": true, "vsync": true, "quality": 1, "render_scale": 0.75, "fov": 72.0, "brightness": 1.0,
	"subtitles": true, "voices": true, "camera_shake": true, "vibration": true,
	"sensitivity": 1.0, "invert_y": false, "hints": true, "language": "en",
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var t := Translation.new()
	t.locale = "sr"
	for k in LangSR.SR:
		t.add_message(k, LangSR.SR[k])
	TranslationServer.add_translation(t)
	_frag_keys = LangSR.FRAG.keys()
	_frag_keys.sort_custom(func(a, b): return String(a).length() > String(b).length())
	load_settings()
	apply_language()
	apply_video()

var _frag_keys := []

func apply_language() -> void:
	TranslationServer.set_locale("sr" if settings.get("language", "en") == "sr" else "en")

func serbian() -> bool:
	return settings.get("language", "en") == "sr"

func T(text: String) -> String:
	## Translate any text: whole sentences first, then the known pieces of composed texts.
	if not serbian() or text == "":
		return text
	var whole := tr(text)
	if whole != text:
		return whole
	var out := text
	for k in _frag_keys:
		if out.contains(k):
			out = out.replace(k, LangSR.FRAG[k])
	return out

func _process(delta: float) -> void:
	if playing and not get_tree().paused:
		var was_ready := hint_is_ready()
		playtime += delta
		if hint_is_ready() != was_ready:
			hint_ready_changed.emit(hint_is_ready())

# ------------------------------------------------------------------ run
func new_run(p_weapon: String, p_difficulty: int, p_coop: bool, p_tutorial: bool, p_story: bool, p_slot: int) -> void:
	weapon = p_weapon if WEAPONS.has(p_weapon) else "mace"
	difficulty = p_difficulty
	coop = p_coop
	tutorial = p_tutorial
	watch_story = p_story
	coins = 0
	herbs = HERBS_MAX[difficulty]
	upgrades = {"dad_str": 0, "dad_hp": 0, "son_str": 0, "son_hp": 0}
	checkpoint = "start"
	area = 0
	playtime = 0.0
	hint_time = 0.0
	solved = {}
	stories_seen = ["intro"]
	notes_found = []
	skills = []
	ng = 0
	stats = new_stats()
	cheated = false
	cheats = {}
	slot = p_slot

static func new_stats() -> Dictionary:
	return {"kills": 0, "falls": 0, "parries": 0, "coins": 0}

func cheat(id: String) -> bool:
	return cheats.get(id, false) and Online.admin

func set_cheat(id: String, on: bool) -> void:
	if not Online.admin:
		return
	cheats[id] = on
	cheated = cheated or on

func count(stat: String, n := 1) -> void:
	stats[stat] = int(stats.get(stat, 0)) + n

func finished() -> bool:
	return solved.get("finished", false)

func start_new_game_plus() -> void:
	## After the ending: walk in again. Upgrades, abilities, coins, notes and stories stay; the monsters get stronger.
	ng += 1
	herbs = herbs_max()
	checkpoint = "start"
	area = 0
	playtime = 0.0
	hint_time = 0.0
	solved = {}
	stats = new_stats()
	tutorial = false
	watch_story = false
	save_game()

func hero_info() -> Dictionary:
	return WEAPONS[weapon]

static func weapon_of(d: Dictionary) -> String:
	## saves from before the weapon choice stored the father: Vuk had the mace, Stefan the sword
	var w: String = d.get("weapon", {"vuk": "mace", "stefan": "sword"}.get(d.get("hero", "vuk"), "mace"))
	return w if WEAPONS.has(w) else "mace"

func add_coins(n: int) -> void:
	var got := int(round(n * COIN_GAIN[difficulty]))
	coins += got
	count("coins", got)
	coins_changed.emit(coins)

func max_upgrade() -> int:
	return MAX_UPGRADE + (2 if ng > 0 else 0)

func upgrade_cost(key: String) -> int:
	var lv: int = upgrades.get(key, 0)
	return UPGRADE_COST[lv] if lv < max_upgrade() else -1

func has_skill(id: String) -> bool:
	return skills.has(id)

func skill_cost(id: String) -> int:
	for sk in SKILLS:
		if sk[0] == id:
			return -1 if has_skill(id) else int(sk[3])
	return -1

func buy_skill(id: String) -> bool:
	var cost := skill_cost(id)
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	skills.append(id)
	if id == "pouch":
		herbs = herbs_max()
	coins_changed.emit(coins)
	return true

func herbs_max() -> int:
	return HERBS_MAX[difficulty] + (1 if has_skill("pouch") else 0)

func enemy_health() -> float:
	return ENEMY_HEALTH[difficulty] * (1.0 + NG_HEALTH * ng)

func enemy_damage() -> float:
	return ENEMY_DAMAGE[difficulty] * (1.0 + NG_DAMAGE * ng)

func buy_upgrade(key: String) -> bool:
	var cost := upgrade_cost(key)
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	upgrades[key] = upgrades.get(key, 0) + 1
	coins_changed.emit(coins)
	return true

func dad_damage_mult() -> float:
	return 1.0 + 0.18 * upgrades.dad_str

func dad_max_health() -> float:
	return 100.0 + 20.0 * upgrades.dad_hp

func son_damage_mult() -> float:
	return 1.0 + 0.25 * upgrades.son_str

func son_max_health() -> float:
	return 70.0 + 15.0 * upgrades.son_hp

func set_objective(text: String, hint: String = "", target: Vector3 = Vector3.ZERO) -> void:
	objective = text
	hint_text = hint
	hint_target = target
	objective_changed.emit(text)

func say(who: String, text: String, seconds: float = 0.0) -> void:
	if seconds <= 0.0:
		seconds = clampf(1.2 + text.length() * 0.055, 2.0, 7.0)
	Audio.speak(who, text)
	seconds = maxf(seconds, Audio.voice_length() + 0.4)
	subtitle.emit(who, text, seconds)

func hint_is_ready() -> bool:
	return playtime >= hint_time

func hint_wait() -> float:
	return maxf(0.0, hint_time - playtime)

func use_hint() -> bool:
	if not hint_is_ready() or hint_text == "":
		return false
	hint_time = playtime + HINT_INTERVAL
	hint_ready_changed.emit(false)
	return true

func unlock_story(id: String) -> void:
	if not stories_seen.has(id):
		stories_seen.append(id)

func story(id: String) -> Dictionary:
	for s in STORIES:
		if s.id == id:
			return s
	return {}

# ------------------------------------------------------------------ saves
func save_path(s: int) -> String:
	return "user://save_%d.json" % s

func save_game(s: int = -1) -> void:
	if s < 0:
		s = slot
	var d := {
		"version": 2, "weapon": weapon, "difficulty": difficulty, "coop": coop, "tutorial": false,
		"coins": coins, "herbs": herbs, "upgrades": upgrades, "checkpoint": checkpoint, "area": area, "playtime": playtime,
		"hint_time": hint_time, "solved": solved, "stories_seen": stories_seen, "notes_found": notes_found,
		"skills": skills, "ng": ng, "stats": stats, "cheats": cheated,
		"saved_at": Time.get_datetime_string_from_system(false, true),
	}
	var f := FileAccess.open(save_path(s), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "\t"))

func read_slot(s: int) -> Dictionary:
	if not FileAccess.file_exists(save_path(s)):
		return {}
	var f := FileAccess.open(save_path(s), FileAccess.READ)
	if f == null:
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {}

func load_game(s: int) -> bool:
	var d := read_slot(s)
	if d.is_empty():
		return false
	slot = s
	weapon = weapon_of(d)
	difficulty = int(d.get("difficulty", 1))
	coop = d.get("coop", false)
	tutorial = false
	watch_story = false
	coins = int(d.get("coins", 0))
	herbs = int(d.get("herbs", HERBS_MAX[clampi(int(d.get("difficulty", 1)), 0, 2)]))
	upgrades = d.get("upgrades", upgrades)
	for k in upgrades.keys():
		upgrades[k] = int(upgrades[k])
	checkpoint = d.get("checkpoint", "start")
	area = int(d.get("area", 0))
	playtime = float(d.get("playtime", 0.0))
	hint_time = float(d.get("hint_time", 0.0))
	solved = d.get("solved", {})
	stories_seen = d.get("stories_seen", ["intro"])
	notes_found = d.get("notes_found", [])
	skills = d.get("skills", [])
	ng = int(d.get("ng", 0))
	cheated = d.get("cheats", false) == true
	cheats = {}
	stats = new_stats()
	var st: Dictionary = d.get("stats", {})
	for k in st:
		stats[k] = int(st[k])
	return true

func delete_slot(s: int) -> void:
	if FileAccess.file_exists(save_path(s)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path(s)))

func latest_slot() -> int:
	var best := -1
	var best_t := ""
	for s in range(1, 4):
		var d := read_slot(s)
		if not d.is_empty() and str(d.get("saved_at", "")) > best_t:
			best_t = str(d.get("saved_at", ""))
			best = s
	return best

func slot_summary(s: int) -> String:
	var d := read_slot(s)
	if d.is_empty():
		return "Empty"
	var mins := int(float(d.get("playtime", 0.0)) / 60.0)
	var where := tr("Finished") if (d.get("solved", {}) as Dictionary).get("finished", false) else tr(AREAS[clampi(int(d.get("area", 0)), 0, AREAS.size() - 1)])
	var ngp := ("NG+%d · " % int(d.get("ng", 0))) if int(d.get("ng", 0)) > 0 else ""
	return "%s%s · %s · %s · %d min" % [ngp, "Stefan (" + tr(WEAPONS[weapon_of(d)].label) + ")", where,
		tr(DIFFICULTY_NAMES[clampi(int(d.get("difficulty", 1)), 0, 2)]), mins]

func slot_finished(s: int) -> bool:
	return (read_slot(s).get("solved", {}) as Dictionary).get("finished", false)

func notes_found_anywhere() -> Array:
	## notes found in this run or in any save slot
	var all := notes_found.duplicate()
	for s in range(1, 4):
		for t in read_slot(s).get("notes_found", []):
			if not all.has(t):
				all.append(t)
	return all

# ------------------------------------------------------------------ settings
func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("settings", k, settings[k])
		Inputs.load_bindings(cf)

func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	Inputs.save_bindings(cf)
	cf.save("user://settings.cfg")
	settings_changed.emit()

func set_setting(k: String, v) -> void:
	settings[k] = v
	if k in ["fullscreen", "vsync", "render_scale"]:
		apply_video()
	if k in ["master", "music", "sfx", "voice"]:
		Audio.apply_volumes()
	if k == "language":
		apply_language()
	save_settings()

func apply_video() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	if settings.fullscreen:
		win.mode = Window.MODE_FULLSCREEN
	elif win.mode == Window.MODE_FULLSCREEN or win.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
		win.mode = Window.MODE_WINDOWED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if float(settings.render_scale) < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = float(settings.render_scale)
	settings_changed.emit()

func quality() -> int:
	return int(settings.quality)
