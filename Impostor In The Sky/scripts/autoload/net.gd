extends Node
## Playing together. The player who makes the room is the host: everybody connects directly to that computer and
## it decides everything. A player's game only asks. The database is used only to introduce two computers to each
## other (through AppLink) and is silent while a round is played.

signal room_changed                 # players, looks, ready or settings
signal round_started
signal round_ended                  # back in the lobby with everybody
signal view_changed                 # what I may know about the round changed
signal asked(what: String, arg: int)      # I asked the host for something
signal refused(why: String)         # the host said no to what I asked
signal left(reason: String)         # back to the menu: "", host-left, removed, lost

const STUN := ["stun:stun.l.google.com:19302", "stun:stun.cloudflare.com:3478"]   # free; they only tell a computer its own address
const MIN_PLAYERS := 4              # computer players count too
const COLORS := 8
const SYMBOLS := 8
const SCARVES := 6
const SPEEDS := [4.0, 5.2, 6.4]     # metres in a second: Slow, Normal, Fast
const CONNECT_TIME := 25.0          # after this we say "Could not connect"
const SILENCE := 8.0                # nothing heard for so long: this player is gone
const SEND := 1.0 / 15.0

const NORMAL := {"players": 8, "impostors": 2, "bots": true, "storms": true, "meet": 60, "vote": 30, "speed": 1, "catch": 45, "jobs": 5}

var state := "none"                 # none, making, joining, lobby, playing
var is_host := false
var me := 0                         # my number in this room = my place, 1 to 8. The host is 1.
var code := ""
var players := {}                   # number -> {name, color, symbol, scarf, ready, host}
var settings: Dictionary = NORMAL.duplicate()
var logic: RoundLogic               # host only: the round itself. Guests never get it.
var bots: Bots                      # host only: the computer players
var practice := false               # alone with computer players, without any network
var paused := false                 # practice only: the round waits
var view := {}                      # what I may know, see RoundLogic.view()
var spots := {}                     # number -> the figures I can see now, see RoundLogic.read()
var clouds := {}                    # caught player -> place, only close ones
var cast := {}                      # everybody who started this round, also those who left later
var height := 500.0
var my_pos := Vector2.ZERO          # where my own game thinks I am
var my_yaw := 0.0
var my_moving := false
var corrected := 0                  # how often the host put me back (tests)

var _peer: WebRTCMultiplayerPeer
var _wires := {}                    # number -> Wire
var _ids := {}                      # host only: number -> player id from the app
var _heard := {}                    # number -> last time we heard from it
var _asks := {}                     # host only: number -> how much a player asked lately
var _sent := {}                     # host only: number -> the view that player has
var _look_at := 0.0
var _robot_time := 0.0
var _clock := 0.0
var _clock_at := 0.0
var _tick := 0.0
var _beat := 0.0
var _busy_until := 0.0
var _run := 0                       # raised with every room, so old waiting loops stop

class Wire:
	var pc: WebRTCPeerConnection
	var type := ""
	var sdp := ""
	var ice: Array = []
	var born := 0.0

func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version"))

func now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	(multiplayer as SceneMultiplayer).server_relay = false      # guests can talk only to the host
	multiplayer.peer_connected.connect(_on_connected)
	multiplayer.peer_disconnected.connect(_on_gone)
	multiplayer.server_disconnected.connect(func() -> void: _finish("host-left"))

## The plugin waits for every connection when the game closes, so an open one would freeze the window forever.
func _exit_tree() -> void:
	if state == "none" and _wires.is_empty():
		return
	if is_host and _peer:
		_bye.rpc("host-left")
	var old := _peer
	var wires := _wires
	_clear()
	_close(old, wires)

# ---------------------------------------------------------------- making and joining

