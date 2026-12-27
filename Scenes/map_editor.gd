extends Node2D

const TILES := {
	"Floor": Vector2i.ZERO, "Wall": Vector2i(0, 3),
	"Bridge": Vector2i(0, 1), "Trap": Vector2i(1, 1),
}
const ITEMS := {
	"Floor": ["Floor", "Wall", "Bridge", "Trap"],
	"Object": ["Switch", "Flag", "Teleport", "Box", "Button", "Door", "Key", "Banana"],
	"Player": ["Ghost", "Monkey"],
}
const PANEL_HEIGHT := 208
const CELL := 16
const BOARD := Rect2i(0, 0, 19, 19)
const SIDE := BOARD.size.x * CELL
const LEVEL_DIR := "res://Scenes/Levels"

@onready var floor_layer: TileMapLayer = $FloorLayers/Floor
var palette := HBoxContainer.new()
var modes := HBoxContainer.new()
var overlay := Node2D.new()
var clear_button := Button.new()
var clear_dialog := ConfirmationDialog.new()
var save_button := Button.new()
var save_dialog := ConfirmationDialog.new()
var scene_name := LineEdit.new()
var save_error := Label.new()
var saved_dialog := AcceptDialog.new()
var open_button := Button.new()
var level_list := ItemList.new()
var current_path := ""
var current_hash := ""
var category := "Floor"
var brush := "Floor"
var rectangle := false
var drawing := false
var erasing := false
var start: Vector2i
var last: Vector2i
var occupied := {}
var scenes := {}

func _ready() -> void:
	# Only the running instance is edited. Keep template nodes out of gameplay.
	for node in [$Objects, $Ghost, $Monkey]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
		remove_child(node)
		node.free()
	# TileMap layers need a CanvasItem parent to inherit the board transform.
	var layers := Node2D.new()
	var template := $FloorLayers
	template.replace_by(layers)
	template.free()
	layers.name = "FloorLayers"
	for layer: TileMapLayer in layers.get_children():
		layer.clear()
		layer.collision_enabled = false
	$Camera2D.enabled = false
	overlay.z_index = 20
	add_child(overlay)
	overlay.draw.connect(_draw_grid)
	get_viewport().size_changed.connect(_resize)
	_resize()
	_build_toolbar()

func _resize() -> void:
	drawing = false
	var size := get_viewport_rect().size
	var available := size - Vector2(0, PANEL_HEIGHT)
	var zoom := maxf(0.001, minf(available.x, available.y) / SIDE)
	scale = Vector2.ONE * zoom
	position = (available - Vector2.ONE * SIDE * zoom) / 2 - floor_layer.position * zoom
	_layout_list()
	overlay.queue_redraw()

func _button(row: HBoxContainer, title: String, group: ButtonGroup, icon: Texture2D = null) -> Button:
	var button := Button.new()
	button.text = title
	button.toggle_mode = true
	button.button_group = group
	button.custom_minimum_size = Vector2(160, 72)
	button.add_theme_font_size_override("font_size", 26)
	button.add_theme_color_override("font_pressed_color", Color("79ffcf"))
	if icon:
		button.icon = icon
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 44)
	row.add_child(button)
	return button

func _build_toolbar() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	_build_level_controls(hud)
	var panel := PanelContainer.new()
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -PANEL_HEIGHT
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var rows := VBoxContainer.new()
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 16)
	panel.add_child(rows)
	var tabs := HBoxContainer.new()
	for row in [tabs, palette]:
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		rows.add_child(row)
	var group := ButtonGroup.new()
	for title in ITEMS:
		var tab := _button(tabs, title, group)
		tab.button_pressed = title == category
		tab.pressed.connect(_select_category.bind(title))
	tabs.add_child(modes)
	var tools := ButtonGroup.new()
	var paint := _button(modes, "Brush", tools)
	paint.button_pressed = true
	paint.pressed.connect(func(): rectangle = false)
	_button(modes, "Rectangle", tools).pressed.connect(func(): rectangle = true)
	_select_category(category)

