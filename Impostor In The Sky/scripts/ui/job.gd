class_name Job
extends Control
## One small job. Works with the keyboard, the mouse and a controller: a direction, and one button.
## The host only checks where you stand and how long it took, see RoundLogic.

signal finished
signal closed

const TITLES := {"valves": "Turn the valves in order", "sail": "Catch the flying sail", "cable": "Fix the cable", "feed": "Feed the engine", "lift": "Steer the wind lift",
	"lamp": "Clean the lighthouse lamp", "boxes": "Tie down the boxes", "radio": "Tune the radio", "engine": "Start the engine again", "bridge": "Open the bridge"}
const HELP := {"valves": "Choose with left and right. Turn 1, 2, 3, 4 with {use} or a click.", "sail": "Press {use} or click when the sail is over the mast. Three times.",
	"cable": "Choose the same sign with up and down, then press {use} or click.", "feed": "Hold {use} or the mouse button. Let go in the green part. Three times.",
	"lift": "Keep the lift in the middle with left and right, or with the mouse.", "lamp": "Move over the dirt and press {use} or click.",
	"boxes": "Pull left, right, left, right. With the mouse, click the two sides.", "radio": "Move left and right until the sound is strong, then wait.",
	"engine": "Hold {use} or the mouse button.", "bridge": "Hold {use} or the mouse button."}
const W := 900.0
const H := 380.0

var kind := "valves"
var progress := 0.0                 # 0 to 1
var least := 4.0
var robot := {}                     # tests press the buttons with this: {dir, press, held, step}

var order: Array = []               # valves: the number on each one; cable: which sign is where
var sel := 0
var count := 0
var x := 0.5
var target := 0.5
var good := 0.0
var wind := 0.0
var dirty: Array = []
var last := 0
var pause := 0.0

var _t := 0.0
var _area := Control.new()
var _bar: ColorRect
var _click := false
var _down := false
var _mouse := Vector2.INF
var _end := false
var _beat := 0.0

func _ready() -> void:
	add_child(Kit.panel(Rect2(460, 210, 1000, 660)))
	add_child(Kit.label(tr(TITLES[kind]), 42, Kit.CREAM, Rect2(510, 228, 900, 60), HORIZONTAL_ALIGNMENT_CENTER))
	_area.position = Vector2(510, 300)
	_area.size = Vector2(W, H)
	_area.draw.connect(_paint)
	_area.gui_input.connect(_on_mouse)
	add_child(_area)
	add_child(Kit.label(Keys.say(tr(HELP[kind])), 28, Kit.WHITE, Rect2(510, 690, 900, 76), HORIZONTAL_ALIGNMENT_CENTER))
	var back := ColorRect.new()
	back.color = Kit.INK
	back.position = Vector2(560, 780)
	back.size = Vector2(800, 22)
	add_child(back)
	_bar = ColorRect.new()
	_bar.color = Kit.LAMP
	_bar.position = back.position
	_bar.size = Vector2(0, 22)
	add_child(_bar)
	add_child(Kit.label(Keys.say(tr("{stop}: stop")), 24, Kit.SOFT, Rect2(510, 812, 900, 40), HORIZONTAL_ALIGNMENT_CENTER))
	begin()

func begin() -> void:
	match kind:
		"valves": order = _mixed(4)
		"cable":
			order = _mixed(4)
			target = 0
		"lamp":
			dirty = []
			var all := range(12)
			all.shuffle()
			dirty = all.slice(0, 7)
		"radio":
			target = randf_range(0.65, 0.95) if randf() < 0.5 else randf_range(0.05, 0.35)
		"feed": x = 0.0
		"lift": wind = 0.4

func _mixed(n: int) -> Array:
	var a := range(n)
	while a == range(n):
		a.shuffle()
	return a

func _on_mouse(e: InputEvent) -> void:
	if e is InputEventMouse:
		_mouse = e.position
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_down = e.pressed
		_click = _click or e.pressed

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()

func _process(dt: float) -> void:
	_t += dt
	var i := robot
	if i.is_empty():
		var step := Vector2i.ZERO
		if Input.is_action_just_pressed("go_left"): step.x -= 1
		if Input.is_action_just_pressed("go_right"): step.x += 1
		if Input.is_action_just_pressed("go_forward"): step.y -= 1
		if Input.is_action_just_pressed("go_back"): step.y += 1
		i = {"dir": Input.get_axis("go_left", "go_right"), "press": Input.is_action_just_pressed("use") or Input.is_action_just_pressed("ui_accept") or _click,
			"held": Input.is_action_pressed("use") or Input.is_action_pressed("ui_accept") or _down, "step": step, "mouse": _mouse, "click": _click}
	_click = false
	if _t < 0.25:                   # the press that opened this
		return
	pause = maxf(0.0, pause - dt)
	if progress < 1.0:
		var was := [count, dirty.size(), x, progress]
		var press: bool = bool(i.press) and pause <= 0.0
		_run(dt, float(i.dir), press, bool(i.held), i.step, i.get("mouse", Vector2.INF), bool(i.get("click", false)))
		_sounds(dt, press, bool(i.held), was)
	elif not _end and _t >= least + 0.3:      # nobody is quicker than the host believes
		_end = true
		finished.emit()
	_mouse = Vector2.INF
	_bar.size.x = 800.0 * clampf(progress, 0.0, 1.0)
	_area.queue_redraw()

