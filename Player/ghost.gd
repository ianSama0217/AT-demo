extends Node2D

const TILE_SIZE := 16.0
@export var level_bounds := Rect2(0, 0, 192, 96)
var active_move_key: Key = KEY_NONE

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return

	if not event.pressed:
		if event.physical_keycode == active_move_key:
			active_move_key = KEY_NONE
		return

	if event.echo or active_move_key != KEY_NONE:
		return

	var direction: Vector2
	match event.physical_keycode:
		KEY_W, KEY_UP:
			direction = Vector2.UP
		KEY_S, KEY_DOWN:
			direction = Vector2.DOWN
		KEY_A, KEY_LEFT:
			direction = Vector2.LEFT
		KEY_D, KEY_RIGHT:
			direction = Vector2.RIGHT
		_:
			return

	active_move_key = event.physical_keycode
	var next_position := position + direction * TILE_SIZE
	if level_bounds.has_point(next_position):
		position = next_position
