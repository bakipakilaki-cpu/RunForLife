extends Node
## Debug: press controller buttons in the lobby and print where the focus goes (--padtest).

func _ready() -> void:
	_run()

func _pad(btn: int) -> void:
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = btn
		e.pressed = pressed
		Input.parse_input_event(e)
		for i in 3:
			await get_tree().process_frame

func _focus() -> String:
	var f = get_viewport().gui_get_focus_owner()
	return (str(f.get("text")) if f else "<none>")

func _run() -> void:
	await get_tree().create_timer(2.0).timeout
	print("PAD focus at lobby: ", _focus())
	for step in [["D-pad down", JOY_BUTTON_DPAD_DOWN], ["Cross", JOY_BUTTON_A],
			["D-pad right", JOY_BUTTON_DPAD_RIGHT], ["Circle", JOY_BUTTON_B]]:
		await _pad(step[1])
		await get_tree().create_timer(0.6).timeout
		print("PAD after ", step[0], ": ", _focus())
	get_tree().quit()
