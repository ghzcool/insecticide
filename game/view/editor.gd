class_name LevelEditor
extends CanvasLayer
## Редактор: кисти, объекты, враги, сохранение нескольких карт, загрузка, очистка.

signal play_requested(map_id: String)
signal saved(map_id: String)
signal closed
signal menu_requested

const C_TEXT := Color("d6e4e0")
const C_MUTED := Color("8c8578")
const C_AMBER := Color("f2a03d")
const C_RED := Color("d64533")
const C_BLUE := Color("5fa8d3")
const C_GREEN := Color("6fbf8f")

const ENEMIES := [
	["●", "Таракан", "enemy_large_cockroach"],
	["●", "Оса", "enemy_large_wasp"],
	["●", "Паук", "enemy_large_spider"],
	["●", "Муравей", "enemy_large_ant"],
	["●", "Богомол", "enemy_huge_mantis"],
	["●", "Птицеед", "enemy_huge_birdeater"],
	["●", "Шершень", "enemy_huge_hornet"],
	["●", "Клоп", "enemy_huge_bug"],
	["●", "Улей", "enemy_hive"],
	["●", "Случайный мелкий", "enemy_small_spawner"],
	["●", "Случайный крупный", "enemy_medium_spawner"],
]

const GROUPS := [
	["ПОЛ", [
		["▦", "Доска", "floor_deck"],
		["▩", "Решётка", "floor_grate"],
		["▨", "Разметка", "floor_hazard"],
		["▤", "Плитка", "floor_tile"],
		["▥", "Кровь", "floor_blood"],
		["▦", "Офис", "floor_office"],
		["▦", "Лаборатория", "floor_lab"],
		["▦", "Док", "floor_dock"],
		["▦", "Склад", "floor_cargo"],
		["·", "Пусто", "floor_void"],
	]],
	["СТЕНЫ", [
		["▮", "Панель", "wall_panel"],
		["▯", "Аварийная", "wall_hazard"],
		["▭", "Дверь", "wall_door"],
		["▮", "Тёмная", "wall_dark"],
		["▯", "Светлая", "wall_light"],
		["▏", "Тонкая", "wall_thin"],
	]],
	["ОБЪЕКТЫ", [
		["■", "Ящик", "prop_crate"],
		["▣", "Бочка", "prop_barrel"],
		["▬", "Стол", "prop_table"],
		["▮", "Шкаф", "prop_cabinet"],
		["▤", "Консоль", "prop_console"],
		["▧", "Генератор", "prop_generator"],
		["▣", "Лут: оружие", "prop_loot_weapon"],
		["▣", "Лут: броня", "prop_loot_armor"],
		["▬", "Стул", "prop_chair"],
		["▮", "Колба", "prop_tank"],
		["■", "Штабель", "prop_crate_stack"],
		["═", "Трубы", "prop_pipes"],
	]],
	["ВРАГИ", ENEMIES],
	["МАРКЕРЫ", [
		["●", "Старт", "marker_start"],
		["●", "Выход", "marker_exit"],
		["●", "Лут", "marker_loot"],
		["●", "Эвакуация", "marker_extraction"],
	]],
]

var grid: Grid
var world: WorldView
var brush := "floor_deck"
var markers: Dictionary = {"start": [], "enemy": [], "exit": [], "loot": [], "extraction": [], "hive": []}
var enemy_kind: Dictionary = {}
var marker_nodes: Array[Node3D] = []
var status: Label
var brush_label: Label
var map_name := "editor_map"
var buttons: Array[Button] = []
var list_box: VBoxContainer
var selected_cell := Vector2i(-1, -1)
var selection_marker: MeshInstance3D
var confirm_ui: Control
var save_dialog: Control
var name_edit: LineEdit
var save_error: Label
var load_dialog: Control
var load_list: VBoxContainer
var overwrite_ui: Control
var pending_name := ""
var saved_signature := ""
var has_source := false


