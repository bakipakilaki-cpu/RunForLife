extends Node
## Plays by itself, without a window. Started by App/scripts/test-rooms.js:  -- --test=host --players=8

var main: Node
var _arg := {}
var _bad: Array[String] = []
var _reason := ""

func _ready() -> void:
	Engine.max_fps = 60
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		_arg[kv[0]] = kv[1] if kv.size() > 1 else ""
	Net.left.connect(func(r: String) -> void: _reason = r)
	var at := func(what: String) -> void: print("      %.1f %s" % [Time.get_unix_time_from_system() - 1.79e9, what])      # when things came
	Net.left.connect(func(r: String) -> void: at.call("left: " + r))
	Net.round_started.connect(at.bind("round starts"))
	Net.round_ended.connect(at.bind("back in the lobby"))
	call(str(_arg.test).replace("-", "_"))

func check(what: String, good: bool) -> void:
	if not good:
		_bad.append(what)

func done(text: String) -> void:
	print("RESULT %s: %s%s" % ["OK" if _bad.is_empty() else "FAILED", text, "" if _bad.is_empty() else " | " + ", ".join(_bad)])
	main.quit(0 if _bad.is_empty() else 1)

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func until(test: Callable, most: float) -> bool:
	var end: float = Net.now() + most
	while Net.now() < end:
		if test.call():
			return true
		await get_tree().process_frame
	return false

# ---------------------------------------------------------------- playing a whole round

var _robot: Robot
var _clicks := false                # does the small jobs with their real buttons
var _steps := {}
var _views := 0
var _leaks := {}

func _physics_process(dt: float) -> void:
	if not _robot or not main.round_scene or Net.view.is_empty():
		return
	_robot.think(dt, Net.clock(), Net.my_pos, Net.view, Net.spots, Net.clouds)
	main.round_scene.steer = _robot.way
	if main.round_scene.job:
		solve(main.round_scene.job, dt)

func play() -> void:
	_robot = Robot.new()
	_robot.me = Net.me
	_robot.walk = Net.speed()
	_clicks = Net.me % 2 == 0
	_robot.act = func(what: String, arg: int) -> void:
		if _clicks and what == "job" and main.round_scene:
			main.round_scene.open_job(arg)
		elif not (_clicks and what == "job_done"):
			Net.do(what, arg)
	if not Net.view_changed.is_connected(_watch):
		Net.view_changed.connect(_watch)

## Everything this game is told is looked at: would a changed game learn a role?
func _watch() -> void:
	_views += 1
	var v: Dictionary = Net.view
	if v.role == "crew" and v.phase != "over":
		for k: String in ["mates", "catch_at", "break_at", "face", "face_of", "caught", "over"]:
			if v.has(k):
				_leaks[k] = true
		if (not v.has("meeting") or v.meeting.result.is_empty()) and JSON.stringify(v).contains("impostor"):
			_leaks["a role"] = true
	if v.phase == "talk" and not (main.screen and main.screen.get_script().resource_path.ends_with("meeting.gd")):
		_leaks["(no meeting screen)"] = true

## Presses the buttons of a small job like a person who knows how.
func solve(j: Job, dt: float) -> void:
	_steps[j] = float(_steps.get(j, 0.0)) - dt
	var r := {"dir": 0.0, "press": false, "held": false, "step": Vector2i.ZERO}
	var tap: bool = _steps[j] <= 0.0
	if tap:
		_steps[j] = 0.3
	match j.kind:
		"valves":
			if j.count < 4 and tap:
				if j.sel == j.order.find(j.count): r.press = true
				else: r.step.x = 1
		"cable":
			if j.count < 4 and tap:
				if j.sel == j.order.find(j.count): r.press = true
				else: r.step.y = 1
		"sail": r.press = absf(j.x - 0.5) < 0.05
		"feed": r.held = j.x < 0.75
		"lift": r.dir = clampf((0.5 - j.x) * 8.0 - j.wind * 0.6, -1.0, 1.0)
		"lamp":
			if tap:
				if j.sel in j.dirty: r.press = true
				elif j.sel % 4 == 3: r.step = Vector2i(1, 1)
				else: r.step.x = 1
		"boxes":
			if tap: r.step.x = 1 if j.last <= 0 else -1
		"radio": r.dir = clampf((j.target - j.x) * 20.0, -1.0, 1.0)
		"engine", "bridge": r.held = true
	j.robot = r

