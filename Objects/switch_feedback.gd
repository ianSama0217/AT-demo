extends Node2D

const CLICK = preload("res://Assets/Audio/LevelOne/lever_click.wav")

func play(lever: Node2D, blocked: Array[CharacterBody2D]) -> void:
	var previous := lever.get_node_or_null("BlockedFeedback")
	if previous:
		previous.free()
	name = "BlockedFeedback"
	lever.add_child(self)
	z_index = 10
	var sprite := lever.get_node("Sprite2D") as Sprite2D
	sprite.rotation = 0
	var rebound := create_tween()
	rebound.tween_property(sprite, "rotation", -0.23, 0.06)
	rebound.tween_property(sprite, "rotation", 0.09, 0.08)
	rebound.tween_property(sprite, "rotation", 0.0, 0.09)
	var sound := AudioStreamPlayer.new()
	sound.stream = CLICK
	sound.pitch_scale = 1.6
	sound.volume_db = -5
	add_child(sound)
	sound.play()

	for box in blocked:
		var outline := box.get_node("Sprite2D").duplicate(0) as Sprite2D
		add_child(outline)
		outline.global_position = lever.initial[box].home
		outline.modulate = Color(1, 0.82, 0.82, 0.46)
		var border := Line2D.new()
		add_child(border)
		border.position = outline.position
		border.points = PackedVector2Array([Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)])
		border.closed = true
		border.width = 1.3
		border.default_color = Color("ff4646")
		border.modulate.a = 0
		var pulse := border.create_tween().set_loops(2).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(border, "modulate:a", 1.0, 0.20)
		pulse.tween_property(border, "modulate:a", 0.0, 0.26)
	if not get_tree().has_meta("box_return_hint"):
		get_tree().set_meta("box_return_hint", true)
		var hud := CanvasLayer.new()
		add_child(hud)
		var hint := Label.new()
		hud.add_child(hint)
		hint.text = "Clear the box’s starting tile."
		hint.add_theme_font_size_override("font_size", 28)
		hint.add_theme_constant_override("outline_size", 8)
		hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		hint.position.y = 42
	var fade := create_tween()
	fade.tween_interval(0.94)
	fade.tween_property(self, "modulate:a", 0.0, 0.12)
	fade.tween_callback(queue_free)
