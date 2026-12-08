extends Node2D

func _draw() -> void:
	var bounds: Rect2 = $Ghost.level_bounds
	draw_rect(bounds, Color.GRAY, false, 1.0)
