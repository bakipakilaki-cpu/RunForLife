extends SceneTree
## Plays whole rounds without a window and without the internet, as fast as the computer can, and tries to cheat.
##   godot --headless --path . -s scripts/test/rounds.gd -- --rounds=100

const SET := {"players": 8, "impostors": 1, "bots": true, "storms": true, "meet": 60, "vote": 30, "speed": 1, "catch": 45, "jobs": 5}
var _bad := 0

func ok(what: String, good: bool, info := "") -> void:
	if not good:
		_bad += 1
	print("%s  %s%s" % ["PASS" if good else "FAIL", what, "  [%s]" % info if info != "" else ""])

func _initialize() -> void:
	var rounds := 100
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rounds="):
			rounds = int(a.get_slice("=", 1))
	places()
	cheats()
	meetings()
	leaving()
	play(rounds)
	print("RESULT %s" % ("OK" if _bad == 0 else "FAILED: %d" % _bad))
	quit(0 if _bad == 0 else 1)

func places() -> void:
	var bad := []
	for s: Array in Harbor.STATIONS:
		if not Harbor.can_stand(s[2]) or Harbor.island_at(s[2]) != s[1] or Paths.find(Vector2(0, 3), s[2]).is_empty():
			bad.append(s)
	for r: Array in Harbor.RIDES:
		for i in [1, 2]:
			if not Harbor.can_stand(r[i]):
				bad.append(r)
	for c: Vector2 in Harbor.CRATES:
		if not Harbor.can_stand(c):
			bad.append(c)
	ok("every job, ride and box stands on an island and can be reached", bad.is_empty(), str(bad))
	var cut := []
	for b in 4:
		for s in Harbor.STATIONS.size():
			if Harbor.STATIONS[s][1] == Harbor.BRIDGE_TO[b] and not Paths.find(Vector2(0, 3), Harbor.STATIONS[s][2], b).is_empty():
				cut.append(s)
	ok("a closed bridge really closes", cut.is_empty(), str(cut))
	var close := []
	for a in Harbor.STATIONS.size():
		for b in range(a + 1, Harbor.STATIONS.size()):
			if (Harbor.STATIONS[a][2] as Vector2).distance_to(Harbor.STATIONS[b][2]) < 2.6:
				close.append([a, b])
	ok("no two job places on top of each other", close.is_empty(), str(close))

func fresh(count := 6, more := {}) -> RoundLogic:
	var g := RoundLogic.new()
	var s := SET.duplicate()
	s.merge(more, true)
	g.begin(range(1, count + 1), s, 5.2)
	g.tick(5.1)
	return g

func bad_one(g: RoundLogic) -> int:
	return g.alive("impostor")[0]