## Every small job, eight times each, all at once: can it be done, and how long does it take?
func jobs() -> void:
	var open := {}
	var worst := {}
	var began: float = Net.now()
	for k: String in Harbor.JOBS + ["engine", "bridge"]:
		for i in 8:
			var j := Job.new()
			j.kind = k
			j.least = RoundLogic.LEAST.get(k, RoundLogic.LEAST_JOB)
			j.size = Vector2(1920, 1080)
			j.finished.connect(func() -> void:
				worst[k] = "%.1f s" % (Net.now() - began)
				open.erase(j)
				j.queue_free())
			main._stage.add_child(j)
			open[j] = k
	while not open.is_empty() and Net.now() - began < 30.0:
		for j: Job in open.keys():
			solve(j, get_process_delta_time())
		await get_tree().process_frame
	check("cannot be done: " + str(open.values()), open.is_empty())
	done(str(worst))

## Two whole rounds, one as Crew and one as the Impostor: is everything counted once? App/scripts/test-trophies.js starts
## this with an empty home folder and then reads the file like the app does.
func record() -> void:
	if not OS.get_user_data_dir().contains("pbs-trophies-"):
		done("only with the empty home folder of test-trophies.js")
		return
	var before := JSON.stringify(Record.data)
	for role: String in ["crew", "impostor"]:
		var g := RoundLogic.new()
		var who := range(1, 9)
		g.begin(who, Net.NORMAL.duplicate(), 5.2)
		for n: int in who:
			g.people[n].role = "crew"
		g.people[1 if role == "impostor" else 8].role = "impostor"
		Net.me = 1
		Net.cast = {}
		for n: int in who:
			Net.cast[n] = {"name": "P%d" % n}
		Record._new_round()
		var me: Dictionary = g.people[1]
		var see := func() -> void:
			Net.view = g.view(1)
			Net._set_clock(g.t)
			Record._look()
		var act := func(what: String, arg: int) -> String:
			Net.asked.emit(what, arg)
			var why: String = g.act(1, what, arg)
			see.call()
			see.call()               # the same news twice must not count twice
			return why
		var work := func(s: int) -> String:
			me.pos = Harbor.STATIONS[s][2]
			act.call("job", s)
			g.t += 6.0
			return act.call("job_done", s)
		see.call()
		g.tick(5.1)
		g.t = 100.0
		see.call()
		if role == "crew":
			for i in 8:              # each kind once
				g.height = 500.0
				var s: int = range(Harbor.FIRST_LEVER - 1).filter(func(x: int) -> bool: return Harbor.STATIONS[x][0] == Harbor.JOBS[i])[0]
				me.jobs = [{"s": s, "done": false}, {"s": 12, "done": false}]
				check("job " + Harbor.JOBS[i], work.call(s) == "")
			g.engine_off = true
			check("engine", work.call(12) == "")
			g.bridge = 0
			g.bridge_end = g.t + 30.0
			check("bridge", work.call(Harbor.FIRST_LEVER) == "")
			me.pos = Harbor.RIDES[0][1]
			check("ride", act.call("ride", 0) == "")
			g.tick(7.0)
			see.call()
			g.people[7].alive = false
			g.people[7].out = "caught"
			g.clouds[7] = me.pos
			check("find", act.call("find", 0) == "")
			g.tick(60.1)
			see.call()
			for n: int in g.alive():
				if n != 1:
					g.act(n, "vote", 8)
			check("vote", act.call("vote", 8) == "")
			g.tick(0.1)
			see.call()
			g.tick(8.0)
			see.call()
		else:
			g.people[2].pos = Vector2(1, 1)
			me.pos = Vector2(1, 2)
			check("catch", act.call("catch", 2) == "")
			check("a second catch is too early", act.call("catch", 3) != "")
			check("face", act.call("face", 2) == "")
			g.bell_at = 0.0
			check("bell", act.call("bell", 0) == "")
			g._finish("impostor", "storm")
			see.call()
			see.call()
	check("before: empty", before == JSON.stringify(Record.EMPTY))
	var want := {"rounds": 2, "wins_crew": 1, "wins_impostor": 1, "survived": 2, "full_rounds": 2, "jobs": 8, "ghost_jobs": 0, "engines": 1, "bridges": 1,
		"found": 1, "bells": 1, "right_votes": 1, "caught": 1, "faces": 1, "winds": 0, "rides": 1}
	for k: String in want:
		check("%s is %s, not %s" % [k, Record.data[k], want[k]], Record.data[k] == want[k])
	check("all kinds of jobs", Record.data.job_kinds.size() == 8)
	# as a ghost: a job and the wind
	var g := RoundLogic.new()
	g.begin(range(1, 5), Net.NORMAL.duplicate(), 5.2)
	for n in range(1, 5):
		g.people[n].role = "crew"
	g.people[4].role = "impostor"
	g.people[1].alive = false
	g.people[1].out = "caught"
	g.tick(5.1)
	Record._new_round()
	var look := func() -> void:
		Net.view = g.view(1)
		Record._look()
	look.call()
	var s: int = g.people[1].jobs[0].s
	g.people[1].pos = Harbor.STATIONS[s][2]
	g.act(1, "job", s)
	look.call()
	g.t += 6.0
	g.act(1, "job_done", s)
	look.call()
	g.people[1].pos = g.crates[0] - Vector2(0.6, 0)
	if g.act(1, "wind", 0) != "":
		g.people[1].pos = g.crates[0] + Vector2(0.6, 0)
		g.act(1, "wind", 0)
	look.call()
	check("a ghost's job and wind", Record.data.ghost_jobs == 1 and Record.data.winds == 1 and Record.data.jobs == 9)
	var now := JSON.stringify(Record.EMPTY.merged(Record.data, true))
	Record.read()
	check("the file brings it all back", Record.data.jobs == 9 and Record.data.rounds == 2 and Record.data.job_kinds.size() == 8 and now.length() > 50)
	done("two rounds and a ghost")