func setup(g: Grid, w: WorldView, def: Dictionary = {}, map_id: String = "editor_map") -> void:
	grid = g
	world = w
	map_name = map_id
	markers = {"start": [], "enemy": [], "exit": [], "loot": [], "extraction": [], "hive": []}
	enemy_kind.clear()
	if not def.is_empty():
		_load_markers(def)
	_build()
	_refresh_markers()
	_sync_stats()
	has_source = not def.is_empty()
	saved_signature = _signature()


func _load_markers(def: Dictionary) -> void:
	var m: Dictionary = def.get("markers", {})
	for cell in m.get("player_start", []):
		markers.start.append(Vector2i(int(cell[0]), int(cell[1])))
	var kinds: Array = m.get("enemy_kinds", [])
	var ei := 0
	for cell in m.get("enemy_spawns", []):
		var c := Vector2i(int(cell[0]), int(cell[1]))
		markers.enemy.append(c)
		enemy_kind[c] = str(kinds[ei]) if ei < kinds.size() else "large_cockroach"
		ei += 1
	for cell in m.get("exit", []):
		markers.exit.append(Vector2i(int(cell[0]), int(cell[1])))
	for cell in m.get("loot_large", []):
		markers.loot.append(Vector2i(int(cell[0]), int(cell[1])))
	for cell in m.get("extraction", []):
		markers.extraction.append(Vector2i(int(cell[0]), int(cell[1])))
	for cell in m.get("hive", []):
		markers.hive.append(Vector2i(int(cell[0]), int(cell[1])))


func _panel(color := Color(0.05, 0.062, 0.068, 0.96)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _style(color: Color, border := Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(4)
	if border.a > 0:
		sb.border_color = border
		sb.set_border_width_all(2)
	return sb


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var panel := _panel()
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 16
	panel.offset_right = 332
	panel.offset_top = 70
	panel.offset_bottom = -16
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)

	brush_label = Label.new()
	brush_label.add_theme_font_size_override("font_size", 15)
	brush_label.add_theme_color_override("font_color", C_AMBER)
	v.add_child(brush_label)

	status = Label.new()
	status.add_theme_font_size_override("font_size", 9)
	status.add_theme_color_override("font_color", C_MUTED)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)

	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 4)
	list_box.custom_minimum_size = Vector2(280, 0)
	scroll.add_child(list_box)

	for group in GROUPS:
		var gl := Label.new()
		gl.text = str(group[0])
		gl.add_theme_font_size_override("font_size", 10)
		gl.add_theme_color_override("font_color", C_MUTED)
		list_box.add_child(gl)
		for entry in group[1]:
			list_box.add_child(_entry(str(entry[0]), str(entry[1]), str(entry[2])))

	list_box.add_child(HSeparator.new())
	list_box.add_child(_entry("✕", "Стереть (ПКМ)", "erase", true))
	list_box.add_child(_entry("◻", "Выделить", "select", true))

	var rot := _small("↻ 90°", "rotate", Color("b8a26a"))
	v.add_child(rot)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	v.add_child(row1)
	row1.add_child(_small("Сохранить", "save", Color("d8b06a")))
	row1.add_child(_small("Загрузить", "load", Color("8fa39b")))

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	v.add_child(row2)
	row2.add_child(_small("Играть", "play", C_GREEN))

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 6)
	v.add_child(row3)
	row3.add_child(_small("В меню", "menu", Color("8fa39b")))
	row3.add_child(_small("Стереть всё", "clear", C_RED))

	_build_confirm(root)
	_build_save_dialog(root)
	_build_load_dialog(root)
	_build_overwrite(root)
	_refresh_buttons()


func _build_confirm(root: Control) -> void:
	confirm_ui = Control.new()
	confirm_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm_ui.visible = false
	root.add_child(confirm_ui)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm_ui.add_child(dim)
	var panel := _panel(Color(0.07, 0.085, 0.09, 0.99))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -220
	panel.offset_right = 220
	panel.offset_top = -80
	panel.offset_bottom = 90
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm_ui.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var l := Label.new()
	l.text = "Стереть всю карту?"
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", C_TEXT)
	v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var yes := _small("Да, стереть", "clear_yes", C_RED)
	yes.custom_minimum_size = Vector2(180, 34)
	row.add_child(yes)
	var no := _small("Отмена", "clear_no", Color("8fa39b"))
	no.custom_minimum_size = Vector2(180, 34)
	row.add_child(no)