## Returns "" or the reason why it did not work.
func make_room(wanted: Dictionary) -> String:
	await leave()
	_run += 1
	var run := _run
	state = "making"
	settings = clean_settings(wanted)
	var r := await AppLink.ask("/room/make", {"version": version(), "max": settings.players})
	if run != _run:
		return "cancelled"
	if r.has("error"):
		state = "none"
		return str(r.error)
	_peer = WebRTCMultiplayerPeer.new()
	if _peer.create_server() != OK:
		state = "none"
		AppLink.ask("/room/leave")
		return "failed"
	multiplayer.multiplayer_peer = _peer
	code = str(r.code)
	is_host = true
	me = 1
	players = {1: _new_player(AppLink.username, 1)}
	players[1].host = true
	state = "lobby"
	_busy_until = now() + 60.0
	room_changed.emit()
	_wait_for_players(run)
	return ""

func join_room(number: String) -> Dictionary:
	await leave()
	_run += 1
	var run := _run
	state = "joining"
	var began := now()
	var r := await AppLink.ask("/room/join", {"code": number, "version": version()})
	if run != _run:
		return {"error": "cancelled"}
	if r.has("error"):
		state = "none"
		return r
	me = int(r.seat)
	_peer = WebRTCMultiplayerPeer.new()
	_peer.create_client(me)
	multiplayer.multiplayer_peer = _peer
	var w := _new_wire(1)
	if w == null:
		return await _give_up(run, began)
	w.pc.create_offer()
	await _gathered(w)
	if run != _run:
		return {"error": "cancelled"}
	var s := await AppLink.ask("/room/send", {"type": "offer", "sdp": w.sdp, "ice": _best(w.ice)})
	var answered := false
	while run == _run and not s.has("error") and now() - began < CONNECT_TIME and not players.has(me):
		if not answered:
			var got := await AppLink.ask("/room/signals")
			if run != _run:
				break
			for a: Dictionary in got.get("list", []):
				if a.get("type") == "answer" and w.pc:
					answered = true
					w.pc.set_remote_description("answer", str(a.sdp))
					_add_ice(w, a.get("ice", []))
		await get_tree().create_timer(0.1 if answered else 2.0).timeout
	if run != _run:
		return {"error": "cancelled"}
	if not players.has(me):
		return await _give_up(run, began)
	_note(true, now() - began)
	code = number.replace(" ", "")
	return {}

func _give_up(run: int, began: float) -> Dictionary:
	_note(false, now() - began)
	if run == _run:
		await leave()
	return {"error": "connect"}

## Host: look for new players. One short request every 2 seconds while somebody is joining, every 5 when it is quiet,
## none when the room is full or the round has started.
func _wait_for_players(run: int) -> void:
	while run == _run and is_host:
		if state == "lobby" and _wires.size() + 1 < int(settings.players):
			var here := []
			for n: int in _wires:
				if _ids.has(n):
					here.append(_ids[n])
			var d := await AppLink.ask("/room/signals", {"here": here})
			if run != _run:
				return
			for s: Dictionary in d.get("list", []):
				_busy_until = now() + 60.0
				_answer(run, s)
		await get_tree().create_timer(2.0 if now() < _busy_until else 5.0).timeout

func _answer(run: int, s: Dictionary) -> void:
	var n := int(s.get("seat", 0))
	if n < 2 or n > 8 or str(s.get("type")) != "offer":
		return
	if _wires.has(n):
		_drop(n)
	_ids[n] = str(s.id)
	var w := _new_wire(n)
	if w == null:
		return
	w.pc.set_remote_description("offer", str(s.sdp))
	_add_ice(w, s.get("ice", []))
	players.erase(n)
	_names[n] = str(s.name)
	await _gathered(w)
	if run != _run or _wires.get(n) != w:
		return
	await AppLink.ask("/room/send", {"to": s.id, "type": "answer", "sdp": w.sdp, "ice": _best(w.ice)})

var _names := {}

func _new_wire(n: int) -> Wire:
	var w := Wire.new()
	w.pc = WebRTCPeerConnection.new()
	w.born = now()
	var cfg := {} if OS.get_environment("IITS_STUN") == "off" else {"iceServers": [{"urls": STUN}]}
	if w.pc.initialize(cfg) != OK:
		push_warning("No WebRTC plugin")
		return null
	w.pc.session_description_created.connect(func(type: String, sdp: String) -> void:
		w.type = type
		w.sdp = sdp
		if w.pc:
			w.pc.set_local_description(type, sdp))
	w.pc.ice_candidate_created.connect(func(media: String, index: int, cand: String) -> void:
		w.ice.append({"m": media, "i": index, "c": cand}))
	_wires[n] = w
	if _peer.add_peer(w.pc, n) != OK:
		_wires.erase(n)
		return null
	return w