func cheats() -> void:
	var g := fresh()
	var bad := bad_one(g)
	var crew := g.alive("crew")
	var a: int = crew[0]
	var b: int = crew[1]
	g.t = 100.0
	g.people[bad].pos = Vector2(0, 5)
	g.people[a].pos = Vector2(9, 0)
	ok("cannot catch from far", g.act(bad, "catch", a) == "far" and g.people[a].alive)
	g.people[a].pos = Vector2(1, 5)
	ok("Crew cannot catch", g.act(b, "catch", a) == "no" and g.people[a].alive)
	ok("cannot use the Impostor's powers as Crew", g.act(b, "break", 4) == "no" and g.act(b, "face", a) == "no" and not g.engine_off)
	ok("the Impostor catches from near", g.act(bad, "catch", a) == "" and not g.people[a].alive)
	g.people[b].pos = Vector2(0.5, 5)
	ok("cannot catch twice at once", g.act(bad, "catch", b) == "wait" and g.people[b].alive)
	ok("a ghost cannot find, ring or ride", g.act(a, "find", 0) == "ghost" and g.act(a, "bell", 0) == "ghost" and g.act(a, "ride", 0) == "ghost")
	ok("cannot vote outside a vote", g.act(b, "vote", bad) == "now")
	# jobs
	var j: Dictionary = g.people[b].jobs[0]
	var before := g.height
	ok("cannot do a job from far", g.act(b, "job", j.s) == "far" and g.act(b, "job_done", j.s) == "no")
	g.people[b].pos = Harbor.STATIONS[j.s][2]
	ok("cannot finish a job at once", g.act(b, "job", j.s) == "" and g.act(b, "job_done", j.s) == "fast" and g.height == before)
	g.t += 5.0
	ok("a finished job lifts the town", g.act(b, "job_done", j.s) == "" and g.height > before)
	before = g.height
	g.t += 5.0
	ok("the same job counts once", g.act(b, "job", j.s) == "no" and g.act(b, "job_done", j.s) == "no" and g.height == before)
	var k: Dictionary = g.people[bad].jobs[0]
	g.people[bad].pos = Harbor.STATIONS[k.s][2]
	g.act(bad, "job", k.s)
	g.t += 5.0
	ok("an Impostor's job does not lift the town", g.act(bad, "job_done", k.s) == "" and g.height == before)
	# walking
	g.people[b].pos = Vector2(3, 3)
	g.people[b].budget_at = 0.0
	g.move(b, Vector2(3, 3), 0, false, 1.0)
	ok("cannot jump", not g.move(b, Vector2(30, 0), 0, true, 1.1))
	ok("cannot stand in the sky", not g.move(b, Vector2(20, 20), 0, true, 1000.0))
	ok("broken numbers do nothing", g.move(b, Vector2(NAN, 0), 0, true, 1000.0) and g.people[b].pos == Vector2(3, 3))
	for w: String in ["catch", "job", "job_done", "break", "face", "wind", "vote", "say", "xyz"]:
		for x: int in [-1, 0, 99, 2147483647, -2147483648]:
			for n: int in g.people:
				g.act(n, w, x)
			g.act(99, w, x)
	ok("strange wishes do not break the round", g.phase == "play")
	# secrets
	var leaks := []
	g = fresh(8, {"impostors": 2})
	var bads := g.alive("impostor")
	for n: int in g.people:
		var v := g.view(n)
		if v.role == "crew":
			for w: String in ["mates", "catch_at", "break_at", "face", "face_of", "caught", "over", "roles"]:
				if v.has(w):
					leaks.append(w)
			if JSON.stringify(v).contains("impostor"):
				leaks.append("word")
		elif v.mates != bads.filter(func(o: int) -> bool: return o != n):
			leaks.append("mates")
	ok("nobody is told another player's role (two Impostors know each other)", leaks.is_empty() and bads.size() == 2, str(leaks))
	g.t = 100.0
	var c: int = g.alive("crew")[0]
	var w2: int = g.alive("crew")[1]
	g.people[bads[0]].pos = g.people[c].pos
	g.act(bads[0], "catch", c)
	g.people[w2].pos = Vector2(-50, 5)
	for n: int in g.people:
		if n != w2 and n != c:
			g.people[n].pos = Vector2(50, 5)
	var got := RoundLogic.read(g.seen(w2))
	ok("a changed game sees nobody who is far away, and no far cloud", got.spots.is_empty() and got.clouds.is_empty())
	ok("nobody is told that a player was caught", not g.view(w2).known.has(c))
	g.people[bads[0]].pos = Vector2(-48, 5)
	ok("the stolen face works", g.act(bads[0], "face", c) == "")
	got = RoundLogic.read(g.seen(w2))
	ok("and the packet names only the stolen face", got.spots.has(c) and not got.spots.has(bads[0]), str(got.spots.keys()))
	ok("a stolen face works once", g.act(bads[0], "face", c) == "used")
	g.storm_end = g.t + 20
	g.people[bads[0]].pos = Vector2(-50, 1)
	got = RoundLogic.read(g.seen(w2))
	ok("eyes glow in the storm, close up", got.spots.has(c) and got.spots[c].eyes)
	g.people[bads[0]].pos = Vector2(-50, -9)
	g.people[w2].pos = Vector2(-50, 9)
	ok("the storm hides who is not close", RoundLogic.read(g.seen(w2)).spots.is_empty())
	var ghost := RoundLogic.read(g.seen(c))
	ok("a ghost sees everybody", ghost.spots.size() == 7)
	g.people[c].pos = g.crates[0] + Vector2(1, 0)
	var was: Vector2 = g.crates[0]
	ok("ghost wind pushes one box, once", g.act(c, "wind", 0) == "" and g.crates[0] != was and Harbor.can_stand(g.crates[0]) and g.act(c, "wind", 0) == "used")