## Practice, without the app and without internet: a whole round, faster than in real life. I only stand there.
## --role=crew or --role=impostor; without it the role is a surprise.
func practice() -> void:
	main.menu()
	await wait(0.2)
	var text := []
	for role: String in [str(_arg.get("role", ""))]:
		main.practise()
		await wait(0.2)
		check("the practice screen", main.screen != null and main.screen.get_script().resource_path.ends_with("practice.gd"))
		Net.practise(main.screen.rules(), role)
		await wait(0.5)
		check("the round is there", Net.practice and main.round_scene != null and Net.cast.size() == 8 and Net.bots.team.size() == 7)
		check("my role", role == "" or Net.view.role == role)
		check("computer players have the sign", Net.cast.values().filter(func(p: Dictionary) -> bool: return p.get("bot", false)).size() == 7)
		check("eight colors", Net.cast.values().map(func(p: Dictionary) -> int: return p.color).reduce(func(a: int, c: int) -> int: return a | (1 << c), 0) == 255)
		await until(func() -> bool: return Net.view.phase == "play", 8)
		main.pause(true)
		await wait(0.2)
		var t: float = Net.logic.t
		await wait(0.6)
		check("the pause stops time", Net.logic.t == t and absf(Net.clock() - t) < 0.2)
		main.pause(false)
		Engine.time_scale = 12.0
		check("the round ends", await until(func() -> bool: return Net.view.get("phase") == "over", 95))
		Engine.time_scale = 1.0
		await wait(0.2)
		check("the end screen", main.screen != null and main.screen.get_script().resource_path.ends_with("over.gd"))
		check("robots are never put back", Net.bots.refused == 0)
		text.append("%s after %.1f min" % [Net.view.over.winner, Net.logic.t / 60.0])
	check("nothing counted for trophies", JSON.stringify(Record.data) == JSON.stringify(Record.EMPTY))
	await Net.leave()
	main.menu()
	check("back in the menu", Net.state == "none" and not Net.practice and Net.bots == null)
	done(", ".join(text))