## Waits until this computer knows its own addresses, so one message is enough.
func _gathered(w: Wire) -> void:
	var until := now() + 3.0
	while w.pc and now() < until and (w.sdp == "" or w.pc.get_gathering_state() != WebRTCPeerConnection.GATHERING_STATE_COMPLETE):
		await get_tree().process_frame

## Addresses seen from outside first: they are the ones a friend in another house needs.
func _best(ice: Array) -> Array:
	var out := ice.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.c.contains("srflx") and not b.c.contains("srflx"))
	return out.slice(0, 20)

func _add_ice(w: Wire, list: Array) -> void:
	for x: Dictionary in list:
		w.pc.add_ice_candidate(str(x.get("m", "")), int(x.get("i", 0)), str(x.get("c", "")))

# ---------------------------------------------------------------- who is here

func _on_connected(n: int) -> void:
	_heard[n] = now()
	if not is_host:
		return
	if state != "lobby" or not _names.has(n):
		_drop(n)
		return
	players[n] = _new_player(_names[n], n)
	_tell_room()

func _on_gone(n: int) -> void:
	if not is_host or not (_wires.has(n) or players.has(n)):
		return
	_forget(n)
	_tell_room()

func _forget(n: int) -> void:
	var was: String = _ids.get(n, "")
	_release(n)
	for d: Dictionary in [_ids, _names, _heard, _asks, _sent, spots, players]:
		d.erase(n)
	if logic:
		logic.leave(n)
		_pump()
	if was != "" and state == "lobby":
		AppLink.ask("/room/remove", {"id": was, "how": "gone"})

func _drop(n: int) -> void:
	if _peer and _peer.has_peer(n):
		_peer.remove_peer(n)
	_release(n)

## Lets go of one connection. A forgotten open one would freeze the game when it closes.
func _release(n: int) -> void:
	if not _wires.has(n):
		return
	var w: Wire = _wires[n]
	_wires.erase(n)
	_let_go.call_deferred(w)      # never while the plugin is still talking about it

func _let_go(w: Wire) -> void:
	if w.pc:
		w.pc.close()
	w.pc = null

## Host only. block = this player can never join a room of mine again.
func remove_player(n: int, block := false) -> void:
	if not is_host or n == 1 or not players.has(n):
		return
	var id: String = _ids.get(n, "")
	_bye.rpc_id(n, "removed")
	_ids.erase(n)      # the app gets one message about it, below
	players.erase(n)
	_tell_room()
	AppLink.ask("/room/remove", {"id": id, "how": "block" if block else "remove"})
	await get_tree().create_timer(0.4).timeout
	_drop(n)
	_forget(n)

func leave() -> void:
	if state == "none":
		return
	if practice:
		_clear()
		return
	if is_host:
		_bye.rpc("host-left")
	elif _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_ask_leave.rpc_id(1)
	var old := _peer
	var wires := _wires
	_clear()
	AppLink.ask("/room/leave")
	await get_tree().create_timer(0.3).timeout      # the goodbye needs a moment to get out
	_close(old, wires)

func _finish(reason: String) -> void:
	if state == "none":
		return
	var old := _peer
	var wires := _wires
	_clear()
	AppLink.ask("/room/leave")
	left.emit(reason)
	await get_tree().process_frame
	_close(old, wires)

func _close(old: WebRTCMultiplayerPeer, wires: Dictionary) -> void:
	for w: Wire in wires.values():
		_let_go(w)
	if old:
		if multiplayer.multiplayer_peer == old:
			multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		old.close()

func _clear() -> void:
	_run += 1
	state = "none"
	is_host = false
	me = 0
	code = ""
	_peer = null
	_wires = {}
	for d: Dictionary in [players, _ids, _names, _heard, _asks, _sent, spots, clouds, view, cast]:
		d.clear()
	logic = null
	bots = null
	practice = false
	paused = false