func meetings() -> void:
	var g := fresh()
	var bad := bad_one(g)
	var crew := g.alive("crew")
	g.t = 100.0
	ok("the bell calls a meeting", g.act(crew[0], "bell", 0) == "far" and _put(g, crew[0], Vector2(1, 1)) and g.act(crew[0], "bell", 0) == "" and g.phase == "talk")
	ok("no vote while we talk", g.act(crew[0], "vote", bad) == "now")
	ok("ready phrases", g.act(crew[0], "say", 20 + bad) == "" and g.view(crew[1]).meeting.talk == [[crew[0], 2, bad]])
	ok("not too many phrases", g.act(crew[0], "say", 20 + bad) == "wait")
	g.tick(60.1)
	ok("then we vote", g.phase == "vote")
	g.act(crew[0], "vote", bad)
	ok("cannot vote twice", g.act(crew[0], "vote", crew[1]) == "used" and g.votes[crew[0]] == bad)
	ok("others see who voted, not for whom", g.view(crew[1]).meeting.voted == [crew[0]] and not g.view(crew[1]).meeting.has("votes"))
	g.act(crew[1], "vote", crew[2])
	g.tick(31.0)
	ok("a tie: nobody leaves", g.phase == "result" and g.meeting.result.out == 0 and g.alive().size() == 6)
	g.tick(8.0)
	ok("the round goes on", g.phase == "play")
	ok("the bell rings once for each player", _put(g, crew[0], Vector2(1, 1)) and g.act(crew[0], "bell", 0) == "used")
	g.t += 60.0
	_put(g, crew[1], Vector2(1, 1))
	g.act(crew[1], "bell", 0)
	g.tick(60.1)
	for n: int in g.alive():
		g.act(n, "vote", bad if n != bad else crew[0])
	g.tick(0.1)
	ok("everybody voted: no waiting", g.phase == "result" and g.meeting.result.out == bad and g.meeting.result.was == "impostor")
	g.tick(8.0)
	ok("the last Impostor is voted out: the Crew wins", g.phase == "over" and g.over.winner == "crew" and g.over.why == "found")
	ok("now everybody may see the roles", g.view(crew[3]).over.roles[bad] == "impostor")
	# a ghost cannot vote
	g = fresh()
	bad = bad_one(g)
	crew = g.alive("crew")
	g.t = 100.0
	_put(g, bad, Vector2(8, 0))
	_put(g, crew[0], Vector2(8, 1))
	g.act(bad, "catch", crew[0])
	_put(g, crew[1], Vector2(8, 2))
	ok("a finder calls a meeting", g.act(crew[1], "find", 0) == "" and g.meeting.found == crew[0] and g.view(crew[2]).known == [crew[0]])
	g.tick(60.1)
	ok("a ghost cannot vote", g.act(crew[0], "vote", bad) == "ghost" and g.votes.is_empty())
	ok("nobody can vote for a ghost", g.act(crew[1], "vote", crew[0]) == "no")
	ok("the living do not hear ghosts", g.act(crew[0], "say", 120) == "" and g.view(crew[1]).meeting.talk.is_empty() and not g.view(crew[1]).meeting.has("ghosts") and g.view(crew[0]).meeting.ghosts.size() == 1)
	# the ends
	g = fresh()
	g.height = 0.2
	g.tick(1.0)
	ok("the town falls into the storm: the Impostor wins", g.phase == "over" and g.over.winner == "impostor" and g.over.why == "storm")
	g = fresh(4)
	bad = bad_one(g)
	crew = g.alive("crew")
	for i in 2:
		g.t = 200.0 * (i + 1)
		_put(g, bad, Vector2(8, 0))
		_put(g, crew[i], Vector2(8, 1))
		g.act(bad, "catch", crew[i])
	ok("as many Impostors as Crew: the Impostor wins", g.phase == "over" and g.over.why == "few")

func _put(g: RoundLogic, n: int, at: Vector2) -> bool:
	g.people[n].pos = at
	return true

