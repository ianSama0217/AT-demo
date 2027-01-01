extends RefCounted

const Switch = preload("res://Objects/switch.gd")
const TILES := {
	"Floor": Vector2i.ZERO, "Wall": Vector2i(0, 3),
	"Bridge": Vector2i(0, 1), "Trap": Vector2i(1, 1),
}
const ITEMS := {
	"Floor": ["Floor", "Wall", "Bridge", "Trap"],
	"Object": ["Switch", "Flag", "Teleport", "Box", "Button", "Door", "Key", "Banana"],
	"Player": ["Ghost", "Monkey"],
}
const BOARD := Rect2i(0, 0, 19, 19)
const LEVEL_DIR := "res://Scenes/Levels"

var layers_root: Node
var floor_layer: TileMapLayer

func _init(layers: Node) -> void:
	layers_root = layers
	floor_layer = layers.get_node("Floor")

# Validate the entire saved layout before touching the live board.
func read(path: String) -> Dictionary:
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not packed:
		return {}
	var state := packed.get_state()
	var layers := {}
	var objects := {}
	var object_cells := {}
	var actions := {}
	var visibility := {}
	var legacy := {}
	var camera_rect := BOARD
	for i in state.get_node_count():
		var node_path := str(state.get_node_path(i)).trim_prefix("./")
		var source := state.get_node_instance(i)
		var props := {}
		for j in state.get_node_property_count(i):
			props[state.get_node_property_name(i, j)] = state.get_node_property_value(i, j)
		if node_path in [".", "FloorLayers"]:
			if node_path == ".":
				var saved = props.get("metadata/camera_rect")
				if saved is Rect2i and saved.size.x > 0 and saved.size.y > 0 and BOARD.encloses(saved):
					camera_rect = saved
			if state.get_node_type(i) != &"Node2D" or source or props.has("script"):
				return {}
			continue
		var key := str(state.get_node_name(i))
		if node_path == "FloorLayers/" + key and key in TILES:
			if state.get_node_type(i) != &"TileMapLayer" or props.get("position") != floor_layer.position or props.has("script"):
				return {}
			var bytes = props.get("tile_map_data", PackedByteArray())
			if not bytes is PackedByteArray or not _valid_tiles(key, bytes):
				return {}
			layers[key] = bytes
			continue
		if not source is PackedScene or "/" in node_path or not props.get("position") is Vector2:
			return {}
		if not _known_instance(source.resource_path):
			return {}
		var cell := floor_layer.local_to_map(props.position - floor_layer.position)
		if not BOARD.has_point(cell) or objects.has(cell) or props.position != floor_layer.position + floor_layer.map_to_local(cell):
			return {}
		objects[cell] = source
		object_cells[key] = cell
		if props.get("visible") is bool:
			visibility[cell] = props.visible
		match source.resource_path:
			"res://Objects/switch.tscn":
				var count = props.get("action_count", 0)
				if not count is int or count < 0 or count > BOARD.get_area():
					return {}
				actions[cell] = []
				for index in count:
					var prefix := "Action %d/" % (index + 1)
					var effect = props.get(prefix + "starting_state", props.get(prefix + "effect", 0))
					if not effect is int or effect not in [0, 1, 2, 3]:
						return {}
					actions[cell].append({"effect": Switch.migrate_effect(effect),
						"target": props.get(prefix + "target")})
				var old = props.get("target", props.get("target_flag"))
				if old is NodePath:
					legacy[cell] = old
	if layers.size() != TILES.size() or state.get_node_count() != 2 + layers.size() + objects.size():
		return {}
	# The editor can rename duplicate objects. Resolve their links by cell, not runtime names.
	for cell in legacy:
		var name := _sibling_name(legacy[cell])
		var dest = object_cells.get(name)
		if dest != null and objects[dest].resource_path == "res://Objects/flag.tscn":
			var effect := Switch.Effect.SHOW if visibility.get(dest, true) else Switch.Effect.DISABLE
			actions[cell].append({"target": legacy[cell], "effect": effect})
	for entries in actions.values():
		for entry in entries:
			var path_value = entry.target
			entry.target = null
			var name := _sibling_name(path_value)
			if name.is_empty():
				continue
			if object_cells.has(name):
				entry.target = object_cells[name]
				var names: PackedStringArray = path_value.get_concatenated_names().split("/")
				entry.child = NodePath("/".join(names.slice(2)))
			elif name == "FloorLayers" and path_value.get_name_count() == 3 and str(path_value.get_name(2)) in TILES:
				entry.target = str(path_value.get_name(2))
	return {"layers": layers, "objects": objects, "visibility": visibility,
		"actions": actions, "camera_rect": camera_rect}

func _sibling_name(path: Variant) -> String:
	if not path is NodePath or path.is_absolute() or path.get_subname_count() != 0:
		return ""
	if path.get_name_count() < 2 or path.get_name(0) != &"..":
		return ""
	for i in range(1, path.get_name_count()):
		if path.get_name(i) in [&"..", &"."]:
			return ""
	return str(path.get_name(1))

static func restore_properties(data: Dictionary, instances: Dictionary, layers: Node) -> void:
	for cell in data.visibility:
		instances[cell].visible = data.visibility[cell]
	for cell in data.actions:
		var lever = instances[cell]
		lever.action_count = data.actions[cell].size()
		for i in lever.action_count:
			var entry: Dictionary = data.actions[cell][i]
			lever.actions[i].effect = entry.effect
			if entry.target is String:
				lever.actions[i].target = layers.get_node_or_null(entry.target)
			elif instances.has(entry.target):
				var target: Node = instances[entry.target]
				lever.actions[i].target = target if entry.child.is_empty() else target.get_node_or_null(entry.child)

func _known_instance(path: String) -> bool:
	for kind in ["Player", "Object"]:
		var folder := "Player" if kind == "Player" else "Objects"
		for item in ITEMS[kind]:
			if path == "res://%s/%s.tscn" % [folder, item.to_lower()]:
				return true
	return false

func _valid_tiles(key: String, bytes: PackedByteArray) -> bool:
	var probe := TileMapLayer.new()
	probe.tile_set = layers_root.get_node(key).tile_set
	probe.tile_map_data = bytes
	var valid := probe.tile_map_data == bytes
	for cell in probe.get_used_cells():
		if not BOARD.has_point(cell) or probe.get_cell_source_id(cell) != 0 or probe.get_cell_atlas_coords(cell) != TILES[key]:
			valid = false
			break
	probe.free()
	return valid


static func draft_reason(paths: Array) -> String:
	var missing := PackedStringArray()
	for role in ["Ghost", "Monkey"]:
		var count := paths.count("res://Player/%s.tscn" % role.to_lower())
		if count != 1:
			missing.append("exactly one " + role)
	if not paths.has("res://Objects/flag.tscn"):
		missing.append("at least one Flag")
	return "Requires " + ", ".join(missing) + "." if not missing.is_empty() else ""

static func feedback(instances: Array) -> String:
	var reason := draft_reason(instances.map(func(node): return node.scene_file_path))
	if reason.is_empty():
		return "Ready in Level Select."
	return "Draft — not in Level Select. " + reason + " Use Open to keep editing."