func host() -> void:
	var count := int(_arg.players)
	check("app", await AppLink.check() == "")
	check("make a room", await Net.make_room({"players": 8, "speed": 2, "meet": 15, "vote": 15, "jobs": 3, "catch": 15}) == "")
	main.lobby()
	print("ROOM " + Net.code)
	check("everybody came", await until(func() -> bool: return Net.players.size() == count, 90))
	check("cannot start before all are ready", Net.start_problem() != "")
	Net.set_ready(true)
	check("everybody ready", await until(func() -> bool: return Net.start_problem() == "", 30))
	Net.start_round()
	var robots: int = 8 - count      # computer players take the empty places
	check("computer players fill the room", Net.cast.size() == 8 and Net.bots.team.size() == robots)
	Net.logic.lift *= 5.0            # a short round for a test
	print("PLAYING")
	if int(_arg.get("leavers", "0")) > 0:      # the host is the Impostor, so the round goes on when others leave
		Net.logic.lift /= 5.0
		for p: Dictionary in Net.logic.people.values():
			p.role = "crew"
		Net.logic.people[1].role = "impostor"
		Net.logic.people[1].catch_at = 60.0
		_call_meeting()
	play()
	await wait(8)
	main.pause(true)
	check("the pause menu does not stop the round", not get_tree().paused and Net.logic.phase in ["play", "talk", "vote"])
	await wait(0.5)
	main.pause(false)
	var ended: bool = await until(func() -> bool: return Net.logic and Net.logic.phase == "over", float(_arg.get("most", "150")))
	print("PLAYED")
	check("the round ends", ended)
	await until(func() -> bool: return Net.view.get("phase") == "over", 1)      # my own view comes 10 times a second
	await get_tree().process_frame
	if not ended:
		print("STUCK %s %.0f m %.0f s" % [Net.logic.phase, Net.logic.height, Net.logic.t])
	check("the end screen", main.screen != null and main.screen.get_script().resource_path.ends_with("over.gd"))
	check("nobody lost", Net.players.size() == count - int(_arg.get("leavers", "0")))
	check("computer players walk honestly", Net.bots.refused == 0)
	var text := "%d computer players, %s wins (%s) after %.0f s" % [robots, Net.logic.over.get("winner"), Net.logic.over.get("why"), Net.logic.t]
	_robot = null
	await wait(2)
	Net.back_to_lobby()
	check("back in the lobby", Net.state == "lobby" and main.round_scene == null)
	Net.set_ready(true)
	check("another round can start", await until(func() -> bool: return Net.players.size() > 1 and Net.start_problem() == "", 20))
	Net.start_round()
	await wait(14)                   # on bad internet the start can come seconds late
	check("the second round runs", Net.logic.phase == "play")
	await Net.leave()
	main.menu()
	await wait(1)
	done(text)

func join() -> void:
	var began: float = Net.now()
	main.join(str(_arg.code))
	check("joined", await until(func() -> bool: return Net.state == "lobby", 40))
	var took: float = Net.now() - began
	if Net.state != "lobby":
		done("no connection")
		return
	var seat: int = Net.me
	await wait(0.8)
	check("lobby on screen", main.screen.get_script().resource_path.ends_with("lobby.gd"))
	Net.set_look(0, 3, 2)      # the host's color: refused
	await wait(1.0)
	check("a taken color is refused", Net.players[Net.me].color != 0)
	Net.set_look(Net.players[Net.me].color, 3, 2)
	check("my look changes", await until(func() -> bool: return Net.players[Net.me].symbol == 3, 5))
	Net.set_ready(true)
	check("the round starts", await until(func() -> bool: return Net.state == "playing" and not Net.view.is_empty(), 90))
	_watch()
	check("the host's round is not here", Net.logic == null and Net.bots == null)
	check("I see who is a computer player", Net.cast.size() == 8 and Net.cast.values().filter(func(p: Dictionary) -> bool: return p.get("bot", false)).size() == 8 - int(_arg.get("players", "8")))
	play()
	if str(_arg.get("leave", "")) != "":      # leaves in the middle: play, talk or vote
		var when := str(_arg.leave)
		if await until(func() -> bool: return Net.view.get("phase") in [when, "over"], 100):
			await wait(9.0 if when == "play" else 2.0)
		if _arg.has("rudely"):
			OS.kill(OS.get_process_id())
		await Net.leave()
		main.menu()
		done("left during %s" % when)
		return
	if seat == 2:
		await cheat()
	var over: bool = await until(func() -> bool: return Net.view.get("phase") == "over", float(_arg.get("most", "150")) + 20.0)
	check("I see the end", over and main.screen.get_script().resource_path.ends_with("over.gd"))
	var secrets := ", ".join(_leaks.keys())
	check("told nothing secret (%s)" % secrets, _leaks.is_empty())
	var back := Net.corrected
	_robot = null
	check("back in the lobby with the host", await until(func() -> bool: return Net.state == "lobby" and main.round_scene == null, 20))
	Net.set_ready(true)
	check("the second round starts", await until(func() -> bool: return Net.state == "playing", 30))
	check("the host leaves: a clear message", await until(func() -> bool: return _reason == "host-left", 30))
	await wait(0.3)
	check("back in the menu", Net.state == "none" and main.round_scene == null and main._box != null)
	done("place %d connected in %.1f s, put back %d times, %d messages about the round" % [seat, took, back, _views])

