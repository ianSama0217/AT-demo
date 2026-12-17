extends Node2D

var has_key := false

func _draw() -> void:
	var bounds: Rect2 = $Ghost.level_bounds
	draw_rect(bounds, Color.GRAY, false, 1.0)

func _ready() -> void:
	$Objects/Switch.toggled.connect(_on_switch_toggled)
	$Ghost.stepped.connect(_on_actor_stepped)
	$Ghost.bumped.connect(_on_actor_bumped)
	$Ghost.can_enter_cell = _can_monkey_enter
	$Ghost.try_push_obstacle = _try_push_box
	_update_pressure_button(false)

func _on_switch_toggled(is_on: bool) -> void:
	$FloorLayers/Bridge.enabled = is_on
	$SFX/LeverClick.play()
	if is_on:
		$SFX/BridgeExtend.play()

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
		$SFX/Possess.play()
		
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
	if actor == $Monkey:
		_update_pressure_button()

	var floor: TileMapLayer = $FloorLayers/Floor
	var actor_cell := floor.local_to_map(floor.to_local(actor.global_position))
	var flag: Node2D = $Objects/Flag
	var flag_cell := floor.local_to_map(floor.to_local(flag.global_position))
	if flag.visible and actor_cell == flag_cell and not $HUD/WinMessage.visible:
		$HUD/WinMessage.show()
		$SFX/Victory.play()

	if actor != $Monkey:
		return

	var banana: Node2D = $Objects/Banana
	var banana_cell := floor.local_to_map(floor.to_local(banana.global_position))
	if banana.visible and actor_cell == banana_cell:
		banana.hide()
		$SFX/BananaPickup.play()

	if has_key:
		return

	var key: Node2D = $Objects/Key
	var key_cell := floor.local_to_map(floor.to_local(key.global_position))
	if actor_cell == key_cell:
		has_key = true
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
	$SFX/DoorOpen.play()
	
func _can_monkey_enter(next_position: Vector2) -> bool:
	var trap: TileMapLayer = $FloorLayers/Trap
	var bridge: TileMapLayer = $FloorLayers/Bridge
	var target := to_global(next_position)
	var trap_cell := trap.local_to_map(trap.to_local(target))

	if trap.get_cell_source_id(trap_cell) == -1:
		return true

	var bridge_cell := bridge.local_to_map(bridge.to_local(target))
	return bridge.enabled and bridge.get_cell_source_id(bridge_cell) != -1
	
func _update_pressure_button(play_sound: bool = true) -> void:
	var floor: TileMapLayer = $FloorLayers/Floor
	var button_cell := floor.local_to_map(floor.to_local($Objects/Button.global_position))
	var monkey_cell := floor.local_to_map(floor.to_local($Monkey.global_position))
	var box_cell := floor.local_to_map(floor.to_local($Objects/Box.global_position))
	var pressed := monkey_cell == button_cell or box_cell == button_cell

	$Objects/Button/Sprite2D.frame = 1 if pressed else 0
	if play_sound and pressed and not $Objects/Flag.visible:
		$SFX/ButtonPress.play()
	$Objects/Flag.visible = pressed
	
func _try_push_box(actor: CharacterBody2D, collider: Object, motion: Vector2) -> bool:
	var box: CharacterBody2D = $Objects/Box
	if actor != $Monkey or collider != box:
		return false

	# 確認猴子這一步除了箱子之外沒有撞到其他物件。
	actor.add_collision_exception_with(box)
	var actor_blocked := actor.test_move(actor.global_transform, motion)
	actor.remove_collision_exception_with(box)
	if actor_blocked:
		return false

	# 快速反向時，物理查詢可能仍回報箱子移開前的位置。
	if (box.global_position - actor.global_position).dot(motion) < 0.0:
		return true

	var destination := box.global_position + motion
	var next_position := to_local(destination)
	if not $Ghost.level_bounds.has_point(next_position):
		return false
	if not _can_monkey_enter(next_position):
		return false
	if box.test_move(box.global_transform, motion):
		return false

	box.global_position = destination
	box.force_update_transform()
	$SFX/BoxPush.play()
	return true
