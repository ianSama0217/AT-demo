extends "res://Scenes/level_2.gd"

@onready var bridge: TileMapLayer = $FloorLayers/Bridge

func _ready() -> void:
	super()
	ghost.can_enter_cell = _can_enter_cell

func _can_enter_cell(next_position: Vector2) -> bool:
	return _has_ground(to_global(next_position))

func _can_teleport_to(destination: Vector2) -> bool:
	return _has_ground(destination)

func _has_ground(destination: Vector2) -> bool:
	for layer: TileMapLayer in [floor, bridge]:
		if layer.enabled and layer.get_cell_source_id(layer.local_to_map(layer.to_local(destination))) != -1:
			return true
	return false

func _process(_delta: float) -> void:
	var actor: Node2D = ghost.possessed_body if is_instance_valid(ghost.possessed_body) else ghost
	$Camera2D.global_position = actor.global_position