func _build_level_controls(hud: CanvasLayer) -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Microsoft JhengHei", "Noto Sans CJK SC", "PingFang SC"])
	var ui_theme := Theme.new()
	ui_theme.default_font = font
	ui_theme.default_font_size = 26
	clear_button.theme = ui_theme
	clear_button.text = "Clear All"
	hud.add_child(clear_button)
	clear_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	clear_button.offset_left = -184
	clear_button.offset_right = -24
	clear_button.offset_top = 24
	clear_button.offset_bottom = 88

	clear_dialog.theme = ui_theme
	clear_dialog.title = "Clear All"
	clear_dialog.dialog_text = "Clear all terrain, objects, and characters?"
	clear_dialog.ok_button_text = "Clear All"
	clear_dialog.cancel_button_text = "Cancel"
	hud.add_child(clear_dialog)
	clear_button.pressed.connect(_confirm_clear)
	clear_dialog.confirmed.connect(_clear_all)
	_build_save_controls(hud, ui_theme)
	open_button.theme = ui_theme
	open_button.text = "Open"
	hud.add_child(open_button)
	open_button.position = Vector2(24, 24)
	open_button.size = Vector2(160, 64)
	open_button.pressed.connect(_toggle_list)
	level_list.theme = ui_theme
	level_list.position = Vector2(24, 100)
	level_list.hide()
	hud.add_child(level_list)
	level_list.item_activated.connect(_open_level)

func _layout_list() -> void:
	var margin := (get_viewport_rect().size.x - SIDE * scale.x) / 2
	level_list.size = Vector2(clampf(margin - 48, 160, 420), maxf(80, get_viewport_rect().size.y - PANEL_HEIGHT - 124))

func _toggle_list() -> void:
	drawing = false
	overlay.queue_redraw()
	if level_list.visible:
		level_list.hide()
		return
	level_list.clear()
	var files := DirAccess.get_files_at(LEVEL_DIR) if DirAccess.dir_exists_absolute(LEVEL_DIR) else PackedStringArray()
	files.sort()
	for file in files:
		if file.ends_with(".tscn") and not file.begins_with("."):
			level_list.add_item(file.get_basename())
			if LEVEL_DIR.path_join(file) == current_path:
				level_list.select(level_list.item_count - 1)
	if level_list.item_count == 0:
		level_list.add_item("No saved levels")
		level_list.set_item_disabled(0, true)
	level_list.show()

func _show_message(title: String, message: String) -> void:
	saved_dialog.title = title
	saved_dialog.dialog_text = message
	saved_dialog.popup_centered(Vector2i(640, 160))

func _open_level(index: int) -> void:
	if index < 0 or index >= level_list.item_count or level_list.is_item_disabled(index):
		return
	var path := LEVEL_DIR.path_join(level_list.get_item_text(index) + ".tscn")
	var checksum := FileAccess.get_sha256(path)
	var data := _read_level(path)
	if data.is_empty() or checksum.is_empty() or checksum != FileAccess.get_sha256(path):
		_show_message("Open Failed", "Could not open this level. The current layout is unchanged.")
		return
	drawing = false
	erasing = false
	_clear_all()
	for layer in $FloorLayers.get_children():
		layer.tile_map_data = data.layers[layer.name]
	for cell in data.objects:
		var source: PackedScene = data.objects[cell]
		var kind := "Player" if source.resource_path.begins_with("res://Player/") else "Object"
		_place(cell, source, kind)
	_link_level(path, checksum)
	level_list.hide()

func _link_level(path: String, checksum: String) -> void:
	current_path = path
	current_hash = checksum
	open_button.tooltip_text = "Editing " + path.get_file()