func _build_save_dialog(root: Control) -> void:
	save_dialog = Control.new()
	save_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	save_dialog.visible = false
	root.add_child(save_dialog)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	save_dialog.add_child(dim)
	var panel := _panel(Color(0.07, 0.085, 0.09, 0.99))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -260
	panel.offset_right = 260
	panel.offset_top = -110
	panel.offset_bottom = 120
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	save_dialog.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var l := Label.new()
	l.text = "Имя уровня"
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", C_TEXT)
	v.add_child(l)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = "например, Склады"
	name_edit.custom_minimum_size = Vector2(0, 34)
	v.add_child(name_edit)
	save_error = Label.new()
	save_error.add_theme_font_size_override("font_size", 11)
	save_error.add_theme_color_override("font_color", C_RED)
	v.add_child(save_error)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var ok := _small("Сохранить", "save_ok", Color("d8b06a"))
	ok.custom_minimum_size = Vector2(170, 34)
	row.add_child(ok)
	var cancel := _small("Отмена", "save_cancel", Color("8fa39b"))
	cancel.custom_minimum_size = Vector2(170, 34)
	row.add_child(cancel)


func _build_load_dialog(root: Control) -> void:
	load_dialog = Control.new()
	load_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	load_dialog.visible = false
	root.add_child(load_dialog)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	load_dialog.add_child(dim)
	var panel := _panel(Color(0.07, 0.085, 0.09, 0.99))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -280
	panel.offset_right = 280
	panel.offset_top = -240
	panel.offset_bottom = 240
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	load_dialog.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var l := Label.new()
	l.text = "Загрузить уровень"
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", C_TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	var close := _small("Закрыть", "load_cancel", C_RED)
	close.custom_minimum_size = Vector2(110, 30)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 380)
	v.add_child(scroll)
	load_list = VBoxContainer.new()
	load_list.add_theme_constant_override("separation", 4)
	load_list.custom_minimum_size = Vector2(520, 0)
	scroll.add_child(load_list)


func _build_overwrite(root: Control) -> void:
	overwrite_ui = Control.new()
	overwrite_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	overwrite_ui.visible = false
	root.add_child(overwrite_ui)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overwrite_ui.add_child(dim)
	var panel := _panel(Color(0.07, 0.085, 0.09, 0.99))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -240
	panel.offset_right = 240
	panel.offset_top = -90
	panel.offset_bottom = 100
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	overwrite_ui.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var l := Label.new()
	l.text = "Уровень с таким именем уже есть. Перезаписать?"
	l.add_theme_font_size_override("font_size", 16)
	l.add_theme_color_override("font_color", C_TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var yes := _small("Перезаписать", "ow_yes", C_RED)
	yes.custom_minimum_size = Vector2(180, 34)
	row.add_child(yes)
	var no := _small("Отмена", "ow_no", Color("8fa39b"))
	no.custom_minimum_size = Vector2(180, 34)
	row.add_child(no)


func _entry(glyph: String, text: String, action: String, small := false) -> Button:
	var b := Button.new()
	b.text = "%s  %s" % [glyph, text]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(270, 30)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color("14181a"))
	b.set_meta("action", action)
	b.pressed.connect(func(): _choose(action))
	buttons.append(b)
	return b


func _small(text: String, action: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(132, 30)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color("14181a"))
	b.add_theme_stylebox_override("normal", _style(color))
	b.pressed.connect(func(): _choose(action))
	return b


