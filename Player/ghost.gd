extends Node2D

signal stepped(actor: Node2D)
signal bumped(actor: CharacterBody2D, collider: Object)
signal possession_started
signal interaction_requested(actor: Node2D)

const TILE_SIZE := 16.0
const POSSESSION_HOLD_MS := 400
@export var level_bounds := Rect2(0, 0, 192, 96)
@export var use_level_bounds := true
@export var possessable_target: Node2D
@export var possession_grid: TileMapLayer
var possessed_body: Node2D
var active_move_key: Key = KEY_NONE
var can_enter_cell: Callable
var try_push_obstacle: Callable
var space_pressed_at := -1

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return

	if event.physical_keycode == KEY_SPACE:
		_handle_space_input(event)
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
	if use_level_bounds and not level_bounds.has_point(next_position):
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

func try_move_box(actor: CharacterBody2D, box: CharacterBody2D, motion: Vector2) -> bool:
	# 確認玩家這一步除了箱子之外沒有撞到其他物件。
	actor.add_collision_exception_with(box)
	var actor_blocked := actor.test_move(actor.global_transform, motion)
	actor.remove_collision_exception_with(box)
	if actor_blocked:
		return false

	# 快速移動時，物理查詢可能仍回報箱子移開前的位置。
	if (box.global_position - actor.global_position).dot(motion) < 0.0 or box.global_position.distance_to(actor.global_position + motion) >= TILE_SIZE:
		return true

	var destination := box.global_position + motion
	var next_position := (get_parent() as Node2D).to_local(destination)
	if use_level_bounds and not level_bounds.has_point(next_position):
		return false
	if can_enter_cell.is_valid() and not can_enter_cell.call(next_position):
		return false
	if box.test_move(box.global_transform, motion):
		return false

	box.global_position = destination
	box.force_update_transform()
	return true

func _handle_space_input(event: InputEventKey) -> void:
	if event.echo:
		return
	if event.pressed:
		space_pressed_at = Time.get_ticks_msec()
		return
	if space_pressed_at < 0:
		return

	var held_ms := Time.get_ticks_msec() - space_pressed_at
	space_pressed_at = -1
	if held_ms >= POSSESSION_HOLD_MS:
		_unpossess()
		return

	if is_instance_valid(possessed_body):
		interaction_requested.emit(possessed_body)
		return

	if not is_instance_valid(possessable_target) or not is_instance_valid(possession_grid):
		return
	var ghost_cell := possession_grid.local_to_map(possession_grid.to_local(global_position))
	var target_cell := possession_grid.local_to_map(possession_grid.to_local(possessable_target.global_position))
	if ghost_cell == target_cell:
		possessed_body = possessable_target
		hide()
		possession_started.emit()

func _process(_delta: float) -> void:
	if space_pressed_at < 0 or not is_instance_valid(possessed_body):
		return
	if Time.get_ticks_msec() - space_pressed_at >= POSSESSION_HOLD_MS:
		space_pressed_at = -1
		_unpossess()

func _unpossess() -> void:
	if not is_instance_valid(possessed_body):
		return
	global_position = possessed_body.global_position
	possessed_body = null
	show()