## So that players can leave during the talk and the vote, and somebody leaves in the middle of a job before.
func _call_meeting() -> void:
	await wait(18)
	var seen := []
	if Net.logic and Net.logic.phase == "play":
		Net.logic._meet(1, 0, "Town Square")
	while Net.logic and Net.logic.phase != "over" and Net.logic.t < 75.0:
		if seen.is_empty() or seen[-1] != "%s %d" % [Net.logic.phase, Net.players.size()]:
			seen.append("%s %d" % [Net.logic.phase, Net.players.size()])
		await get_tree().process_frame
	print("      phase and players: ", ", ".join(seen))
	if Net.logic:
		Net.logic.height = minf(Net.logic.height, 8.0)       # enough: let the town fall, whoever still works
		Net.logic.lift = 0.0

## A changed game: jumps, catches from far, votes twice. The host must refuse it all.
func cheat() -> void:
	await until(func() -> bool: return Net.view.get("phase") == "play", 20)
	await wait(1.0)
	_robot = null
	main.round_scene.steer = Vector2.ZERO
	var was: Vector2 = Net.my_pos
	Net.corrected = 0
	Net.my_pos = Vector2(45, 5)
	await wait(1.5)
	if Net.view.phase == "play":
		check("a jump is refused", Net.corrected > 0 and Net.my_pos.distance_to(was) < 5.0)
		Net.my_pos = Vector2(20, 20)
		await wait(1.5)
		check("standing in the sky is refused", Net.view.phase != "play" or not Net.view.alive or Harbor.can_stand(Net.my_pos))
	var said := []
	var hear := func(why: String) -> void: said.append(why)
	Net.refused.connect(hear)
	for n: int in Net.cast:
		Net.do("catch", n)
	Net.do("job_done", 0)
	Net.do("vote", 1)
	await wait(1.5)
	check("catching from far, a job from far and an early vote are refused (%s)" % str(said), said.size() == Net.cast.size() + 2 or Net.view.phase != "play")
	Net.refused.disconnect(hear)
	Net.corrected = 0
	play()

func host_dies() -> void:
	check("make a room", await Net.make_room({"players": 4}) == "")
	print("ROOM " + Net.code)
	await until(func() -> bool: return Net.players.size() == 2, 60)
	Net.set_ready(true)
	await until(func() -> bool: return Net.start_problem() == "", 20)
	Net.start_round()
	await wait(3)
	OS.kill(OS.get_process_id())

func host_dies_guest() -> void:
	main.join(str(_arg.code))
	check("joined", await until(func() -> bool: return Net.state == "lobby", 40))
	Net.set_ready(true)
	check("the round starts", await until(func() -> bool: return Net.state == "playing", 30))
	var began: float = Net.now()
	check("message", await until(func() -> bool: return _reason == "host-left", 40))
	done("noticed %.0f s after the start" % (Net.now() - began))

## The host makes the room bigger, removes one player, sees another one disappear, and closes the game with the room open.
func host_odd() -> void:
	check("make a room", await Net.make_room({"players": 4}) == "")
	main.lobby()
	print("ROOM " + Net.code)
	check("two friends came", await until(func() -> bool: return Net.players.size() == 3, 40))
	var s: Dictionary = Net.settings.duplicate()
	s.players = 6
	Net.change_settings(s)
	await wait(1.5)
	print("MAX CHANGED")
	for n: int in Net.players.keys():
		if Net.players[n].name == str(_arg.remove):
			Net.remove_player(n)
	check("removed one, the other closed the game", await until(func() -> bool: return Net.players.size() == 1, 25))
	await wait(1)
	check("the room is still open", Net.state == "lobby")
	done("closing the game with an open room")

func odd_removed() -> void:
	main.join(str(_arg.code))
	check("joined", await until(func() -> bool: return Net.state == "lobby", 30))
	check("told that the host removed me", await until(func() -> bool: return _reason == "removed", 30))
	await wait(0.5)
	check("message on screen", main._box != null and Net.state == "none")
	var r: Dictionary = await Net.join_room(str(_arg.code))
	check("cannot come back (%s)" % str(r), r.get("error") == "removed")
	done("removed")

func odd_quits() -> void:
	main.join(str(_arg.code))
	check("joined", await until(func() -> bool: return Net.state == "lobby", 30))
	await wait(4)
	done("closing the game while connected")

## A room whose host never answers: a friendly message, no endless loading, and the game still closes.
func nobody() -> void:
	var began: float = Net.now()
	main.join(str(_arg.code))
	check("gives up", await until(func() -> bool: return Net.state == "none" and not main.screen._busy, 40))
	check("says so", main.screen._note.text.begins_with(main.problem_text("connect")))
	done("gave up after %.0f s" % (Net.now() - began))

