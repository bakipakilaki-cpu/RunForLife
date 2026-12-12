class_name Interactable
extends Node3D
## Something a hero can use with the Interact button: shrines, levers, lamps, statues, notes, the portal.

var prompt := "Interact"
var radius := 2.2
var enabled := true
var who := "any"          # any, dad, son
var on_use: Callable

func usable_by(h: Hero) -> bool:
	if not enabled:
		return false
	if who == "dad" and h.is_son:
		return false
	if who == "son" and not h.is_son:
		return false
	return true

func interact(h: Hero) -> void:
	if usable_by(h) and on_use.is_valid():
		on_use.call(h)
