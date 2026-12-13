extends Node2D

signal stepped(actor: Node2D)
signal bumped(actor: CharacterBody2D, collider: Object)

const TILE_SIZE := 16.0
@export var level_bounds := Rect2(0, 0, 192, 96)
var possessed_body: Node2D
var active_move_key: Key = KEY_NONE
var can_enter_cell: Callable
var try_push_obstacle: Callable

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

	var moving_body: Node2D = self
	if is_instance_valid(possessed_body):
		moving_body = possessed_body

	var motion := direction * TILE_SIZE
	var next_position := moving_body.position + motion
	if not level_bounds.has_point(next_position):
		return

	if moving_body is CharacterBody2D:
		if can_enter_cell.is_valid() and not can_enter_cell.call(next_position):
			return
		var hit := KinematicCollision2D.new()
		if moving_body.test_move(moving_body.global_transform, motion, hit):
			var collider := hit.get_collider()
			var push_resolved: bool = try_push_obstacle.is_valid() and try_push_obstacle.call(moving_body, collider, motion)
			if not push_resolved:
				bumped.emit(moving_body, collider)
				if moving_body.test_move(moving_body.global_transform, motion):
					return

	moving_body.position = next_position
	stepped.emit(moving_body)
