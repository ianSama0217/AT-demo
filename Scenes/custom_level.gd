extends "res://Scenes/level_design.gd"

const Layout = preload("res://Scenes/level_layout.gd")

# Reloading this scene on retry rebuilds all actors from the same validated snapshot.
static var layout: Dictionary
var camera_frame: Rect2
var flags: Array[Node2D] = []
var pressure_flags: Array[Node2D] = []
var buttons: Array[Node2D] = []
var boxes: Array[CharacterBody2D] = []

func _enter_tree() -> void:
	if layout.is_empty():
		get_tree().change_scene_to_file.call_deferred("res://Scenes/level_select.tscn")
		return
	var template := preload("res://Scenes/level_design.tscn").instantiate()
	var layers := Node2D.new()
	layers.name = "FloorLayers"
	add_child(layers)
	move_child(layers, 0)
	for layer: TileMapLayer in template.get_node("FloorLayers").get_children():
		var copy := TileMapLayer.new()
		copy.name = layer.name
		copy.position = layer.position
		copy.tile_set = layer.tile_set
		copy.tile_map_data = layout.layers[layer.name]
		layers.add_child(copy)
	template.free()
	var grid: TileMapLayer = $FloorLayers/Floor
	var portals: Array[Node2D] = []
	var instances := {}
	for cell in layout.objects:
		var source: PackedScene = layout.objects[cell]
		var item := source.instantiate() as Node2D
		instances[cell] = item
		item.position = grid.position + grid.map_to_local(cell)
		if source.resource_path.begins_with("res://Player/"):
			item.z_index = 1
			add_child(item)
		else:
			$Objects.add_child(item, true)
		match source.resource_path.get_file():
			"flag.tscn":
				flags.append(item)
			"button.tscn":
				buttons.append(item)
			"box.tscn":
				boxes.append(item)
			"teleport.tscn":
				portals.append(item)
	Layout.restore_properties(layout, instances, layers)
	pressure_flags.assign(flags)
	# Pair consecutive portals in row-major order.
	portals.sort_custom(func(a, b): return a.position.y < b.position.y or (a.position.y == b.position.y and a.position.x < b.position.x))
	for i in range(1, portals.size(), 2):
		portals[i - 1].partner = portals[i]
		portals[i].partner = portals[i - 1]
	$Ghost.possessable_target = $Monkey
	$Ghost.possession_grid = grid
	var frame: Rect2i = layout.get("camera_rect", Layout.BOARD)
	var tile_size := Vector2(grid.tile_set.tile_size)
	camera_frame = Rect2(grid.position + Vector2(frame.position) * tile_size, Vector2(frame.size) * tile_size)
	$Ghost.use_level_bounds = true
	$Ghost.level_bounds = camera_frame
	$Camera2D.position = camera_frame.get_center()

func _ready() -> void:
	super()
	# Only the template's camera follows the active character each frame.
	set_process(false)
	get_viewport().size_changed.connect(_fit_board)
	_fit_board()
	ghost.bumped.connect(_open_door)
	ghost.interaction_requested.connect(_toggle_switch)
	bridge.enabled = true
	for lever in $Objects.get_children():
		if lever.scene_file_path != "res://Objects/switch.tscn":
			continue
		if lever.controls_bridge():
			bridge.enabled = false
		for item in lever.initial:
			pressure_flags.erase(item)
			if item == bridge:
				bridge.enabled = lever.initial[item].shown
	_update_flags()

func _fit_board() -> void:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0 or viewport_size.y <= 0:
		return
	# Keep the top-left Level Select button clear of the board on narrow windows.
	const HUD_CORNER := Vector2(252, 100)
	var available := viewport_size - Vector2(32, 32)
	var fit := available / camera_frame.size
	# A centered frame can clear the button either horizontally or vertically.
	var clear_space := (available - 2.0 * HUD_CORNER) / camera_frame.size
	var zoom_factor := minf(minf(fit.x, fit.y), maxf(clear_space.x, clear_space.y))
	$Camera2D.zoom = Vector2.ONE * maxf(0.001, zoom_factor)

func _has_ground(destination: Vector2) -> bool:
	if not ghost.level_bounds.has_point(to_local(destination)):
		return false
	var cell := floor.local_to_map(floor.to_local(destination))
	if $FloorLayers/Wall.enabled and $FloorLayers/Wall.get_cell_source_id(cell) != -1:
		return false
	if bridge.enabled and bridge.get_cell_source_id(cell) != -1:
		return true
	var trap := $FloorLayers/Trap as TileMapLayer
	return floor.enabled and floor.get_cell_source_id(cell) != -1 and (not trap.enabled or trap.get_cell_source_id(cell) == -1)

func _toggle_switch(actor: Node2D) -> void:
	for item in $Objects.get_children():
		if item.scene_file_path == "res://Objects/switch.tscn" and item.can_process() and item.position == actor.position:
			if not item.toggle($Monkey):
				return
			if item.controls_bridge():
				bridge.enabled = item.is_on
			_update_flags()
			return

func _open_door(actor: CharacterBody2D, collider: Object) -> void:
	if actor != $Monkey or not collider is StaticBody2D or collider.scene_file_path != "res://Objects/door.tscn":
		return
	if $Monkey.use_key():
		actor.add_collision_exception_with(collider)
		collider.queue_free()

func _update_flags() -> void:
	var active := buttons.is_empty()
	for button in buttons:
		if not button.can_process():
			button.get_node("Sprite2D").frame = 0
			continue
		var down: bool = $Monkey.position == button.position or boxes.any(func(box):
			return box.is_in_group("pushable_box") and box.position == button.position
		)
		button.get_node("Sprite2D").frame = int(down)
		active = active or down
	if not buttons.is_empty():
		for flag in pressure_flags:
			flag.visible = active

func _on_actor_stepped(actor: Node2D) -> void:
	super(actor)
	if actor == $Monkey:
		for item in $Objects.get_children():
			if not item.can_process() or item.position != actor.position or item.is_queued_for_deletion():
				continue
			match item.scene_file_path:
				"res://Objects/key.tscn":
					actor.pick_up_key(item)
				"res://Objects/banana.tscn":
					item.queue_free()
		_update_flags()
	for flag in flags:
		if flag.is_visible_in_tree() and flag.can_process() and flag.position == actor.position:
			$HUD/WinMessage.show()
			return