# Validate the entire saved layout before touching the live board.
func _read_level(path: String) -> Dictionary:
	var packed := ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not packed:
		return {}
	var state := packed.get_state()
	var layers := {}
	var objects := {}
	for i in state.get_node_count():
		var node_path := str(state.get_node_path(i)).trim_prefix("./")
		var source := state.get_node_instance(i)
		var props := {}
		for j in state.get_node_property_count(i):
			props[state.get_node_property_name(i, j)] = state.get_node_property_value(i, j)
		if node_path in [".", "FloorLayers"]:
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
	if layers.size() != TILES.size() or state.get_node_count() != 2 + layers.size() + objects.size():
		return {}
	return {"layers": layers, "objects": objects}

func _known_instance(path: String) -> bool:
	for kind in ["Player", "Object"]:
		var folder := "Player" if kind == "Player" else "Objects"
		for item in ITEMS[kind]:
			if path == "res://%s/%s.tscn" % [folder, item.to_lower()]:
				return true
	return false

func _valid_tiles(key: String, bytes: PackedByteArray) -> bool:
	var probe := TileMapLayer.new()
	probe.tile_set = $FloorLayers.get_node(key).tile_set
	probe.tile_map_data = bytes
	var valid := probe.tile_map_data == bytes
	for cell in probe.get_used_cells():
		if not BOARD.has_point(cell) or probe.get_cell_source_id(cell) != 0 or probe.get_cell_atlas_coords(cell) != TILES[key]:
			valid = false
			break
	probe.free()
	return valid

func _build_save_controls(hud: CanvasLayer, ui_theme: Theme) -> void:
	save_button.theme = ui_theme
	save_button.text = "Save Level"
	hud.add_child(save_button)
	save_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	save_button.offset_left = -380
	save_button.offset_right = -196
	save_button.offset_top = 24
	save_button.offset_bottom = 88
	save_button.pressed.connect(_prompt_save)

	save_dialog.theme = ui_theme
	save_dialog.title = "Save Level"
	save_dialog.ok_button_text = "Save"
	save_dialog.cancel_button_text = "Cancel"
	save_dialog.dialog_hide_on_ok = false
	hud.add_child(save_dialog)
	var fields := VBoxContainer.new()
	fields.custom_minimum_size.x = 540
	save_dialog.add_child(fields)
	var label := Label.new()
	label.text = "Scene Name"
	fields.add_child(label)
	scene_name.placeholder_text = "Enter a name without .tscn"
	scene_name.max_length = 64
	fields.add_child(scene_name)
	save_error.add_theme_color_override("font_color", Color("ff9999"))
	save_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(save_error)
	save_dialog.confirmed.connect(_save_level)
	save_dialog.register_text_enter(scene_name)
	saved_dialog.theme = ui_theme
	saved_dialog.title = "Level Saved"
	saved_dialog.dialog_autowrap = true
	hud.add_child(saved_dialog)

func _prompt_save() -> void:
	drawing = false
	erasing = false
	overlay.queue_redraw()
	if current_path != "":
		_write_level(current_path)
		return
	scene_name.clear()
	save_error.text = ""
	save_dialog.popup_centered()
	scene_name.grab_focus()

func _save_level() -> void:
	var title := scene_name.text.strip_edges()
	if title.is_empty():
		save_error.text = "Enter a scene name."
		return
	if not title.is_valid_filename() or "." in title or "@" in title or "%" in title:
		save_error.text = "Use a valid scene name without paths or periods."
		return
	var base := title.to_upper()
	var device := base.length() == 4 and base.left(3) in ["COM", "LPT"] and base.right(1) in "0123456789¹²³"
	if device or base in ["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"]:
		save_error.text = "Choose a different scene name."
		return
	var path := LEVEL_DIR.path_join(title + ".tscn")
	if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
		save_error.text = "That name is already in use. Choose another."
		return
	if DirAccess.make_dir_recursive_absolute(LEVEL_DIR) != OK:
		save_error.text = "Could not create the Levels folder."
		return
	_write_level(path)

