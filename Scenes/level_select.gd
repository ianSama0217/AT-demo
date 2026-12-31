extends Control

const SAVE := "user://level_order.cfg"
const PAGE_SIZE := 20
const Layout = preload("res://Scenes/level_layout.gd")
const CustomLevel = preload("res://Scenes/custom_level.gd")


var levels: Array[String] = []
var page := 0
var editing := false
var grid := GridContainer.new()
var edit := Button.new()
var previous := Button.new()
var following := Button.new()
var status := Label.new()

func _ready() -> void:
	var available: Array[String] = []
	var drafts := PackedStringArray()
	if DirAccess.dir_exists_absolute(Layout.LEVEL_DIR):
		var template := preload("res://Scenes/level_design.tscn").instantiate()
		var reader := Layout.new(template.get_node("FloorLayers"))
		var files := DirAccess.get_files_at(Layout.LEVEL_DIR)
		# Exported scenes can appear as .remap files on disk.
		for resource in ResourceLoader.list_directory(Layout.LEVEL_DIR):
			if resource.ends_with(".tscn") and resource not in files:
				files.append(resource)
		for file in files:
			if file.begins_with(".") or not file.ends_with(".tscn"):
				continue
			var path := Layout.LEVEL_DIR.path_join(file)
			var reason := _draft_reason(reader.read(path))
			if reason.is_empty():
				available.append(path)
			else:
				drafts.append(file.get_basename() + ": " + reason)
		template.free()
	available.sort_custom(_before)
	var config := ConfigFile.new()
	if config.load(SAVE) == OK:
		for path in config.get_value("levels", "order", []):
			if path in available:
				levels.append(path)
				available.erase(path)
	levels.append_array(available)

	var background := ColorRect.new()
	background.color = Color("22252b")
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var title := Label.new()
	title.text = "Level Select"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	add_child(title)
	title.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	title.position.y = 46
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 30)
	add_child(grid)
	grid.set_anchors_preset(PRESET_CENTER)
	grid.position = size / 2 - Vector2(460, 360)
	_button(edit, "Edit", Vector2(size.x - 210, 44), PRESET_TOP_RIGHT)
	edit.pressed.connect(_toggle_edit)
	_button(previous, "<", size / 2 + Vector2(-260, 388), PRESET_CENTER)
	_button(following, ">", size / 2 + Vector2(120, 388), PRESET_CENTER)
	previous.pressed.connect(_turn.bind(-1))
	following.pressed.connect(_turn.bind(1))
	add_child(status)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 26)
	status.set_anchors_and_offsets_preset(PRESET_CENTER)
	status.position = size / 2 + Vector2(-450, 470)
	status.size = Vector2(900, 40)
	_refresh()

	if levels.is_empty():
		status.text = "No playable levels. Save a level in Level Design."
		status.position.y = size.y / 2
		edit.hide()
	if not drafts.is_empty():
		status.tooltip_text = "Not in Level Select. Open in Level Design to edit:\n" + "\n".join(drafts)
		status.mouse_filter = MOUSE_FILTER_STOP
		if not levels.is_empty():
			status.text = "Drafts skipped: %d (hover for details)" % drafts.size()
		else:
			status.text += "\n" + drafts[0]

func _number(path: String) -> String:
	var title := path.get_file().get_basename()
	var digits := title.substr(6).strip_edges()
	if title.left(6).to_lower() == "level " and not digits.is_empty() and digits.is_valid_int() and digits[0] not in ["+", "-"]:
		return digits
	return ""

func _before(a: String, b: String) -> bool:
	var left := _number(a)
	var right := _number(b)
	if left.is_empty() != right.is_empty():
		return right.is_empty()
	if left.to_int() != right.to_int():
		return left.to_int() < right.to_int()
	return a.naturalnocasecmp_to(b) < 0

func _draft_reason(data: Dictionary) -> String:
	if data.is_empty():
		return "Invalid level layout."
	return Layout.draft_reason(data.objects.values().map(func(source): return source.resource_path))

func _play(path: String) -> void:
	var template := preload("res://Scenes/level_design.tscn").instantiate()
	var data := Layout.new(template.get_node("FloorLayers")).read(path)
	template.free()
	var reason := _draft_reason(data)
	if not reason.is_empty():
		status.text = "Open in Level Design. " + reason
		return
	CustomLevel.layout = data
	get_tree().change_scene_to_file("res://Scenes/custom_level.tscn")

func _button(button: Button, caption: String, point: Vector2, preset: LayoutPreset) -> void:
	button.text = caption
	button.add_theme_font_size_override("font_size", 32)
	add_child(button)
	button.set_anchors_preset(preset)
	button.size = Vector2(140, 68)
	button.position = point

func _toggle_edit() -> void:
	editing = not editing
	edit.text = "Done" if editing else "Edit"
	_refresh()

func _turn(delta: int) -> void:
	page += delta
	_refresh()

func _refresh() -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var start := page * PAGE_SIZE
	for index in range(start, mini(start + PAGE_SIZE, levels.size())):
		var tile := LevelTile.new()
		tile.tooltip_text = levels[index].get_file().get_basename()
		tile.text = _number(levels[index])
		if tile.text.is_empty():
			tile.text = tile.tooltip_text.left(6)
			tile.add_theme_font_size_override("font_size", 30)
		else:
			tile.add_theme_font_size_override("font_size", 54)
		tile.custom_minimum_size = Vector2(160, 160)
		tile.add_theme_color_override("font_color", Color.WHITE)
		var style := StyleBoxFlat.new()
		style.bg_color = Color("686b70")
		style.border_color = Color("46494e")
		style.set_border_width_all(5)
		tile.add_theme_stylebox_override("normal", style)
		style = style.duplicate()
		style.bg_color = Color("85898e")
		tile.add_theme_stylebox_override("hover", style)
		if editing:
			tile.drag_index = index
			tile.mouse_default_cursor_shape = CURSOR_DRAG

			tile.moved.connect(_move)
		else:
			tile.pressed.connect(_play.bind(levels[index]))
		grid.add_child(tile)
	previous.visible = levels.size() > PAGE_SIZE
	following.visible = previous.visible
	previous.disabled = page == 0
	following.disabled = start + PAGE_SIZE >= levels.size()
	status.text = "Drag to reorder" if editing else ""
	if previous.visible:
		status.text += "   %d / %d" % [page + 1, ceili(float(levels.size()) / PAGE_SIZE)]

func _move(source: int, target: int) -> void:
	var path := levels[source]
	levels.remove_at(source)
	levels.insert(target, path)
	var config := ConfigFile.new()
	config.set_value("levels", "order", levels)
	_refresh()
	if config.save(SAVE) != OK:
		status.text = "Could not save level order"

class LevelTile extends Button:
	signal moved(source: int, target: int)
	var drag_index := -1

	func _get_drag_data(_point: Vector2) -> Variant:
		if drag_index < 0:
			return null
		var preview := duplicate(0) as Button
		preview.modulate.a = 0.8
		set_drag_preview(preview)
		return drag_index

	func _can_drop_data(_point: Vector2, data: Variant) -> bool:
		return drag_index >= 0 and data is int and data != drag_index

	func _drop_data(_point: Vector2, data: Variant) -> void:
		moved.emit(data, drag_index)