func _run(dt: float, dir: float, press: bool, held: bool, step: Vector2i, mouse: Vector2, click: bool) -> void:
	var over := mouse != Vector2.INF
	match kind:
		"valves":
			sel = posmod(sel + step.x, 4)
			if over:
				sel = clampi(int(mouse.x / (W / 4)), 0, 3)
			if press:
				if order[sel] == count:
					count += 1
				elif order[sel] > count:
					count = 0
					pause = 0.4
			progress = count / 4.0
		"sail":
			x = 0.5 + 0.48 * sin(_t * 2.3)
			if press:
				if absf(x - 0.5) < 0.09:
					count += 1
				pause = 0.45
			progress = count / 3.0
		"cable":
			sel = posmod(sel + step.y, 4)
			if over:
				sel = clampi(int(mouse.y / (H / 4)), 0, 3)
			if press:
				if order[sel] == count:
					count += 1
				pause = 0.35
			progress = count / 4.0
		"feed":
			if held and pause <= 0.0:
				x += dt * 0.65
				if x > 1.0:             # too much: this shovel is lost
					x = 0.0
					pause = 0.6
			elif x > 0.0:
				if x > 0.66 and x < 0.88:
					count += 1
				x = 0.0
				pause = 0.35
			progress = count / 3.0
		"lift":
			wind = sin(_t * 1.7) * 0.5 + sin(_t * 0.9 + 1.0) * 0.4
			var push := dir
			if over:
				push = clampf((mouse.x / W - x) * 6.0, -1.0, 1.0)
			x = clampf(x + (wind * 0.45 + push * 0.75) * dt, 0.0, 1.0)
			if absf(x - 0.5) < 0.16:
				good += dt
			progress = good / 5.0
		"lamp":
			var cx := posmod(sel % 4 + step.x, 4)
			var cy := posmod(sel / 4 + step.y, 3)
			sel = cy * 4 + cx
			if over:
				sel = clampi(int(mouse.y / (H / 3)), 0, 2) * 4 + clampi(int(mouse.x / (W / 4)), 0, 3)
			if press:
				dirty.erase(sel)
			progress = (7 - dirty.size()) / 7.0
		"boxes":
			var side := step.x
			if click and over:
				side = -1 if mouse.x < W / 2 else 1
			if side != 0 and side != last:
				last = side
				count += 1
			progress = count / 14.0
		"radio":
			x = clampf(x + dir * dt * 0.3, 0.0, 1.0)
			if over and held:
				x = clampf(mouse.x / W, 0.0, 1.0)
			good = good + dt if absf(x - target) < 0.04 else maxf(0.0, good - dt)
			progress = good / 1.6
		"engine", "bridge":
			good = good + dt if held else maxf(0.0, good - dt * 2.0)
			progress = good / (5.0 if kind == "engine" else 3.0)

func _sounds(dt: float, press: bool, held: bool, was: Array) -> void:
	var up: bool = count > was[0]
	match kind:
		"valves", "sail", "cable":
			if up:
				Sound.play({"valves": "valve", "sail": "flap", "cable": "spark"}[kind], 0.0, 0.05)
				Sound.play("good", 0.0, 0.0)
			elif press and (kind != "valves" or count < was[0] or order[sel] > count):
				Sound.play("bad")
		"feed":
			if up:
				Sound.play("shovel", 0.0, 0.08)
			elif was[2] > 0.0 and x == 0.0:
				Sound.play("bad")
		"lamp":
			if dirty.size() < was[1]:
				Sound.play("wipe", 0.0, 0.1)
		"boxes":
			if up:
				Sound.play("rope", 0.0, 0.1)
		"radio":
			var near := clampf(1.0 - absf(x - target) * 4.0, 0.0, 1.0)
			Sound.loop("tune", near * near, 0.3)
			Sound.loop("static", 1.0 - 0.85 * near, 0.3)
		"lift": Sound.loop("ride", 0.5, 0.5)
		"engine", "bridge":
			_beat -= dt
			if held and _beat <= 0.0:
				_beat = 0.55
				Sound.play("valve", 0.0, 0.1)

func _exit_tree() -> void:
	for n: String in {"radio": ["tune", "static"], "lift": ["ride"]}.get(kind, []):
		Sound.loop(n, 0.0, 0.3)

func _box(r: Rect2, c: Color, edge := Color.TRANSPARENT) -> void:
	_area.draw_rect(r, c)
	if edge.a > 0:
		_area.draw_rect(r, edge, false, 6.0)

func _text(at: Vector2, s: String, size: int, c := Color.WHITE) -> void:
	_area.draw_string(ThemeDB.fallback_font, at + Vector2(-200, size * 0.36), s, HORIZONTAL_ALIGNMENT_CENTER, 400, size, c)

