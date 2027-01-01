@tool
extends Node2D

signal toggled(is_on: bool)

# Values 0 and 1 belong to old Show Flag / Disable Box saves.
enum Effect { SHOW = 2, DISABLE = 3 }

var actions: Array[Dictionary] = []
var is_on := false
var initial := {}

@export_group("Actions")
## Drag a node into each Target and choose its Starting State. Each pull reverses it.
@export_range(0, 361, 1) var action_count := 0:
	set(count):
		action_count = clampi(count, 0, 361)
		actions.resize(action_count)
		for i in action_count:
			if actions[i].is_empty():
				actions[i] = {"target": null, "effect": Effect.SHOW}
		notify_property_list_changed()

func _get_property_list() -> Array[Dictionary]:
	var properties: Array[Dictionary] = []
	for i in actions.size():
		var prefix := "Action %d/" % (i + 1)
		properties.append({"name": prefix + "target", "type": TYPE_OBJECT,
			"hint": PROPERTY_HINT_NODE_TYPE, "hint_string": "Node"})
		properties.append({"name": prefix + "starting_state", "type": TYPE_INT,
			"hint": PROPERTY_HINT_ENUM, "hint_string": "Show:2,Disable:3"})
	return properties

func _get(property: StringName) -> Variant:
	if property.begins_with("Action "):
		var index := property.get_slice("/", 0).trim_prefix("Action ").to_int() - 1
		if index >= 0 and index < actions.size():
			var field := property.get_slice("/", 1)
			return actions[index].get("effect" if field == "starting_state" else field)
	return null

static func migrate_effect(value: int) -> int:
	return Effect.DISABLE if value in [0, Effect.DISABLE] else Effect.SHOW

func _set(property: StringName, value: Variant) -> bool:
	if property in [&"target", &"target_flag"]:
		if is_instance_valid(value):
			action_count += 1
			actions.back().target = value
			actions.back().effect = Effect.DISABLE if not value.visible else Effect.SHOW
		return true
	if property.begins_with("Action "):
		var index := property.get_slice("/", 0).trim_prefix("Action ").to_int() - 1
		var field := property.get_slice("/", 1)
		# Accept the original serialized effect field as well as the new Inspector name.
		if field == "starting_state":
			field = "effect"
		if index >= 0 and index < actions.size() and field in actions[index]:
			actions[index][field] = migrate_effect(value) if field == "effect" else value
			return true
	return false

func _ready() -> void:
	if Engine.is_editor_hint() or not can_process():
		return
	for entry in actions:
		var item = entry.target
		if not is_instance_valid(item) or item == self or item.is_ancestor_of(self):
			continue
		var state := {"shown": entry.effect == Effect.SHOW, "mode": item.process_mode,
			"parent": item.get_parent()}
		if item is CharacterBody2D and item.is_in_group("pushable_box"):
			state.layer = item.collision_layer
			state.mask = item.collision_mask
		initial[item] = state
	for item in initial:
		_apply(item, initial[item], initial[item].shown)

func controls_bridge() -> bool:
	return initial.is_empty()

func _apply(item: Node, state: Dictionary, active: bool) -> void:
	# Collected keys now belong to the player.
	if item.get_parent() != state.parent:
		return
	if item is CollisionObject2D:
		item.disable_mode = CollisionObject2D.DISABLE_MODE_REMOVE
	item.process_mode = state.mode if active else Node.PROCESS_MODE_DISABLED
	if item is CanvasItem or item is CanvasLayer or item is Node3D:
		item.visible = active
	if item is TileMapLayer:
		item.enabled = active
	if item is CollisionShape2D or item is CollisionPolygon2D:
		item.disabled = not active
	if state.has("layer"):
		if active:
			item.collision_layer = state.layer
			item.collision_mask = state.mask
			if not item.is_in_group("pushable_box"):
				item.add_to_group("pushable_box")
		else:
			if item.is_in_group("pushable_box"):
				item.remove_from_group("pushable_box")
			item.collision_layer = 0
			item.collision_mask = 0

func toggle() -> void:
	is_on = not is_on
	$Sprite2D.frame = 3 if is_on else 1
	for item in initial:
		if is_instance_valid(item) and not item.is_queued_for_deletion():
			var state: Dictionary = initial[item]
			_apply(item, state, state.shown != is_on)
	toggled.emit(is_on)
