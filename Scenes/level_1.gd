extends Node2D

var has_key := false

func _draw() -> void:
	var bounds: Rect2 = $Ghost.level_bounds
	draw_rect(bounds, Color.GRAY, false, 1.0)

func _ready() -> void:
	$Objects/Switch.toggled.connect(_on_switch_toggled)
	$Ghost.stepped.connect(_on_actor_stepped)
	$Ghost.bumped.connect(_on_actor_bumped)

func _on_switch_toggled(is_on: bool) -> void:
	$FloorLayers/Bridge.enabled = is_on

func try_activate_switch(actor: Node2D) -> void:
	var floor: TileMapLayer = $FloorLayers/Floor
	var lever: Node2D = $Objects/Switch
	var actor_cell := floor.local_to_map(floor.to_local(actor.global_position))
	var lever_cell := floor.local_to_map(floor.to_local(lever.global_position))

	if actor_cell == lever_cell:
		$Objects/Switch.toggle()
		
var space_pressed_at := -1

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.physical_keycode != KEY_SPACE or event.echo:
		return

	if event.pressed:
		space_pressed_at = Time.get_ticks_msec()
		return

	if space_pressed_at < 0:
		return

	var held_ms := Time.get_ticks_msec() - space_pressed_at
	space_pressed_at = -1

	if held_ms >= 400:
		return

	if is_instance_valid($Ghost.possessed_body):
		try_activate_switch($Ghost.possessed_body)
		return

	var floor: TileMapLayer = $FloorLayers/Floor
	var ghost_cell := floor.local_to_map(floor.to_local($Ghost.global_position))
	var monkey_cell := floor.local_to_map(floor.to_local($Monkey.global_position))
	if ghost_cell == monkey_cell:
		$Ghost.possessed_body = $Monkey
		$Ghost.hide()
		
func _process(_delta: float) -> void:
	if space_pressed_at < 0 or not is_instance_valid($Ghost.possessed_body):
		return
	if Time.get_ticks_msec() - space_pressed_at < 400:
		return

	$Ghost.global_position = $Ghost.possessed_body.global_position
	$Ghost.possessed_body = null
	$Ghost.show()
	space_pressed_at = -1
	
func _on_actor_stepped(actor: Node2D) -> void:
	if actor != $Monkey or has_key:
		return

	var floor: TileMapLayer = $FloorLayers/Floor
	var actor_cell := floor.local_to_map(floor.to_local(actor.global_position))
	var key_cell := floor.local_to_map(floor.to_local($Objects/Key.global_position))
	if actor_cell == key_cell:
		has_key = true
		var key: Node2D = $Objects/Key
		key.reparent(actor, false)
		key.position = Vector2(0, -8)
		
func _on_actor_bumped(actor: CharacterBody2D, collider: Object) -> void:
	var door: StaticBody2D = $Objects/Door
	if actor != $Monkey or collider != door or not has_key:
		return

	door.get_node("Sprite2D").set("frame", 1)
	actor.add_collision_exception_with(door)
	door.get_node("CollisionShape2D").set_deferred("disabled", true)
	$Monkey/Key.hide()
