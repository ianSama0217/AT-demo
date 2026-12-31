extends Node2D

signal toggled(is_on: bool)

## Drag a Flag from this level here. Set the Flag's Visible property for its starting state.
@export var target: Node2D

var is_on := false

# Old scenes assign the serialized node reference under its original name.
func _set(property: StringName, value: Variant) -> bool:
	if property == &"target_flag":
		target = value
		return true
	return false

func toggle() -> void:
	is_on = not is_on
	$Sprite2D.frame = 3 if is_on else 1
	if is_on and is_instance_valid(target) and target.scene_file_path == "res://Objects/flag.tscn":
		target.show()
	toggled.emit(is_on)