# ---------------------------------------------------------------- the lobby

func _new_player(n: String, seat: int, among := players) -> Dictionary:
	var color := 0
	var taken := among.values().map(func(p: Dictionary) -> int: return p.color)
	while color in taken:
		color += 1
	return {"name": n.left(20), "color": color, "symbol": color, "scarf": seat % SCARVES, "ready": false, "host": false}

func clean_settings(s: Dictionary) -> Dictionary:
	var o := {
		"players": clampi(int(s.get("players", 8)), 4, 8), "impostors": clampi(int(s.get("impostors", 2)), 1, 2),
		"bots": s.get("bots", true) == true, "storms": s.get("storms", true) == true,
		"meet": clampi(int(s.get("meet", 60)), 15, 120), "vote": clampi(int(s.get("vote", 30)), 15, 60),
		"speed": clampi(int(s.get("speed", 1)), 0, 2), "catch": clampi(int(s.get("catch", 45)), 15, 60), "jobs": clampi(int(s.get("jobs", 5)), 3, 8),
	}
	if o.players < 7:
		o.impostors = 1
	return o

func change_settings(s: Dictionary) -> void:
	if not is_host or state != "lobby":
		return
	var o := clean_settings(s)
	for n: int in players:
		o.players = maxi(o.players, n)      # nobody loses a place
	var more: bool = o.players != settings.players
	settings = o
	_tell_room()
	if more:
		AppLink.ask("/room/state", {"state": "open", "max": o.players})

func set_look(color: int, symbol: int, scarf: int) -> void:
	if is_host:
		_look(1, color, symbol, scarf)
	else:
		_ask_look.rpc_id(1, color, symbol, scarf)

func set_ready(on: bool) -> void:
	if is_host:
		players[1].ready = on
		_tell_room()
	else:
		_ask_ready.rpc_id(1, on)

func _look(n: int, color: int, symbol: int, scarf: int) -> void:
	if state != "lobby" or not players.has(n):
		return
	if color < 0 or color >= COLORS or symbol < 0 or symbol >= SYMBOLS or scarf < 0 or scarf >= SCARVES:
		return
	for o: int in players:
		if o != n and players[o].color == color:
			return      # one color for one player
	players[n].merge({"color": color, "symbol": symbol, "scarf": scarf}, true)
	_tell_room()

## The places that computer players take when the round starts.
func free_seats() -> Array:
	return range(2, int(settings.players) + 1).filter(func(n: int) -> bool: return not players.has(n)) if settings.bots else []

func _robots(who: Dictionary) -> void:
	var names := Bots.NAMES.duplicate()
	names.shuffle()
	for n: int in free_seats():
		var p := _new_player(names.pop_back(), n, who)
		p.merge({"scarf": randi() % SCARVES, "ready": true, "bot": true}, true)
		who[n] = p

## Still in this round? Computer players never leave.
func here(n: int) -> bool:
	return players.has(n) or cast.get(n, {}).get("bot", false)

## Why the host cannot start, or "".
func start_problem() -> String:
	if players.size() + free_seats().size() < MIN_PLAYERS:
		return tr("At least %d players are needed. Or turn on computer players.") % MIN_PLAYERS
	for p: Dictionary in players.values():
		if not p.ready:
			return tr("%s is not ready.") % p.name
	return ""

func start_round() -> void:
	if not is_host or state != "lobby" or start_problem() != "":
		return
	state = "playing"
	AppLink.ask("/room/state", {"state": "playing"})      # the room is closed for new players
	_begin()
	for n: int in players:
		if n != 1:
			_start.rpc_id(n, cast)
	round_started.emit()
	_pump()

func _begin(wish := {}) -> void:
	var who := players.duplicate(true)
	_robots(who)
	_new_round(who)
	logic = RoundLogic.new()
	logic.begin(who.keys(), settings, speed(), wish)
	bots = Bots.new()
	for n: int in who:
		if not players.has(n):
			bots.add(logic, n)

