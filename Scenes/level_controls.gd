extends CanvasLayer

func _ready() -> void:
	var levels := Button.new()
	levels.text = "Level Select"
	levels.add_theme_font_size_override("font_size", 30)
	levels.position = Vector2(32, 32)
	levels.size = Vector2(220, 68)
	levels.focus_mode = Control.FOCUS_NONE
	add_child(levels)
	levels.pressed.connect(func(): get_tree().change_scene_to_file("res://Scenes/level_select.tscn"))

	var message := get_parent().get_node_or_null("HUD/WinMessage") as Label
	if not message:
		message = Label.new()
		message.hide()
		add_child(message)
		message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		message.add_theme_font_size_override("font_size", 40)
		get_parent().get_node("Ghost").stepped.connect(_check_flag.bind(message))
	message.text = "You Win"
	message.visibility_changed.connect(func():
		if message.visible:
			get_parent().get_node("Ghost").process_mode = Node.PROCESS_MODE_DISABLED
			levels.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
			levels.position.y += 100
	)
	var retry := Button.new()
	retry.text = "Retry (R)"
	retry.focus_mode = Control.FOCUS_NONE
	retry.add_theme_font_size_override("font_size", 28)
	message.add_child(retry)
	retry.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	retry.position.y += 40
	retry.pressed.connect(func(): get_tree().reload_current_scene())

func _check_flag(actor: Node2D, message: Label) -> void:
	var floor_layer: TileMapLayer = get_parent().get_node("FloorLayers/Floor")
	var flag: Node2D = get_parent().get_node("Objects/Flag")
	if flag.visible and floor_layer.local_to_map(floor_layer.to_local(actor.global_position)) == floor_layer.local_to_map(floor_layer.to_local(flag.global_position)):
		message.show()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		get_tree().reload_current_scene.call_deferred()
