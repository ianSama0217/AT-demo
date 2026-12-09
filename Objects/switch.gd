extends Node2D

signal toggled(is_on: bool)

var is_on := false

func toggle() -> void:
	is_on = not is_on
	$Sprite2D.frame = 3 if is_on else 1
	toggled.emit(is_on)