func _write_level(path: String) -> void:
	var packed := _pack_level(path.get_file().get_basename())
	var temp := LEVEL_DIR.path_join(".save_%s.tscn" % ResourceUID.create_id())
	var error := ""
	if not packed or ResourceSaver.save(packed, temp) != OK:
		error = "Could not save the level. Check folder permissions."
	elif _read_level(temp).is_empty():
		error = "The saved layout could not be verified."
	elif current_path != "" and (path != current_path or current_hash.is_empty() or FileAccess.get_sha256(path) != current_hash):
		error = "The file changed on disk. Open it again before saving."
	elif current_path.is_empty() and FileAccess.file_exists(path):
		error = "That name is already in use. Choose another."
	elif DirAccess.rename_absolute(temp, path) != OK:
		error = "Could not replace the level file."
	if error:
		if FileAccess.file_exists(temp):
			DirAccess.remove_absolute(temp)
		if save_dialog.visible:
			save_error.text = error
		else:
			_show_message("Save Failed", error)
		return
	_link_level(path, FileAccess.get_sha256(path))
	level_list.hide()
	save_dialog.hide()
	_show_message("Level Saved", "Saved to " + path)

func _pack_level(title: String) -> PackedScene:
	var level := Node2D.new()
	level.name = title
	var layers := Node2D.new()
	layers.name = "FloorLayers"
	level.add_child(layers)
	layers.owner = level
	for layer: TileMapLayer in $FloorLayers.get_children():
		var copy: TileMapLayer = layer.duplicate(0)
		copy.collision_enabled = true
		layers.add_child(copy)
		copy.owner = level
	for preview in occupied.values():
		var source: PackedScene = load(preview.scene_file_path)
		var instance: Node2D = source.instantiate()
		instance.position = preview.position
		level.add_child(instance, true)
		instance.owner = level
	var packed := PackedScene.new()
	var result := packed.pack(level)
	level.free()
	return packed if result == OK else null

func _confirm_clear() -> void:
	drawing = false
	erasing = false
	overlay.queue_redraw()
	clear_dialog.popup_centered()

func _clear_all() -> void:
	for layer: TileMapLayer in $FloorLayers.get_children():
		layer.clear()
	for instance in occupied.values():
		instance.queue_free()
	occupied.clear()
	overlay.queue_redraw()

func _select_category(title: String) -> void:
	category = title
	modes.visible = category == "Floor"
	for child in palette.get_children():
		palette.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	brush = ITEMS[category][0]
	for item in ITEMS[category]:
		var icon: Texture2D
		if category == "Floor":
			var tile := AtlasTexture.new()
			tile.atlas = preload("res://Assets/tileMap.png")
			tile.region = Rect2(Vector2(TILES[item]) * CELL, Vector2.ONE * CELL)
			icon = tile
		else:
			var folder := "Objects" if category == "Object" else "Player"
			var scene: PackedScene = load("res://%s/%s.tscn" % [folder, item.to_lower()])
			scenes[item] = scene
			var sample := scene.instantiate()
			var sprite: Sprite2D = sample.get_node("Sprite2D")
			var frame := AtlasTexture.new()
			frame.atlas = sprite.texture
			frame.region = Rect2(Vector2(sprite.frame_coords) * sprite.get_rect().size, sprite.get_rect().size)
			icon = frame
			sample.free()
		var button := _button(palette, item, group, icon)
		button.button_pressed = item == brush
		button.pressed.connect(func(): brush = item)

func _inside(point: Vector2) -> bool:
	if open_button.get_global_rect().has_point(point) or (level_list.visible and level_list.get_global_rect().has_point(point)):
		return false
	var area := Rect2(Vector2.ZERO, get_viewport_rect().size - Vector2(0, PANEL_HEIGHT))
	if clear_button.get_global_rect().has_point(point) or save_button.get_global_rect().has_point(point):
		return false
	return area.has_point(point) and BOARD.has_point(_cell(point))

func _input(event: InputEvent) -> void:
	if clear_dialog.visible or save_dialog.visible or saved_dialog.visible:
		return
	var active_button := MOUSE_BUTTON_RIGHT if erasing else MOUSE_BUTTON_LEFT
	if event is InputEventMouseButton and event.button_index == active_button and not event.pressed:
		if drawing and _inside(event.position):
			_draw_to(_cell(event.position), true)
		drawing = false
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		overlay.queue_redraw()