func leaving() -> void:
	var g := fresh()
	var bad := bad_one(g)
	var crew := g.alive("crew")
	g.t = 100.0
	var j: Dictionary = g.people[crew[0]].jobs[0]
	_put(g, crew[0], Harbor.STATIONS[j.s][2])
	g.act(crew[0], "job", j.s)
	g.leave(crew[0])
	g.tick(0.1)
	ok("leaving during a job", g.phase == "play")
	_put(g, crew[1], Vector2(1, 1))
	g.act(crew[1], "bell", 0)
	g.leave(crew[1])
	g.tick(60.1)
	ok("the one who rang leaves: the meeting goes on", g.phase == "vote")
	g.act(crew[2], "vote", crew[3])
	g.act(bad, "vote", crew[3])
	g.act(crew[4], "vote", 0)
	g.leave(crew[3])
	ok("a vote for somebody who left can be given again", not g.votes.has(crew[2]) and g.act(crew[2], "vote", 0) == "")
	g.act(bad, "vote", 0)
	g.tick(0.1)
	ok("the vote ends without them", g.phase == "result")
	g.tick(8.0)
	g.leave(bad)
	ok("the Impostor leaves: the round ends", g.phase == "over" and g.over.why == "left")

## Whole rounds with computer players only. --kind=8x2 plays only with 8 players and 2 Impostors.
func play(rounds: int) -> void:
	var kinds: Array = [[4, 1], [5, 1], [6, 1], [7, 2], [8, 2]]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kind="):
			kinds = [Array(a.get_slice("=", 1).split("x")).map(func(x: String) -> int: return int(x))]
	var wrong := 0
	var refused := 0
	var won := 0
	var all: Array = []
	var was := Time.get_ticks_msec()
	for k: Array in kinds:
		var mine := 0
		var why := {}
		var seconds := []
		var meets := 0
		var right_votes := 0
		var wrong_votes := 0
		var n := ceili(float(rounds) / kinds.size())
		for r in n:
			var g := RoundLogic.new()
			g.begin(range(1, k[0] + 1), SET.merged({"impostors": k[1], "players": k[0]}, true), 5.2)
			var bots := Bots.new()
			for p: int in g.people:
				bots.add(g, p)
			var phase := ""
			while g.phase != "over" and g.t < 3600.0:
				g.tick(0.1)
				if g.phase != phase:
					phase = g.phase
					meets += 1 if phase == "talk" else 0
					if phase == "result" and g.meeting.result.out:
						if g.meeting.result.was == "impostor": right_votes += 1
						else: wrong_votes += 1
				bots.tick(g, 0.1)
			refused += bots.refused
			if g.phase != "over":
				wrong += 1
				continue
			var bad: int = g.alive("impostor").size()
			var good: int = g.alive("crew").size()
			var right: bool = {"found": bad == 0, "few": bad >= good, "height": g.height >= 1000.0, "storm": g.height <= 0.0}.get(g.over.why, false)
			wrong += 0 if right and (g.over.winner == "crew") == (g.over.why in ["found", "height"]) else 1
			mine += 1 if g.over.winner == "impostor" else 0
			why[g.over.why] = int(why.get(g.over.why, 0)) + 1
			seconds.append(g.t / 60.0)
		won += mine
		all.append_array(seconds)
		seconds.sort()
		print("      %d players, %d Impostor: wins %d of %d (%d%%), %s, %.1f meetings, votes right %d wrong %d, %.1f min (%.1f to %.1f)" % [k[0], k[1], mine, n, 100 * mine / n, why, float(meets) / n, right_votes, wrong_votes,
			seconds[seconds.size() / 2], seconds[0], seconds[-1]])
	all.sort()
	ok("%d whole rounds end with the right winner" % all.size(), wrong == 0, "%d wrong" % wrong)
	ok("an honest walk is never refused", refused == 0, str(refused))
	print("      all: the Impostor wins %d of %d (%d%%), middle round %.1f min, test took %.0f s" % [won, all.size(), 100 * won / all.size(), all[all.size() / 2], (Time.get_ticks_msec() - was) / 1000.0])
	if kinds.size() > 1 and rounds >= 100:
		ok("the Impostor wins 40 to 55 of 100", won * 100 >= all.size() * 40 and won * 100 <= all.size() * 55)