func _choose(action: String) -> void:
	match action:
		"save":
			_open_save()
		"save_cancel":
			save_dialog.visible = false
		"save_ok":
			_do_save()
		"ow_yes":
			_commit_save()
		"ow_no":
			overwrite_ui.visible = false
		"load":
			_open_load()
		"load_cancel":
			load_dialog.visible = false
		"play":
			if save_dialog.visible:
				return
			play_or_save()
		"menu":
			menu_requested.emit()
		"rotate":
			if selected_cell != Vector2i(-1, -1):
				world.rotate_prop(selected_cell)
				_sync_stats()
		"clear":
			confirm_ui.visible = true
		"clear_no":
			confirm_ui.visible = false
		"clear_yes":
			confirm_ui.visible = false
			_clear_all()
		_:
			if action.begins_with("load:"):
				_load_level(action.substr(5))
				return
			brush = action
			_refresh_buttons()


func _refresh_buttons() -> void:
	for b in buttons:
		var act := str(b.get_meta("action", ""))
		var on := act == brush
		b.add_theme_stylebox_override("normal", _style(C_AMBER if on else Color("8fa39b"), C_AMBER if on else Color(0, 0, 0, 0)))
	brush_label.text = "РЕДАКТОР · " + _label_by_action(brush)


func _label_by_action(action: String) -> String:
	for group in GROUPS:
		for e in group[1]:
			if str(e[2]) == action:
				return str(e[1])
	if action == "erase":
		return "Стереть"
	if action == "select":
		return "Выделить"
	return action


func hover(cell: Vector2i) -> void:
	if not grid.is_inside(cell):
		world.set_hover(Vector2i(-1, -1), C_AMBER)
		return
	var occupied := grid.blocked.has(cell) or grid.props.has(cell) or _marker_at(cell) != ""
	world.set_hover(cell, C_RED if occupied else C_AMBER)


func _marker_at(cell: Vector2i) -> String:
	for kind in markers:
		if markers[kind].has(cell):
			return kind
	return ""


func paint(cell: Vector2i, secondary: bool = false) -> void:
	if not grid.is_inside(cell):
		return
	if secondary or brush == "erase":
		_erase(cell)
		return

	if brush == "select":
		selected_cell = cell
		if selection_marker != null:
			selection_marker.queue_free()
		selection_marker = MeshInstance3D.new()
		var q := BoxMesh.new()
		q.size = Vector3(0.8, 0.02, 0.8)
		selection_marker.mesh = q
		var m := StandardMaterial3D.new()
		m.albedo_color = C_GREEN
		m.emission_enabled = true
		m.emission = C_GREEN
		m.emission_energy_multiplier = 0.8
		selection_marker.material_override = m
		selection_marker.position = world.cell_pos(cell) + Vector3(0, 0.07, 0)
		world.add_child(selection_marker)
		return

	if brush.begins_with("enemy_"):
		var kind := brush.substr(6)
		if kind == "hive":
			if markers.hive.has(cell):
				markers.hive.erase(cell)
			else:
				if markers.hive.size() < 6:
					markers.hive.append(cell)
		else:
			for c in markers.enemy:
				if c == cell:
					markers.enemy.erase(c)
					break
			markers.enemy.append(cell)
			enemy_kind[cell] = kind
		_refresh_markers()
		_sync_stats()
		return

	if brush.begins_with("marker_"):
		var kind2 := brush.substr(7)
		for k in markers:
			markers[k].erase(cell)
		markers[kind2].append(cell)
		_refresh_markers()
		_sync_stats()
		return

	if brush == "floor_void":
		world.remove_prop(cell)
		world.set_wall(cell, false)
		world.set_floor_kind(cell, "void")
	elif brush.begins_with("floor_"):
		world.remove_prop(cell)
		world.set_floor_kind(cell, brush)
	elif brush.begins_with("wall_"):
		world.set_wall(cell, true, brush.substr(5))
	elif brush.begins_with("prop_"):
		world.set_prop(cell, brush.substr(5))
	_sync_stats()


func _erase(cell: Vector2i) -> void:
	world.remove_prop(cell)
	world.set_wall(cell, false)
	world.set_floor_kind(cell, "void")
	for kind in markers:
		markers[kind].erase(cell)
	enemy_kind.erase(cell)
	_refresh_markers()
	_sync_stats()