## A round alone with computer players: no room, no app, no internet. role: "", crew or impostor.
func practise(wanted: Dictionary, role := "") -> void:
	await leave()
	_run += 1
	state = "playing"
	practice = true
	is_host = true
	me = 1
	settings = clean_settings(wanted.merged({"bots": true}, true))
	players = {1: _new_player(AppLink.username if AppLink.username != "" else tr("You"), 1)}
	_begin({} if role == "" else {1: role})
	round_started.emit()
	_pump()

func _new_round(who: Dictionary) -> void:
	cast = who
	view = {}
	spots = {}
	clouds = {}
	_sent = {}
	_set_clock(0.0)

## Host only, after a round: the same friends, another round. New players can join again.
func back_to_lobby() -> void:
	if not is_host or state != "playing" or not logic or logic.phase != "over":
		return
	for p: Dictionary in players.values():
		p.ready = false
	logic = null
	bots = null
	state = "lobby"
	_busy_until = now() + 60.0
	AppLink.ask("/room/state", {"state": "open"})
	_lobby.rpc()
	_tell_room()
	round_ended.emit()

func name_of(n: int) -> String:
	return str(cast.get(n, players.get(n, {})).get("name", "?"))

func _tell_room() -> void:
	if is_host:
		if not practice and (state == "lobby" or state == "playing"):
			_room.rpc(players, settings, code)
		room_changed.emit()

# ---------------------------------------------------------------- the round

## The time of the round, as the host counts it.
func clock() -> float:
	return _clock + now() - _clock_at

func _set_clock(t: float) -> void:
	_clock = t
	_clock_at = now()

## Something I want to do. The host decides; the answer comes back as a new view or as "refused".
func do(what: String, arg := 0) -> void:
	if state != "playing":
		return
	asked.emit(what, arg)
	if not is_host:
		_ask_do.rpc_id(1, what, arg)
	elif logic:
		var why := logic.act(1, what, arg)
		_pump()
		if why != "":
			refused.emit(why)

## Host: tells each player only what changed for that player.
func _pump() -> void:
	if not logic:
		return
	for n: int in logic.people.keys():
		if not players.has(n):
			continue                # a computer player looks for itself, see Bots
		var v := logic.view(n)
		if _sent.get(n) == v:
			continue
		_sent[n] = v
		if n == 1:
			view = v
			view_changed.emit()
		else:
			_view.rpc_id(n, v)
		if not logic:
			return
	for n: int in logic.places:
		if n == 1:
			my_pos = logic.places[n]
		elif players.has(n):
			_place.rpc_id(n, logic.places[n])
	logic.places.clear()

func _take(a: PackedFloat32Array) -> void:
	var d := RoundLogic.read(a)
	_set_clock(d.t)
	height = d.height
	spots = d.spots
	clouds = d.clouds

# ---------------------------------------------------------------- moving

func speed() -> float:
	return SPEEDS[int(settings.speed)]

func _process(delta: float) -> void:
	if state != "lobby" and state != "playing":
		return
	if practice and paused:
		_clock_at = now()
		return
	_beat += delta
	if _beat > 1.0 and not practice:
		_beat = 0.0
		if is_host:
			_alive.rpc()
			for n: int in _heard.keys():
				if n != 1 and now() - _heard[n] > SILENCE:
					_drop(n)
					_forget(n)
					_tell_room()
			for n: int in _wires.keys():      # an offer that never became a connection
				if not players.has(n) and now() - _wires[n].born > CONNECT_TIME + 5.0:
					_drop(n)
					_forget(n)
		else:
			_alive.rpc_id(1)
			if now() - float(_heard.get(1, now())) > SILENCE:
				_finish("host-left")
				return
	if state != "playing":
		return
	if is_host and logic:
		logic.tick(delta)
		_robot_time += delta
		if _robot_time >= SEND:
			bots.tick(logic, _robot_time)
			_robot_time = 0.0
		_look_at += delta
		if _look_at > 0.1:
			_look_at = 0.0
			_pump()
	_tick += delta
	if _tick < SEND:
		return
	_tick = fmod(_tick, SEND)
	if not is_host:
		_ask_move.rpc_id(1, my_pos, my_yaw, my_moving)
	elif logic:
		if not logic.move(1, my_pos, my_yaw, my_moving, now()):
			corrected += 1
			my_pos = logic.people[1].pos
		for n: int in logic.people:
			if n != 1 and players.has(n):
				_snap.rpc_id(n, logic.seen(n))
		_take(logic.seen(1))

