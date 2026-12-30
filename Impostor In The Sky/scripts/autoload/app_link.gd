extends Node
## The PB Studios account inside the game. The game never sees a password, a login or an email: the PB Studios
## app opens a small door on this computer only (127.0.0.1) and hands over its number and a secret word
## (PBS_LINK=port:secret). The app does every read and write in the database; the rules there check it again.

var player := ""        # a number for this player, not the account id
var username := ""
var problem := "app"    # "" = ready to play online, or why not: app, signin, old, offline

var _url := ""
var _secret := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var kv := OS.get_environment("PBS_LINK").split(":")
	if kv.size() == 2 and kv[0].is_valid_int():
		_url = "http://127.0.0.1:%d" % int(kv[0])
		_secret = kv[1]

func ask(path: String, body := {}) -> Dictionary:
	if _url == "":
		return {"error": "app"}
	var r := HTTPRequest.new()
	r.timeout = 25.0
	add_child(r)
	if r.request(_url + path, ["Content-Type: application/json", "X-PBS-Secret: " + _secret], HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		r.queue_free()
		return {"error": "offline"}
	var res: Array = await r.request_completed
	r.queue_free()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"error": "offline"}
	if res[1] == 404:
		return {"error": "old"}      # this app is too old and does not know rooms
	var d: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	return d if d is Dictionary else {"error": "offline"}

## Who is playing, and can this app make rooms? Called before every online menu.
func check() -> String:
	var me := await ask("/me")
	if me.has("error"):
		problem = "signin" if me.error == "denied" else str(me.error)
		return problem
	player = str(me.get("player", ""))
	username = str(me.get("username", ""))
	var inv := await ask("/invites")
	problem = str(inv.error) if inv.has("error") else ""
	return problem
