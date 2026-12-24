extends Node
## The PB Studios account inside the game. The game never sees a password or a login: when it is started
## from the PB Studios app, the app opens a small door on this computer only (127.0.0.1) and hands over
## its number and a secret word (PBS_LINK=port:secret). Through it the game asks who is playing, what the
## credit shop sells, and asks the app to buy. The app and the database decide; the game only shows it.
## Started without the app, everything else works the same and the credit shop says how to open it.

signal changed

var linked := false             # started from the app and the app answered
var username := ""
var credits := 0                # euro cents
var admin := false
var verified := false
var shop := {}                  # item id -> {priceCents}
var owned := {}                 # item id -> true
var packs := []                 # coin packs paid for but not yet picked up: [{id, item}]
var busy := false

var _url := ""
var _secret := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var kv := OS.get_environment("PBS_LINK").split(":")
	if kv.size() == 2 and kv[0].is_valid_int():
		_url = "http://127.0.0.1:%d" % int(kv[0])
		_secret = kv[1]
	if _url != "":
		refresh()

func from_app() -> bool:
	return _url != ""

func _call(path: String, body := {}) -> Dictionary:
	var r := HTTPRequest.new()
	r.timeout = 25.0
	add_child(r)
	var err := r.request(_url + path, ["Content-Type: application/json", "X-PBS-Secret: " + _secret], HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		r.queue_free()
		return {"error": "offline"}
	var res: Array = await r.request_completed
	r.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": "offline"}
	var d = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	if not d is Dictionary:
		return {"error": "offline"}
	return d

func _take(d: Dictionary) -> void:
	username = str(d.get("username", username))
	credits = int(d.get("credits", credits))
	admin = d.get("admin", admin) == true
	verified = d.get("verified", verified) == true
	if d.get("shop") is Dictionary:
		shop = d.shop
	if d.get("owned") is Array:
		owned = {}
		for id in d.owned:
			owned[str(id)] = true
		Skins.remember(owned.keys())
	if d.get("packs") is Array:
		packs = d.packs
	linked = true
	changed.emit()

func refresh() -> bool:
	if _url == "":
		return false
	var d := await _call("/me")
	if d.has("error"):
		linked = false
		changed.emit()
		return false
	_take(d)
	return true

## Buys one thing with credits. Returns "" when it worked, or what to tell the player.
func buy(item: String) -> String:
	if busy:
		return ""
	if not linked:
		return "Open the game from the PB Studios app to use credits."
	busy = true
	# the price the player saw goes along: if it changed meanwhile, nothing is bought
	var d := await _call("/buy", {"item": item, "priceCents": int(shop.get(item, {}).get("priceCents", 0))})
	busy = false
	if d.has("error"):
		var why: String = {
			"offline": "No connection to the PB Studios app. Nothing was paid.",
			"credits": "Not enough credits.",
			"owned": "You already own this.",
			"price": "The price has changed. Look again before you buy.",
		}.get(str(d.error), "That did not work. Nothing was paid.")
		if str(d.error) == "price":
			await refresh()
		return why
	_take(d)
	return ""

## Coins that were paid for go into the run being played, each pack once.
func collect_packs() -> int:
	var got := 0
	if not linked or not Game.playing:
		return 0
	for p in packs.duplicate():
		var coins := Skins.coins_in(str(p.get("item", "")))
		if coins <= 0:
			continue
		var d := await _call("/collect", {"id": str(p.get("id", ""))})
		if d.has("error"):
			continue
		packs.erase(p)
		Game.coins += coins
		got += coins
	if got > 0:
		Game.coins_changed.emit(Game.coins)
		Game.save_game()
	return got

static func money(cents: int) -> String:
	return "€%d.%02d" % [cents / 100, cents % 100]