func _cell(point: Vector2) -> Vector2i:
	return floor_layer.local_to_map(floor_layer.get_global_transform_with_canvas().affine_inverse() * point)

func _unhandled_input(event: InputEvent) -> void:
	if clear_dialog.visible or save_dialog.visible or saved_dialog.visible:
		return
	if event is InputEventMouseMotion and drawing:
		var mask := MOUSE_BUTTON_MASK_RIGHT if erasing else MOUSE_BUTTON_MASK_LEFT
		if not _inside(event.position) or not (event.button_mask & mask):
			drawing = false
		else:
			_draw_to(_cell(event.position), false)
	if event is InputEventMouseButton and event.pressed and not drawing:
		if event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] or not _inside(event.position):
			return
		erasing = event.button_index == MOUSE_BUTTON_RIGHT
		var opposite := MOUSE_BUTTON_MASK_LEFT if erasing else MOUSE_BUTTON_MASK_RIGHT
		if event.button_mask & opposite:
			return
		start = _cell(event.position)
		last = start
		if category == "Floor":
			drawing = true
			if not rectangle:
				_stamp(start)
		elif erasing:
			_remove_instance(start)
		elif not occupied.has(start):
			_place(start, scenes[brush], category)

func _place(cell: Vector2i, source: PackedScene, kind: String) -> void:
	var instance: Node2D = source.instantiate()
	instance.process_mode = Node.PROCESS_MODE_DISABLED
	instance.position = floor_layer.position + floor_layer.map_to_local(cell)
	add_child(instance)
	instance.set_meta("editor_category", kind)
	occupied[cell] = instance

func _remove_instance(cell: Vector2i) -> void:
	var instance: Node2D = occupied.get(cell)
	if instance and instance.get_meta("editor_category") == category:
		occupied.erase(cell)
		instance.queue_free()

func _stamp(cell: Vector2i) -> void:
	if not BOARD.has_point(cell):
		return
	var layer: TileMapLayer = $FloorLayers.get_node(brush)
	if erasing:
		layer.erase_cell(cell)
	else:
		layer.set_cell(cell, 0, TILES[brush])

func _bounds(cell: Vector2i) -> Rect2i:
	return Rect2i(start.min(cell), (cell - start).abs() + Vector2i.ONE)

func _draw_to(cell: Vector2i, released: bool) -> void:
	if rectangle:
		if released:
			var bounds := _bounds(cell)
			for x in range(bounds.position.x, bounds.end.x):
				for y in range(bounds.position.y, bounds.end.y):
					_stamp(Vector2i(x, y))
	else:
		var distance := (cell - last).abs()
		var steps := maxi(distance.x, distance.y)
		for i in range(1, steps + 1):
			_stamp(Vector2i(Vector2(last).lerp(cell, float(i) / steps).round()))
	last = cell

func _draw_grid() -> void:
	var origin := floor_layer.position
	var line := Color(1, 1, 1, 0.13)
	for i in range(BOARD.size.x + 1):
		var top := origin + Vector2(i * CELL, 0)
		var left := origin + Vector2(0, i * CELL)
		overlay.draw_line(top, top + Vector2(0, SIDE), line)
		overlay.draw_line(left, left + Vector2(SIDE, 0), line)
	var point := get_viewport().get_mouse_position()
	if _inside(point):
		var cell := _cell(point)
		var bounds := Rect2i(cell, Vector2i.ONE)
		if drawing and rectangle:
			bounds = _bounds(cell)
		var rect := Rect2(origin + Vector2(bounds.position) * CELL, Vector2(bounds.size) * CELL)
		overlay.draw_rect(rect, Color(0.3, 1, 0.8, 0.2))
		if drawing and rectangle:
			overlay.draw_rect(rect, Color.RED if erasing else Color.WHITE, false, 2.0)
		else:
			overlay.draw_rect(rect, Color.AQUAMARINE, false, 1.0)