## Does a free server on the internet tell this computer its own address? Prints no address.
func stun() -> void:
	Net._peer = WebRTCMultiplayerPeer.new()
	Net._peer.create_client(2)
	multiplayer.multiplayer_peer = Net._peer
	var began: float = Net.now()
	var w: Variant = Net._new_wire(1)
	w.pc.create_offer()
	await Net._gathered(w)
	var kinds := {}
	for x: Dictionary in w.ice:
		var k: String = str(x.c).get_slice(" typ ", 1).get_slice(" ", 0)
		kinds[k] = int(kinds.get(k, 0)) + 1
	check("an address seen from outside", kinds.has("srflx"))
	done("%s in %.1f s, message %d letters" % [kinds, Net.now() - began, JSON.stringify([w.sdp, Net._best(w.ice)]).length()])

## Opens every screen and looks for text that does not fit or lies outside the picture.
func screens() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	if _arg.has("big"):
		main.big_text(true)
	await wait(0.2)
	Net.state = "lobby"
	Net.is_host = true
	Net.me = 1
	Net.code = "482915"
	for n in range(1, 6):
		Net.players[n] = {"name": ["Mila", "Vuk", "Teo", "Aleksandar_Veliki99", "Luka"][n - 1], "color": n - 1, "symbol": n - 1, "scarf": n % 6, "ready": n != 4, "host": n == 1}
	for s: Array in [["menu", main.menu], ["settings", main.settings], ["keys", main.keys], ["help", func() -> void: main.help(); _fit("help", main._box); main.close_message()], ["setup", main.setup], ["join", main.join], ["practice", main.practise], ["lobby", main.lobby]]:
		(s[1] as Callable).call()
		await wait(0.2)
		_fit(s[0], main.screen)
	main.message(main.problem_text("version"), [], "Head")
	await wait(0.2)
	_fit("message", main._box)
	main.close_message()
	Net.settings = Net.NORMAL.duplicate()
	for n in range(6, 9):
		Net.players[n] = {"name": "Player_%d_long_name" % n, "color": n - 1, "symbol": n - 1, "scarf": n % 6, "ready": true, "host": false, "bot": n > 6}
	Net.state = "playing"
	Net._new_round(Net.players.duplicate(true))
	var g := RoundLogic.new()
	g.begin(Net.players.keys(), Net.NORMAL.merged({"impostors": 2, "jobs": 8}, true), 5.2)
	var bad: int = g.alive("impostor")[0]
	var show := func(what: String) -> void:
		Net.me = bad
		Net.view = g.view(bad)
		Net._take(g.seen(bad))
		Net.my_pos = g.people[bad].pos
		Net.view_changed.emit()
		await wait(0.25)
		_fit(what, main.hud)
		if main.screen:
			_fit(what, main.screen)
	Net.me = bad
	main._on_round()
	await show.call("role")
	g.tick(5.1)
	g.t = 100.0
	var crew: Array = g.alive("crew")
	g.people[bad].pos = Vector2(1, 1)
	g.people[crew[0]].pos = Vector2(1, 2)
	g.people[crew[1]].pos = Vector2(2, 2)
	await show.call("play")
	check("the bell and the catch are offered", main.round_scene.offers().size() == 2)
	g.act(bad, "catch", crew[0])
	g.act(bad, "break", 2)
	g.storm_end = g.t + 9
	await show.call("broken")
	check("the closed bridge stands there", main.round_scene._gate != null and main.round_scene._clouds.size() == 1)
	main.hud.powers(true)
	await wait(0.2)
	_fit("powers", main.hud)
	main.pause(true)
	await wait(0.2)
	_fit("pause", main.screen)
	main.pause(false)
	for k: String in Job.TITLES:
		main.round_scene.open_job(range(Harbor.STATIONS.size()).filter(func(x: int) -> bool: return Harbor.STATIONS[x][0] == k)[0])
		await wait(0.1)
		_fit("job " + k, main.round_scene.job)
		main.round_scene.close_job(false)
	g.act(crew[1], "find", 0)
	g.act(crew[1], "say", 20 + bad)
	await show.call("talk")
	check("the meeting is open", main.screen != null and main.screen._log.text.contains(tr("I think it is %s.").get_slice("%s", 0)))
	main.screen._choose(crew[1])
	await show.call("chosen")
	g.tick(60.1)
	await show.call("vote")
	for n: int in g.alive():
		g.act(n, "vote", crew[1])
	g.tick(0.1)
	await show.call("result")
	g._finish("impostor", "few")
	await show.call("over")
	check("the end is open", main.screen.get_script().resource_path.ends_with("over.gd"))
	done("all screens")