# ---------------------------------------------------------------- messages: guest -> host (the host checks each one)

func _from() -> int:
	var n := multiplayer.get_remote_sender_id()
	if not is_host or not players.has(n):
		return 0
	_heard[n] = now()
	return n

@rpc("any_peer", "call_remote", "reliable")
func _ask_look(color: int, symbol: int, scarf: int) -> void:
	var n := _from()
	if n:
		_look(n, color, symbol, scarf)

@rpc("any_peer", "call_remote", "reliable")
func _ask_ready(on: bool) -> void:
	var n := _from()
	if n and state == "lobby":
		players[n].ready = on
		_tell_room()

@rpc("any_peer", "call_remote", "reliable")
func _ask_leave() -> void:
	var n := _from()
	if n:
		_drop(n)
		_forget(n)
		_tell_room()

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ask_move(pos: Vector2, yaw: float, moving: bool) -> void:
	var n := _from()
	if n and logic and not logic.move(n, pos, yaw, moving, now()):
		_put_back.rpc_id(n, logic.people[n].pos)

@rpc("any_peer", "call_remote", "reliable")
func _ask_do(what: String, arg: int) -> void:
	var n := _from()
	if n == 0 or not logic:
		return
	var a: Array = _asks.get(n, [0.0, 0.0])      # about ten wishes in a second are enough
	a[0] = maxf(0.0, a[0] - (now() - a[1]) * 10.0) + 1.0
	a[1] = now()
	_asks[n] = a
	if a[0] > 20.0:
		return
	var why := logic.act(n, what, arg)
	_pump()
	if why != "" and players.has(n):
		_no.rpc_id(n, why)

# ---------------------------------------------------------------- messages: host -> guests (only the host can send these)

@rpc("any_peer", "call_remote", "unreliable")
func _alive() -> void:
	var n := multiplayer.get_remote_sender_id()
	if is_host and not players.has(n):
		return
	_heard[n] = now()

@rpc("authority", "call_remote", "reliable")
func _room(p: Dictionary, s: Dictionary, number: String) -> void:
	if state == "joining":
		state = "lobby"
	players = p
	settings = clean_settings(s)
	code = number
	room_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _start(who: Dictionary) -> void:
	state = "playing"
	_new_round(who)
	round_started.emit()

@rpc("authority", "call_remote", "reliable")
func _view(v: Dictionary) -> void:
	if state == "playing":
		view = v
		view_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _no(why: String) -> void:
	refused.emit(why)

@rpc("authority", "call_remote", "reliable")
func _place(at: Vector2) -> void:
	my_pos = at

@rpc("authority", "call_remote", "reliable")
func _lobby() -> void:
	if state == "playing":
		state = "lobby"
		round_ended.emit()

@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(a: PackedFloat32Array) -> void:
	_heard[1] = now()
	if state == "playing" and a.size() >= 2:
		_take(a)

@rpc("authority", "call_remote", "reliable")
func _put_back(pos: Vector2) -> void:
	corrected += 1
	my_pos = pos

@rpc("authority", "call_remote", "reliable")
func _bye(reason: String) -> void:
	_finish(reason)

# ---------------------------------------------------------------- how often does a connection work? (only on this computer)

const NOTES := "user://connections.cfg"

func _note(worked: bool, seconds: float) -> void:
	var f := ConfigFile.new()
	f.load(NOTES)
	var key := "worked" if worked else "failed"
	f.set_value("count", key, int(f.get_value("count", key, 0)) + 1)
	f.set_value("last", "seconds", snappedf(seconds, 0.1))
	f.save(NOTES)

func notes() -> Dictionary:
	var f := ConfigFile.new()
	f.load(NOTES)
	return {"worked": int(f.get_value("count", "worked", 0)), "failed": int(f.get_value("count", "failed", 0)), "seconds": float(f.get_value("last", "seconds", 0.0))}