func _paint() -> void:
	_box(Rect2(0, 0, W, H), Color("0f3343"))
	var gray := Color("8f9498")
	match kind:
		"valves":
			for i in 4:
				var c := Vector2(W / 8 + i * W / 4, H / 2)
				var done: bool = order[i] < count
				_area.draw_circle(c, 78, Color("2f9e6b") if done else gray)
				_area.draw_line(c - Vector2.from_angle(0.8 if done else 0.0) * 78, c + Vector2.from_angle(0.8 if done else 0.0) * 78, Kit.INK, 12)
				_text(c, str(int(order[i]) + 1), 64)
				if i == sel:
					_area.draw_arc(c, 92, 0, TAU, 48, Color.WHITE, 8)
		"sail":
			_box(Rect2(W * 0.41, 30, W * 0.18, H - 60), Color("2f9e6b"))
			_box(Rect2(W * 0.5 - 8, 20, 16, H - 40), Color("8a4f28"))
			var p := Vector2(x * W, H / 2 + sin(_t * 5.0) * 26)
			_area.draw_colored_polygon(PackedVector2Array([p + Vector2(-50, 60), p + Vector2(0, -80), p + Vector2(50, 60)]), Kit.WHITE)
			_text(Vector2(80, 50), "%d / 3" % count, 40)
		"cable":
			for i in 4:
				var y := H / 8 + i * H / 4
				var left := Vector2(120, y)
				var right := Vector2(W - 120, y)
				_sign(left, i, i == count)
				_sign(right, order[i], i == sel)
				if i < count:
					_area.draw_line(left + Vector2(40, 0), Vector2(W - 160, H / 8 + order.find(i) * H / 4), Kit.LAMP, 10)
			if count < 4:
				_area.draw_dashed_line(Vector2(160, H / 8 + count * H / 4), Vector2(W - 160, H / 8 + sel * H / 4), Color(1, 1, 1, 0.5), 6, 18)
		"feed":
			_box(Rect2(W / 2 - 70, 20, 140, H - 40), gray)
			_box(Rect2(W / 2 - 70, 20 + (H - 40) * 0.12, 140, (H - 40) * 0.22), Color("2f9e6b"))
			_box(Rect2(W / 2 - 50, H - 20 - (H - 40) * x, 100, (H - 40) * x), Color("e4572e"))
			_text(Vector2(140, H / 2), "%d / 3" % count, 60)
		"lift":
			_box(Rect2(W * 0.34, 0, W * 0.32, H), Color("2f9e6b"))
			_box(Rect2(x * W - 45, H / 2 - 60, 90, 120), Kit.CREAM, Kit.INK)
			var a := Vector2(W / 2, 40)
			_area.draw_line(a, a + Vector2(wind * 300, 0), Color.WHITE, 10)
			_area.draw_circle(a + Vector2(wind * 300, 0), 14, Color.WHITE)
		"lamp":
			for i in 12:
				var r := Rect2((i % 4) * W / 4 + 14, (i / 4) * H / 3 + 12, W / 4 - 28, H / 3 - 24)
				_box(r, Color("7a5a33") if i in dirty else Color("ffe9a8"), Color.WHITE if i == sel else Color.TRANSPARENT)
		"boxes":
			_box(Rect2(W / 2 - 110, H / 2 - 90, 220, 180), Color("a8683a"), Kit.INK)
			_area.draw_line(Vector2(W / 2 - 110, H / 2), Vector2(W / 2 + 110, H / 2), Kit.CREAM, 4.0 + count * 2.0)
			for s: int in [-1, 1]:
				_box(Rect2(W / 2 + s * 330 - 90, H / 2 - 60, 180, 120), Kit.LAMP if s != last else gray)
				_text(Vector2(W / 2 + s * 330, H / 2), "<" if s < 0 else ">", 70, Kit.INK)
		"radio":
			var near := clampf(1.0 - absf(x - target) * 2.2, 0.0, 1.0)
			for i in 12:
				var h := 200.0 * near * (0.55 + 0.45 * sin(_t * 9.0 + i * 1.7))
				_box(Rect2(130 + i * 55, 230 - h, 36, h + 6), Color("2f9e6b") if absf(x - target) < 0.04 else Color("f2b91f"))
			_box(Rect2(0, 300, W, 14), gray)
			_box(Rect2(x * W - 12, 262, 24, 90), Color("e4572e"))
		"engine", "bridge":
			_area.draw_arc(Vector2(W / 2, H / 2), 130, -PI / 2, -PI / 2 + TAU * clampf(progress, 0, 1), 64, Kit.LAMP, 34)
			_text(Vector2(W / 2, H / 2), "%d%%" % int(clampf(progress, 0, 1) * 100), 60)

func _sign(at: Vector2, i: int, on: bool) -> void:
	_box(Rect2(at - Vector2(40, 40), Vector2(80, 80)), Figure.COLORS[i], Color.WHITE if on else Color.TRANSPARENT)
	_area.draw_texture_rect(Figure.symbol(i), Rect2(at - Vector2(26, 26), Vector2(52, 52)), false, Kit.INK if i == 2 else Color.WHITE)
