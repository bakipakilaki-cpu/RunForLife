extends Control
## Shrine shop: spend coins to make the father and Luka stronger.

signal closed

const ITEMS := [
	["dad_str", "FATHER'S STRENGTH", "Every blow does more damage."],
	["dad_hp", "FATHER'S ENDURANCE", "More health."],
	["son_str", "LUKA'S SLING", "Luka's stones hit harder."],
	["son_hp", "LUKA'S COURAGE", "Luka can take more hits."],
]

var list: VBoxContainer
var coins_label: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UIKit.theme()
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.015, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	var p := UIKit.panel()
	p.custom_minimum_size = Vector2(720, 0)
	cc.add_child(p)
	var v := UIKit.vbox(12)
	p.add_child(v)
	v.add_child(UIKit.label("THE SHRINE", 34, UIKit.TEXT, true))
	v.add_child(UIKit.para("You rest. The game is saved. Old coins of the dead miners can buy strength here.", 15, UIKit.MUTED, 660))
	coins_label = UIKit.label("", 20, UIKit.AMBER_L, true)
	v.add_child(coins_label)
	v.add_child(UIKit.rule())
	list = UIKit.vbox(6)
	v.add_child(list)
	v.add_child(UIKit.spacer(6))
	var leave := UIKit.button("Leave the shrine", func(): closed.emit(), 20)
	v.add_child(leave)
	_fill()
	await get_tree().process_frame
	if list.get_child_count() > 0:
		(list.get_child(0) as HBoxContainer).get_child(1).grab_focus()

func _fill() -> void:
	coins_label.text = tr("◉  %d coins") % Game.coins
	for c in list.get_children():
		c.queue_free()
	for it in ITEMS:
		var key: String = it[0]
		var lv: int = Game.upgrades.get(key, 0)
		var cost := Game.upgrade_cost(key)
		var h := UIKit.hbox(16)
		var info := UIKit.vbox(2)
		info.custom_minimum_size = Vector2(430, 0)
		info.add_child(UIKit.label("%s   %s" % [it[1], "■".repeat(lv) + "□".repeat(Game.MAX_UPGRADE - lv)], 17, UIKit.TEXT, true))
		info.add_child(UIKit.label(it[2], 14, UIKit.MUTED))
		h.add_child(info)
		var txt := tr("Maxed") if cost < 0 else tr("Buy  ◉ %d") % cost
		var b := UIKit.button(txt, func():
			if Game.buy_upgrade(key):
				Audio.sfx("upgrade", 0)
				get_tree().call_group("heroes", "heal_full")
				var idx := ITEMS.find(it)
				_fill()
				await get_tree().process_frame
				(list.get_child(idx) as HBoxContainer).get_child(1).grab_focus()
			else:
				Audio.sfx("ui_error", -4), 18)
		b.disabled = cost < 0 or Game.coins < cost
		b.focus_mode = Control.FOCUS_ALL
		h.add_child(b)
		list.add_child(h)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