func _clear_all() -> void:
	for cell in grid.cells():
		world.remove_prop(cell)
		world.set_wall(cell, false)
		world.set_floor_kind(cell, "void")
	for kind in markers:
		markers[kind].clear()
	enemy_kind.clear()
	if selection_marker != null:
		selection_marker.queue_free()
		selection_marker = null
	selected_cell = Vector2i(-1, -1)
	map_name = ""
	has_source = false
	_refresh_markers()
	_sync_stats()


func _refresh_markers() -> void:
	for n in marker_nodes:
		n.queue_free()
	marker_nodes.clear()
	var colors := {"start": C_BLUE, "enemy": C_RED, "exit": C_GREEN, "loot": C_AMBER, "extraction": C_GREEN, "hive": Color("8a5a3a")}
	for kind in markers:
		for cell in markers[kind]:
			var m := MeshInstance3D.new()
			var quad := BoxMesh.new()
			quad.size = Vector3(0.62, 0.03, 0.62)
			m.mesh = quad
			var mat := StandardMaterial3D.new()
			mat.albedo_color = colors[kind]
			mat.emission_enabled = true
			mat.emission = colors[kind]
			mat.emission_energy_multiplier = 0.4
			m.material_override = mat
			m.position = world.cell_pos(cell) + Vector3(0, 0.05, 0)
			world.add_child(m)
			marker_nodes.append(m)


func _sync_stats() -> void:
	var walkable := 0
	for y in grid.height:
		for x in grid.width:
			if grid.is_walkable(Vector2i(x, y)):
				walkable += 1
	var problems: Array[String] = []
	if markers.start.is_empty():
		problems.append("нет старта")
	if markers.enemy.is_empty():
		problems.append("нет врагов")
	if markers.extraction.is_empty() and markers.exit.is_empty():
		problems.append("нет выхода")
	status.text = "%s · %d×%d · объектов %d · враги %d · %s" % [
		map_name if map_name != "" else "(без имени)", grid.width, grid.height,
		grid.props.size(), markers.enemy.size(),
		("проблемы: " + ", ".join(problems)) if problems.size() > 0 else "карта валидна"]


func _sanitize(nm: String) -> String:
	var out := ""
	for ch in nm.strip_edges():
		if ch.is_valid_identifier() or ch == " " or ch == "-" or ch.is_valid_int():
			out += ch
	return out.strip_edges().replace(" ", "_")


func _open_save() -> void:
	name_edit.text = map_name
	save_error.text = ""
	name_edit.set_meta("then_play", false)
	save_dialog.visible = true
	name_edit.grab_focus()


func request_save() -> void:
	_open_save()


func play_or_save() -> void:
	if would_play_directly():
		play_requested.emit(map_name)
		return
	_open_save_for_play()


func is_clean() -> bool:
	return _is_clean()


func would_play_directly() -> bool:
	return has_source and map_name != "" and _is_clean() and ContentDB.maps.has(map_name)


func _open_save_for_play() -> void:
	name_edit.text = map_name
	save_error.text = ""
	save_dialog.visible = true
	name_edit.grab_focus()
	name_edit.set_meta("then_play", true)


func _do_save() -> void:
	var nm := _sanitize(name_edit.text)
	if nm == "":
		save_error.text = "Имя не может быть пустым"
		return
	pending_name = nm
	if FileAccess.file_exists("user://maps/%s.json" % nm) and nm != map_name:
		overwrite_ui.visible = true
		return
	_commit_save()


func _commit_save() -> void:
	map_name = pending_name
	var id := save_map()
	if id == "":
		return
	if overwrite_ui:
		overwrite_ui.visible = false
	save_dialog.visible = false
	if name_edit.get_meta("then_play", false):
		name_edit.set_meta("then_play", false)
		play_requested.emit(id)


