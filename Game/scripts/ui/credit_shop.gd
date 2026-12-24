extends Control
## The credit shop: looks and coin packs, paid with the credits of the PB Studios account.
## Every purchase is confirmed on its own; looks never change how strong anyone is.

signal closed

var list: VBoxContainer
var money: Label
var note: Label
var _ask := ""                  # the item waiting for "Yes, buy"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.015, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(860, 0)
	cc.add_child(p)
	var v := UIKit.vbox(10)
	p.add_child(v)
	v.add_child(UIKit.label("CREDIT SHOP", 34, UIKit.TEXT, true))
	money = UIKit.label("", 19, UIKit.AMBER_L, true)
	v.add_child(money)
	v.add_child(UIKit.rule())
	list = UIKit.vbox(6)
	v.add_child(list)
	note = UIKit.para("", 15, UIKit.MUTED, 780)
	v.add_child(note)
	v.add_child(UIKit.button("Back", func(): closed.emit(), 20))
	Online.changed.connect(_fill)
	_fill()
	if Online.from_app():
		note.text = "Asking the PB Studios app…"
		await Online.refresh()
		if is_inside_tree():
			note.text = "" if Online.linked else "The PB Studios app does not answer. Is it still open and are you signed in?"
			await _collect()

func _collect() -> void:
	var got := await Online.collect_packs()
	if got > 0 and is_inside_tree():
		Audio.sfx("upgrade", 0)
		note.text = tr("%d coins were added to this game.") % got

func _fill() -> void:
	if not is_inside_tree():
		return
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	if not Online.linked:
		money.text = ""
		list.add_child(UIKit.para("Start the game from the PB Studios app, signed in to your account, to spend credits here.", 17, UIKit.TEXT, 780))
		_looks_offline()
		_focus()
		return
	money.text = "@%s   ·   %s" % [Online.username, tr("%s in credits") % Online.money(Online.credits)]
	for id in Skins.LOOKS:
		var it: Array = Skins.LOOKS[id]
		if Online.owned.has(id):
			list.add_child(_row(it[0], it[1], "Take off" if Skins.is_on(id) else "Wear", _wear.bind(id)))
		elif Online.shop.has(id):
			list.add_child(_offer(id, it[0], it[1]))
	for id in Skins.PACKS:
		if Online.shop.has(id):
			var sub := "Coins for the shrines, added to the game you are playing now." if Game.playing else "Coins for the shrines. Continue a game first to buy them."
			list.add_child(_offer(id, Skins.PACKS[id][0], sub, Game.playing))
	if list.get_child_count() == 0:
		list.add_child(UIKit.para("The shop is empty right now.", 17, UIKit.TEXT, 780))
	_focus()

func _looks_offline() -> void:
	for id in Skins._mine:
		var it: Array = Skins.LOOKS[id]
		list.add_child(_row(it[0], it[1], "Take off" if Skins.is_on(id) else "Wear", _wear.bind(id)))

func _offer(id: String, title: String, sub: String, can := true) -> Control:
	var price := int(Online.shop[id].get("priceCents", 0))
	var enough := Online.credits >= price
	if _ask == id:
		return _row(title, tr("Pay %s from your credits?") % Online.money(price), "Yes, buy", _buy.bind(id))
	return _row(title, sub if enough else tr("You need %s more in credits.") % Online.money(price - Online.credits),
		Online.money(price), func():
			_ask = id
			_fill(), can and enough and not Online.busy)

func _row(title: String, sub: String, action: String, fn: Callable, can := true) -> Control:
	var h := UIKit.hbox(16)
	var info := UIKit.vbox(2)
	info.custom_minimum_size = Vector2(560, 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UIKit.label(title, 18, UIKit.TEXT, true))
	info.add_child(UIKit.label(sub, 16, UIKit.MUTED))
	h.add_child(info)
	var b := UIKit.button(action, fn, 18)
	b.custom_minimum_size.x = 150
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = not can
	h.add_child(b)
	return h

func _wear(id: String) -> void:
	Skins.wear(id, not Skins.is_on(id))
	Audio.sfx("ui_click", -6)
	get_tree().call_group("rigs", "refresh_look")
	_fill()

func _buy(id: String) -> void:
	_ask = ""
	note.text = "Buying…"
	var why := await Online.buy(id)
	if not is_inside_tree():
		return
	if why != "":
		Audio.sfx("ui_error", -4)
		note.text = why
		_fill()
		return
	Audio.sfx("upgrade", 0)
	note.text = "Done. Thank you!"
	if Skins.LOOKS.has(id):
		Skins.wear(id, true)
		get_tree().call_group("rigs", "refresh_look")
		_fill()
	else:
		await _collect()

func _focus() -> void:
	await get_tree().process_frame
	if not is_inside_tree():
		return
	for b in find_children("*", "Button", true, false):
		if not (b as Button).disabled:
			b.grab_focus()
			return

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _ask != "":
			_ask = ""
			_fill()
		else:
			closed.emit()