## Own keys, the language and the sounds. All with real key presses, in a practice round.
func options() -> void:
	var press := func(k: Key, down := true) -> void:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.05)
	var tap := func(k: Key) -> void:
		await press.call(k)
		await press.call(k, false)
	var button := func(b: JoyButton) -> void:
		for down: bool in [true, false]:
			var e := InputEventJoypadButton.new()
			e.button_index = b
			e.pressed = down
			Input.parse_input_event(e)
			await wait(0.05)
	var does := func(k: Key, a: String) -> bool:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.pressed = true
		return e.is_action(a)
	main.keys()
	await wait(0.2)
	var s: Control = main.screen
	var ask := func(a: String, k: Key) -> void:      # like a player: choose the row, wait a moment, press the key
		s._ask(a, false)
		await wait(0.2)
		await tap.call(k)
	await ask.call("use", KEY_T)
	check("T does jobs now, E does not", does.call(KEY_T, "use") and not does.call(KEY_E, "use") and s._rows.use[0].text == "T")
	await ask.call("use", KEY_W)
	check("two actions change places", does.call(KEY_W, "use") and does.call(KEY_T, "go_forward") and does.call(KEY_UP, "go_forward") and not does.call(KEY_W, "go_forward"))
	await ask.call("catch", KEY_UP)
	check("an arrow can get another job", does.call(KEY_UP, "catch") and not does.call(KEY_UP, "go_forward"))
	await ask.call("find", KEY_ESCAPE)
	check("Esc leaves it and stays in the screen", does.call(KEY_R, "find") and s._wait == "" and main.screen == s)
	s._ask("use", true)
	await wait(0.2)
	await button.call(JOY_BUTTON_Y)
	check("controller buttons change places", Keys.button.use == JOY_BUTTON_Y and Keys.button.find == JOY_BUTTON_A)
	s._ask("use", true)
	await wait(0.2)
	await button.call(JOY_BUTTON_B)
	check("B always means back", s._wait == "" and Keys.button.use == JOY_BUTTON_Y)
	s._ask("use", false)
	await wait(0.2)
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_RIGHT
	m.pressed = true
	Input.parse_input_event(m)
	await wait(0.1)
	check("a mouse button works", m.is_action("use") and s._rows.use[0].text == tr("Right mouse button"))
	for a: String in Keys.key:
		check("only one key: " + a, Keys.key.values().count(Keys.key[a]) == 1)
	Keys.reset()
	check("the usual keys are back", does.call(KEY_E, "use") and does.call(KEY_W, "go_forward") and does.call(KEY_UP, "go_forward") and not m.is_action("use") and Keys.button.use == JOY_BUTTON_A)
	Keys.key.use = KEY_E
	await ask.call("use", KEY_G)
	await ask.call("go_forward", KEY_I)

	Sound.set_volume("music", 0)
	check("music off", AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Effects")))
	Sound.set_volume("music", 6)
	Net.practise(Net.NORMAL.merged({"players": 8, "impostors": 2}, true), "crew")
	await wait(0.3)
	check("the start sounds", Sound.heard.has("reveal") and Sound.level("menu") == 0.0)
	await until(func() -> bool: return Net.view.phase == "play", 8)
	Net.bots.team.clear()            # only I am awake
	var g: RoundLogic = Net.logic
	for n: int in g.people:
		g.people[n].role = "impostor" if n > 6 else "crew"
	var hears := func(n: String, what: Callable, most := 1.5) -> void:
		Sound.heard.clear()
		what.call()
		check("one hears: " + n, await until(func() -> bool: return Sound.heard.has(n), most))
	main.round_scene._yaw = 0.0
	Net.my_pos = Vector2(0, 5)
	g.people[1].pos = Net.my_pos
	var from: Vector2 = Net.my_pos
	await press.call(KEY_W)
	await wait(0.3)
	check("the old key does not walk", Net.my_pos.distance_to(from) < 0.1)
	await press.call(KEY_W, false)
	Sound.heard.clear()
	await press.call(KEY_I)
	await wait(1.2)
	await press.call(KEY_I, false)
	check("the new key walks, with steps (%d)" % Sound.heard.count("stone"), Net.my_pos.y < from.y - 2.0 and Sound.heard.count("stone") in range(2, 6))
	Net.my_pos = Vector2(0, 1.5)
	g.people[1].pos = Net.my_pos
	g.bell_at = 0.0
	await wait(0.2)
	var offers: String = str(main.round_scene.offers())
	check("the hint shows my key: " + offers, offers.contains("G: "))
	await button.call(JOY_BUTTON_DPAD_UP)
	check("with a controller it shows the button", str(main.round_scene.offers()).contains("A: "))
	await tap.call(KEY_SHIFT)
	main.speak("sr")
	check("Serbian at once", str(main.round_scene.offers()).contains("Zvoni") and main.hud._role.text == "Ti si u posadi" and main.round_scene._signs.keys().any(func(l: Label3D) -> bool: return l.text == "Žičara"))
	main.speak("en")
	check("and English again", main.hud._role.text == "You are Crew")
	await hears.call("engine_stop", func() -> void: g.engine_off = true)
	check("the big engine is quiet", not main.round_scene.find_children("*", "AudioStreamPlayer3D", true, false).any(func(p: AudioStreamPlayer3D) -> bool: return p.playing and p.max_distance == 45.0))
	await hears.call("engine_start", func() -> void: g.engine_off = false)
	await hears.call("gate_close", func() -> void:
		g.bridge = 1
		g.bridge_end = g.t + 30.0)
	await hears.call("gate_open", func() -> void: g.bridge = -1)
	await hears.call("storm_comes", func() -> void: g.storm_end = g.t + 1.0)
	check("the storm is loud", Sound.level("storm") == 1.0)
	await hears.call("slide", func() -> void: g.crates[1] += Vector2(1, 0))
	g.people[2].pos = Vector2(2, 1.5)
	await wait(0.5)
	await hears.call("puff", func() -> void:
		g.people[2].alive = false
		g.people[2].out = "caught"
		g.clouds[2] = Vector2(2, 1.5))
	g.height = 200.0
	await hears.call("no", func() -> void: Net.do("catch", 3))
	g.bell_at = 0.0
	await wait(0.2)
	Sound.heard.clear()
	await tap.call(KEY_G)            # the new key rings the bell
	check("my key rings the bell", await until(func() -> bool: return Sound.heard.has("bell"), 2))
	var other: int = g.alive().filter(func(n: int) -> bool: return n != 1)[0]
	await hears.call("say", func() -> void: g.act(other, "say", 110))
	await hears.call("tick", func() -> void: g.phase_end = g.t + 4.0, 3.0)
	await until(func() -> bool: return Net.view.phase == "vote", 6)
	await hears.call("stamp", func() -> void: g.act(other, "vote", other))
	await hears.call("balloon", func() -> void:
		for n: int in g.alive():
			g.act(n, "vote", other))
	await until(func() -> bool: return Net.view.phase == "play", 12)
	await hears.call("caught", func() -> void:
		g.people[1].alive = false
		g.people[1].out = "caught")
	await hears.call("win", func() -> void: g._finish("crew", "height"))
	Net.leave()
	main.menu()
	await wait(0.3)
	check("music in the menu, no wind", Sound.level("menu") == 1.0 and Sound.level("wind") == 0.0 and Sound.level("storm") == 0.0)
	Keys.reset()
	done("keys, language and sounds")

func _fit(where: String, n: Node) -> void:
	for c in n.get_children():
		if c is ScrollContainer:
			continue
		if c is Label or c is Button:
			var r: Rect2 = c.get_global_rect()
			var need: Vector2 = c.get_combined_minimum_size()
			if r.position.x < -1 or r.position.y < -1 or r.end.x > 1921 or r.end.y > 1081:
				check("%s: '%s' outside %s" % [where, c.text, r], false)
			var wanted: Vector2 = c.custom_minimum_size
			if c is Button and wanted.x > 0 and (need.x > wanted.x + 1 or need.y > wanted.y + 1):
				check("%s: '%s' needs %s" % [where, c.text, need], false)
			if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF:
				var h: float = c.get_line_count() * c.get_line_height()
				var place: Vector2 = c.get_meta("place", c.size)
				for w: String in c.text.replace("\n", " ").split(" "):      # a word must not break in the middle
					var wide: float = c.get_theme_font("font").get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
					check("%s: '%s' is too wide" % [where, w], wide <= place.x)
				if h > place.y + 1 and c.get_line_count() > 1:
					check("%s: '%s' is %d lines" % [where, c.text, c.get_line_count()], false)
		_fit(where, c)
