extends Node2D

const Teleport = preload("res://Objects/teleport.gd")

@onready var ghost = $Ghost
@onready var floor: TileMapLayer = $FloorLayers/Floor

func _ready() -> void:
	add_child(preload("res://Scenes/level_controls.gd").new())
	ghost.stepped.connect(_on_actor_stepped)
	ghost.try_push_obstacle = _try_push_box

func _on_actor_stepped(actor: Node2D) -> void:
	if actor is CharacterBody2D and actor == ghost.possessed_body:
		_route_teleport(actor)

func _try_push_box(actor: CharacterBody2D, collider: Object, motion: Vector2) -> bool:
	if actor != ghost.possessed_body or not collider is CharacterBody2D or not collider.is_in_group("pushable_box"):
		return false

	var box := collider as CharacterBody2D
	var previous_position := box.global_position
	if not ghost.try_move_box(actor, box, motion):
		return false
	if box.global_position != previous_position:
		_route_teleport(box, actor.global_position + motion)
	return true

func _route_teleport(actor: CharacterBody2D, reserved_position := Vector2.INF) -> void:
	var actor_cell := floor.local_to_map(floor.to_local(actor.global_position))
	for object in $Objects.get_children():
		if object is Teleport and floor.local_to_map(floor.to_local(object.global_position)) == actor_cell:
			object.try_teleport(actor, floor, _can_teleport_to, reserved_position)
			return

func _can_teleport_to(destination: Vector2) -> bool:
	return ghost.level_bounds.has_point(to_local(destination))