func _open_load() -> void:
	for c in load_list.get_children():
		c.queue_free()
	var ids: Array[String] = []
	var dir := DirAccess.open("user://maps")
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".json"):
				ids.append(f.get_basename())
	for id in ContentDB.maps:
		var key := str(id)
		if not ids.has(key) and (key.begins_with("station") or key == "test_room" or key == "example_warehouse"):
			ids.append(key)
	ids.sort()
	for id in ids:
		var def: Dictionary = ContentDB.maps.get(id, {})
		var size: Array = def.get("size", [0, 0])
		var enemies: int = def.get("markers", {}).get("enemy_spawns", []).size()
		var b := Button.new()
		b.text = "%s  ·  %d×%d · врагов %d" % [id, int(size[0]), int(size[1]), enemies]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(500, 32)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Color("14181a"))
		b.add_theme_stylebox_override("normal", _style(Color("8fa39b")))
		b.pressed.connect(func(): _load_level(id))
		load_list.add_child(b)
	load_dialog.visible = true


func _load_level(id: String) -> void:
	var def: Dictionary = ContentDB.maps.get(id, {})
	if def.is_empty():
		return
	grid.from_map_into(def)
	world.build_from_grid()
	markers = {"start": [], "enemy": [], "exit": [], "loot": [], "extraction": [], "hive": []}
	enemy_kind.clear()
	_load_markers(def)
	map_name = id
	if selection_marker != null:
		selection_marker.queue_free()
		selection_marker = null
	selected_cell = Vector2i(-1, -1)
	_refresh_markers()
	_sync_stats()
	has_source = true
	saved_signature = _signature()
	load_dialog.visible = false


func save_map() -> String:
	if map_name == "":
		status.text = "сначала задайте имя уровня"
		return ""
	var def := _build_def()
	var path := "user://maps/%s.json" % map_name
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://maps"))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		status.text = "не удалось сохранить " + path
		return ""
	f.store_string(JSON.stringify(def, "  "))
	f.close()
	ContentDB.maps[map_name] = def
	has_source = true
	saved_signature = _signature()
	saved.emit(map_name)
	_sync_stats()
	return map_name


func _build_def() -> Dictionary:
	var rows: Array[String] = []
	for y in grid.height:
		var row := ""
		for x in grid.width:
			var c := Vector2i(x, y)
			if grid.void_cells.has(c):
				row += " "
			elif grid.blocked.has(c) and not grid.props.has(c):
				var kind := str(grid.wall_kind.get(c, "panel"))
				row += {"panel": "#", "hazard": "H", "door": "D", "dark": "K", "light": "L", "thin": "t"}.get(kind, "#")
			else:
				var f := str(grid.floor_kind.get(c, "floor_deck"))
				row += {"floor_grate": "=", "floor_hazard": "!", "floor_tile": "T", "floor_blood": "B", "floor_office": "O", "floor_lab": "Y", "floor_dock": "C", "floor_cargo": "G"}.get(f, ".")
		rows.append(row)

	var props: Array = []
	for cell in grid.props:
		props.append({"cell": [cell.x, cell.y], "type": grid.props[cell], "rot": int(grid.props_rot.get(cell, 0))})

	return {
		"id": map_name,
		"zone": "editor",
		"seed": 1234,
		"size": [grid.width, grid.height],
		"terrain": rows,
		"props": props,
		"markers": {
			"player_start": _arr(markers.start, 4),
			"enemy_spawns": _arr(markers.enemy),
			"enemy_kinds": _enemy_kinds(),
			"exit": _arr(markers.exit),
			"loot_large": _arr(markers.loot),
			"extraction": _arr(markers.extraction),
			"hive": _arr(markers.hive),
		},
	}


func _signature() -> String:
	return JSON.stringify(_build_def())


func _is_clean() -> bool:
	return saved_signature != "" and _signature() == saved_signature


func _arr(cells: Array, min_count: int = 0) -> Array:
	var out: Array = []
	for c in cells:
		out.append([c.x, c.y])
	while out.size() < min_count and not cells.is_empty():
		out.append([cells[0].x, cells[0].y])
	return out


func _enemy_kinds() -> Array:
	var out: Array = []
	for cell in markers.enemy:
		out.append(str(enemy_kind.get(cell, "large_cockroach")))
	return out
