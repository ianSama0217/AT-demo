extends Node2D

@export var partner: Node2D

func try_teleport(actor: CharacterBody2D, grid: TileMapLayer, can_enter: Callable, reserved_position := Vector2.INF) -> bool:
	if not is_instance_valid(partner) or partner == self or partner.get_script() != get_script():
		return false
	if partner.partner != self or not can_process() or not partner.can_process():
		return false

	var destination := partner.global_position
	var destination_cell := grid.local_to_map(grid.to_local(destination))
	if not can_enter.call(destination):
		return false
	# 推箱時，玩家即將踏入的格子也必須保留。
	if reserved_position != Vector2.INF and grid.local_to_map(grid.to_local(reserved_position)) == destination_cell:
		return false

	for box in get_tree().get_nodes_in_group("pushable_box"):
		if box != actor and box.get_world_2d() == actor.get_world_2d() and grid.local_to_map(grid.to_local(box.global_position)) == destination_cell:
			return false

	# 檢查目的地本身是否與牆壁或任何其他實體重疊。
	var destination_transform := actor.global_transform
	destination_transform.origin = destination
	if actor.test_move(destination_transform, Vector2.ZERO, null, actor.safe_margin, true):
		return false

	actor.global_position = destination
	actor.force_update_transform()
	return true
