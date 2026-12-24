class_name Skins
extends RefCounted
## What the credit shop sells: looks for the weapons and clothes (they never make anyone stronger),
## and packs of coins. Prices live in the database (shop/run-for-life); the looks live here.

## id: [title, what it is, slot, {material name: [colour, roughness, metal, glow colour, glow]}]
const LOOKS := {
	"gold_mace": ["GOLDEN MACE", "The mace of the first foreman, washed in gold.", "mace",
		{"mace_metal": [Color(1.0, 0.74, 0.28), 0.28, 1.0, Color(0.5, 0.3, 0.05), 0.15]}],
	"ember_sword": ["EMBER SWORD", "The Sword of Light, but the light is fire.", "sword",
		{"sword_blade": [Color(1.0, 0.42, 0.12), 0.3, 0.0, Color(1.0, 0.36, 0.08), 4.0]}],
	"veil_sword": ["VEIL SWORD", "A violet blade that remembers the portal.", "sword",
		{"sword_blade": [Color(0.62, 0.35, 1.0), 0.3, 0.0, Color(0.55, 0.28, 1.0), 4.0]}],
	"crimson_coat": ["CRIMSON COAT", "A deep red coat for the father.", "coat",
		{"wool_coat": [Color(0.42, 0.05, 0.05), 0.85, 0.0, Color.BLACK, 0.0]}],
	"night_coat": ["NIGHT COAT", "A midnight blue coat for the father.", "coat",
		{"wool_coat": [Color(0.05, 0.09, 0.26), 0.85, 0.0, Color.BLACK, 0.0]}],
	"sun_scarf": ["LUKA'S SUN SCARF", "Bright yellow, so Dad always sees you.", "scarf",
		{"scarf": [Color(1.0, 0.7, 0.08), 0.8, 0.0, Color(0.9, 0.5, 0.05), 0.35]}],
}
## id: [title, coins]
const PACKS := {
	"coins_500": ["500 COINS", 500],
	"coins_1500": ["1500 COINS", 1500],
}
const LIGHT := {"ember_sword": Color(1.0, 0.45, 0.15), "veil_sword": Color(0.6, 0.35, 1.0)}
const FILE := "user://looks.cfg"

static var _on := {}          # slot -> look id
static var _mine := []        # looks bought with this account (remembered for playing offline)
static var _read := false

static func _load() -> void:
	if _read:
		return
	_read = true
	var cf := ConfigFile.new()
	if cf.load(FILE) == OK:
		_mine = cf.get_value("looks", "mine", [])
		_on = cf.get_value("looks", "on", {})

static func _save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("looks", "mine", _mine)
	cf.set_value("looks", "on", _on)
	cf.save(FILE)

static func remember(ids: Array) -> void:
	_load()
	_mine = ids.filter(func(i): return LOOKS.has(i))
	for slot in _on.keys():
		if not _mine.has(_on[slot]):
			_on.erase(slot)
	_save()

static func is_on(id: String) -> bool:
	_load()
	return LOOKS.has(id) and _on.get(LOOKS[id][2], "") == id

static func wear(id: String, yes: bool) -> void:
	_load()
	if not LOOKS.has(id) or not _mine.has(id):
		return
	if yes:
		_on[LOOKS[id][2]] = id
	else:
		_on.erase(LOOKS[id][2])
	_save()

static func coins_in(id: String) -> int:
	return int(PACKS[id][1]) if PACKS.has(id) else 0

## The colour of the light the sword gives.
static func sword_light(normal: Color) -> Color:
	_load()
	return LIGHT.get(_on.get("sword", ""), normal)

## Puts the chosen looks on a dressed hero or weapon (called after Mats.dress; monsters never get here).
static func dress(root: Node) -> void:
	_load()
	if _on.is_empty() or root == null:
		return
	var mats := {}
	for slot in _on:
		if LOOKS.has(_on[slot]):
			mats.merge(LOOKS[_on[slot]][3])
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s)
			var nm := src.resource_name if src else ""
			if mats.has(nm):
				var c: Array = mats[nm]
				m.set_surface_override_material(s, Mats.plain(c[0], c[1], c[2], c[3], c[4]))
