class_name BattleHUD
extends CanvasLayer
## Интерфейс боя: отряд, карточка активного бойца, инвентарь, журнал.

signal primary_pressed
signal secondary_pressed
signal crouch_pressed
signal dash_pressed
signal prepare_pressed
signal shoot_again_pressed
signal end_turn_pressed
signal replay_pressed
signal restart_pressed
signal menu_pressed
signal pause_pressed
signal next_pressed
signal item_pressed(item_id: String)
signal slot_assigned(slot_name: String, item_id: String)
signal inventory_closed
signal crate_take(item_id: String)
signal crate_put(item_id: String)

const C_TEXT := Color("d6e4e0")
const C_MUTED := Color("8c8578")
const C_AMBER := Color("f2a03d")
const C_RED := Color("d64533")
const C_BLUE := Color("5fa8d3")
const C_PANEL := Color(0.055, 0.07, 0.075, 0.92)


class DragIcon:
	extends TextureRect
	var item_id := ""

	func _get_drag_data(_pos: Vector2) -> Variant:
		var preview := TextureRect.new()
		preview.texture = texture
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.custom_minimum_size = Vector2(48, 48)
		preview.size = Vector2(48, 48)
		preview.modulate = Color(1, 1, 1, 0.9)
		set_drag_preview(preview)
		return {"item": item_id}


class DropGrid:
	extends GridContainer
	signal item_dropped(item_id: String)

	func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("item")

	func _drop_data(_pos: Vector2, data: Variant) -> void:
		item_dropped.emit(str(data["item"]))


class SlotBox:
	extends PanelContainer
	signal dropped(slot_name: String, item_id: String)
	var slot_name := ""

	func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("item")

	func _drop_data(_pos: Vector2, data: Variant) -> void:
		dropped.emit(slot_name, str(data["item"]))


var state: SimState
var banner: Label
var squad_box: VBoxContainer
var enemy_label: Label
var log_box: VBoxContainer
var hint: Label

var card_name: Label
var card_stats: Label
var armor_icon: TextureRect
var slot_primary: SlotBox
var slot_secondary: SlotBox
var hp_bar: ProgressBar
var btn_crouch: Button
var btn_dash: Button
var btn_inv: Button
var btn_end: Button
var btn_replay: Button
var replay_available := false
var btn_again: Button
var btn_menu: Button
var item_row: HBoxContainer

var inv_modal: Control
var inv_grid: GridContainer
var inv_title: Label
var crate_modal: Control
var crate_grid: DropGrid
var crate_inv_grid: DropGrid
var crate_title: Label

var overlay: Control
var overlay_title: Label
var overlay_text: Label
var next_btn: Button

var unit_rows: Dictionary = {}
var log_lines: Array[String] = []
var world_label: Label
var card_panel: PanelContainer
var card_title: Label
var card_body: RichTextLabel
var card_hp: ProgressBar


func setup(s: SimState) -> void:
	state = s
	for c in get_children():
		c.queue_free()
	log_lines.clear()
	unit_rows.clear()
	_build()
	refresh()


func _panel(color: Color = C_PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String, size: int = 14, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(text: String, color: Color = C_AMBER, w: float = 120.0, h: float = 40.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", Color("14181a"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(5)
	b.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = color.lightened(0.12)
	hover.set_corner_radius_all(5)
	b.add_theme_stylebox_override("hover", hover)
	var disabled := StyleBoxFlat.new()
	disabled.bg_color = color.darkened(0.55)
	disabled.set_corner_radius_all(5)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_color_override("font_disabled_color", Color(0.75, 0.8, 0.78, 0.45))
	return b


func _icon_button(glyph: String, tip: String, color: Color) -> Button:
	var b := Button.new()
	b.text = glyph
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(46, 40)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", Color("14181a"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(5)
	b.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = color.lightened(0.12)
	hover.border_color = Color("f2a03d")
	hover.set_border_width_all(2)
	hover.set_corner_radius_all(5)
	b.add_theme_stylebox_override("hover", hover)
	var disabled := StyleBoxFlat.new()
	disabled.bg_color = color.darkened(0.55)
	disabled.set_corner_radius_all(5)
	b.add_theme_stylebox_override("disabled", disabled)
	return b


func _icon(id: String) -> Texture2D:
	var path := "res://assets/icons/%s.png" % id
	if ResourceLoader.exists(path):
		return load(path)
	return null


func _icon_rect(id: String, size: int = 44) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = _icon(id)
	rect.custom_minimum_size = Vector2(size, size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# плашка хода
	var top := _panel()
	top.anchor_left = 0.5
	top.anchor_right = 0.5
	top.offset_left = -240
	top.offset_right = 240
	top.offset_top = 12
	top.offset_bottom = 62
	root.add_child(top)
	banner = _label("", 20)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(banner)

	# отряд
	var left := _panel()
	left.position = Vector2(16, 76)
	left.size = Vector2(300, 330)
	root.add_child(left)
	squad_box = VBoxContainer.new()
	squad_box.add_theme_constant_override("separation", 6)
	left.add_child(squad_box)

	var enemies := _panel(Color(0.05, 0.06, 0.065, 0.85))
	enemies.position = Vector2(16, 414)
	enemies.size = Vector2(300, 38)
	enemy_label = _label("", 12, C_MUTED)
	enemies.add_child(enemy_label)
	root.add_child(enemies)

	# журнал
	var right := _panel()
	right.position = Vector2(1120, 76)
	right.size = Vector2(464, 300)
	root.add_child(right)
	var rv := VBoxContainer.new()
	right.add_child(rv)
	rv.add_child(_label("ЖУРНАЛ", 11, C_MUTED))
	log_box = VBoxContainer.new()
	log_box.add_theme_constant_override("separation", 3)
	rv.add_child(log_box)

	# карточка активного бойца внизу
	_build_bottom_card(root)

	# инвентарь
	_build_inventory(root)

	# ящик
	_build_crate(root)

	var menu_btn := _icon_button("☰", "Меню / пауза (Esc)", Color("8fa39b"))
	menu_btn.anchor_left = 1.0
	menu_btn.anchor_right = 1.0
	menu_btn.offset_left = -66
	menu_btn.offset_right = -16
	menu_btn.offset_top = 14
	menu_btn.offset_bottom = 54
	menu_btn.pressed.connect(func(): pause_pressed.emit())
	root.add_child(menu_btn)

	# карточка наведения
	_build_hover_card(root)

	# результат
	_build_overlay(root)

	world_label = Label.new()
	world_label.visible = false
	world_label.add_theme_font_size_override("font_size", 15)
	world_label.add_theme_color_override("font_color", C_TEXT)
	world_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	world_label.add_theme_constant_override("outline_size", 4)
	world_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(world_label)

	hint = _label("ЛКМ — идти · клик по врагу — атака · клик по союзнику — выбрать · Esc — пауза", 12, C_MUTED)
	hint.position = Vector2(20, 878)
	root.add_child(hint)

	_ignore_mouse(root)


func _build_bottom_card(root: Control) -> void:
	var card := _panel(Color(0.05, 0.062, 0.068, 0.97))
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = -470
	card.offset_right = 470
	card.offset_top = -150
	card.offset_bottom = -14
	root.add_child(card)

	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	card.add_child(h)

	# левая часть: имя, броня, HP
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	left.add_theme_constant_override("separation", 4)
	h.add_child(left)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	left.add_child(name_row)
	card_name = _label("", 18)
	name_row.add_child(card_name)
	armor_icon = _icon_rect("", 48)
	name_row.add_child(armor_icon)

	card_stats = _label("", 12, C_MUTED)
	left.add_child(card_stats)

	hp_bar = ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(0, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.18, 0.18)
	bg.set_corner_radius_all(3)
	hp_bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_BLUE
	fill.set_corner_radius_all(3)
	hp_bar.add_theme_stylebox_override("fill", fill)
	left.add_child(hp_bar)

	# слоты
	slot_primary = SlotBox.new()
	slot_primary.slot_name = "primary"
	slot_primary.custom_minimum_size = Vector2(214, 62)
	slot_primary.dropped.connect(func(slot, item): slot_assigned.emit(slot, item))
	slot_primary.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			primary_pressed.emit())
	h.add_child(slot_primary)

	slot_secondary = SlotBox.new()
	slot_secondary.slot_name = "secondary"
	slot_secondary.custom_minimum_size = Vector2(214, 62)
	slot_secondary.dropped.connect(func(slot, item): slot_assigned.emit(slot, item))
	slot_secondary.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			secondary_pressed.emit())
	h.add_child(slot_secondary)

	# действия-иконки
	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	h.add_child(actions)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	actions.add_child(row1)
	btn_crouch = _icon_button("▼", "Присесть / встать (действие)", Color("9ec7a8"))
	btn_crouch.pressed.connect(func(): crouch_pressed.emit())
	row1.add_child(btn_crouch)
	btn_dash = _icon_button("»", "Рывок: +3 шага (нельзя в приседе)", Color("9ec7a8"))
	btn_dash.pressed.connect(func(): dash_pressed.emit())
	row1.add_child(btn_dash)
	var btn_prep := _icon_button("◎", "Подготовка: выстрел по врагу в зоне", Color("b8a26a"))
	btn_prep.pressed.connect(func(): prepare_pressed.emit())
	row1.add_child(btn_prep)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	actions.add_child(row2)
	btn_inv = _icon_button("▣", "Инвентарь (I)", Color("b8a26a"))
	btn_inv.pressed.connect(func(): show_inventory())
	row2.add_child(btn_inv)
	btn_end = _icon_button("⏭", "Конец хода (Пробел)", Color("d8b06a"))
	btn_end.pressed.connect(func(): end_turn_pressed.emit())
	row2.add_child(btn_end)
	btn_replay = _icon_button("↺", "Повторить прошлый раунд", Color("8fb3c7"))
	btn_replay.pressed.connect(func(): replay_pressed.emit())
	btn_replay.disabled = true
	row2.add_child(btn_replay)


func _build_inventory(root: Control) -> void:
	inv_modal = Control.new()
	inv_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	inv_modal.visible = false
	root.add_child(inv_modal)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	inv_modal.add_child(dim)

	var panel := _panel(Color(0.07, 0.085, 0.09, 0.99))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -350
	panel.offset_right = 350
	panel.offset_top = -220
	panel.offset_bottom = 220
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	inv_modal.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	inv_title = _label("ИНВЕНТАРЬ", 20, C_AMBER)
	inv_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(inv_title)
	var close := _button("Закрыть", C_RED, 110, 34)
	close.pressed.connect(func():
		hide_inventory()
		inventory_closed.emit())
	head.add_child(close)
	inv_grid = GridContainer.new()
	inv_grid.columns = 6
	inv_grid.add_theme_constant_override("h_separation", 10)
	inv_grid.add_theme_constant_override("v_separation", 10)
	v.add_child(inv_grid)
	v.add_child(_label("Перетащи предмет в слот внизу", 11, C_MUTED))


func _build_crate(root: Control) -> void:
	crate_modal = Control.new()
	crate_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	crate_modal.visible = false
	root.add_child(crate_modal)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.03, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	crate_modal.add_child(dim)
	var panel := _panel(Color(0.07, 0.085, 0.09, 0.99))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -420
	panel.offset_right = 420
	panel.offset_top = -230
	panel.offset_bottom = 230
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	crate_modal.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	crate_title = _label("ЯЩИК", 20, C_AMBER)
	crate_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(crate_title)
	var close := _button("Закрыть", C_RED, 110, 34)
	close.pressed.connect(func(): hide_crate())
	head.add_child(close)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	v.add_child(cols)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(360, 0)
	cols.add_child(left)
	left.add_child(_label("В ЯЩИКЕ", 11, C_MUTED))
	crate_grid = DropGrid.new()
	crate_grid.columns = 4
	crate_grid.mouse_filter = Control.MOUSE_FILTER_STOP
	crate_grid.add_theme_constant_override("h_separation", 8)
	crate_grid.add_theme_constant_override("v_separation", 8)
	crate_grid.item_dropped.connect(func(item: String): crate_put.emit(item))
	left.add_child(crate_grid)

	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(360, 0)
	cols.add_child(right)
	right.add_child(_label("У ПЕРСОНАЖА", 11, C_MUTED))
	crate_inv_grid = DropGrid.new()
	crate_inv_grid.columns = 4
	crate_inv_grid.mouse_filter = Control.MOUSE_FILTER_STOP
	crate_inv_grid.add_theme_constant_override("h_separation", 8)
	crate_inv_grid.add_theme_constant_override("v_separation", 8)
	crate_inv_grid.item_dropped.connect(func(item: String): crate_take.emit(item))
	right.add_child(crate_inv_grid)
	v.add_child(_label("Перетаскивай предметы между ящиком и инвентарём — каждое перемещение стоит дополнительного действия", 10, C_MUTED))


func _crate_icon(id: String, to_crate: bool) -> Control:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 2)
	var icon := DragIcon.new()
	icon.item_id = id
	icon.texture = _icon(id)
	icon.custom_minimum_size = Vector2(64, 64)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.add_child(icon)
	cell.add_child(_label(_short(id), 10, C_MUTED))
	return cell


func show_crate(cell: Vector2i, items: Array, player_items: Array) -> void:
	crate_modal.visible = true
	crate_title.text = "ЯЩИК · %d" % cell.x + ":" + str(cell.y)
	for c in crate_grid.get_children():
		c.queue_free()
	for c in crate_inv_grid.get_children():
		c.queue_free()
	for it in items:
		crate_grid.add_child(_crate_icon(str(it), true))
	for it in player_items:
		crate_inv_grid.add_child(_crate_icon(str(it.id), false))


func hide_crate() -> void:
	if crate_modal:
		crate_modal.visible = false


func crate_visible() -> bool:
	return crate_modal != null and crate_modal.visible


func _build_hover_card(root: Control) -> void:
	card_panel = _panel(Color(0.06, 0.075, 0.08, 0.96))
	card_panel.anchor_left = 1.0
	card_panel.anchor_right = 1.0
	card_panel.offset_left = -480
	card_panel.offset_right = -16
	card_panel.offset_top = 400
	card_panel.offset_bottom = 690
	card_panel.visible = false
	root.add_child(card_panel)
	var v := VBoxContainer.new()
	card_panel.add_child(v)
	card_title = _label("", 18, C_AMBER)
	v.add_child(card_title)
	card_hp = ProgressBar.new()
	card_hp.show_percentage = false
	card_hp.custom_minimum_size = Vector2(0, 10)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.15, 0.18, 0.18)
	card_hp.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = C_RED
	card_hp.add_theme_stylebox_override("fill", fill)
	v.add_child(card_hp)
	card_body = RichTextLabel.new()
	card_body.bbcode_enabled = true
	card_body.fit_content = true
	card_body.scroll_active = false
	card_body.custom_minimum_size = Vector2(420, 120)
	card_body.add_theme_font_size_override("normal_font_size", 13)
	card_body.add_theme_color_override("default_color", C_TEXT)
	card_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(card_body)


func _build_overlay(root: Control) -> void:
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	root.add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.045, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(dim)
	var panel := _panel(Color(0.07, 0.09, 0.095, 0.98))
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -240
	panel.offset_right = 240
	panel.offset_top = -160
	panel.offset_bottom = 170
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	overlay_title = _label("", 28, C_AMBER)
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(overlay_title)
	overlay_text = _label("", 14)
	overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(overlay_text)
	next_btn = _button("Следующая миссия", Color("6fbf8f"), 320, 44)
	next_btn.pressed.connect(func(): next_pressed.emit())
	next_btn.visible = false
	v.add_child(next_btn)
	var again := _button("Сыграть ещё раз", C_AMBER, 320, 44)
	again.pressed.connect(func(): restart_pressed.emit())
	v.add_child(again)
	var menu := _button("В главное меню", Color("8fa39b"), 320, 44)
	menu.pressed.connect(func(): menu_pressed.emit())
	v.add_child(menu)


func _ignore_mouse(node: Node) -> void:
	for c in node.get_children():
		if c is Button or c is ProgressBar or c is SlotBox or c is DragIcon:
			continue
		if c is Control:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ignore_mouse(c)


func refresh() -> void:
	if state == null:
		return
	var u := state.current_unit()
	var team := "ВАШ ХОД" if u.get("team", "") == "player" else "ХОД ВРАГА"
	var prep := " · подготовлен" if not u.get("prepared", {}).is_empty() else ""
	banner.text = "%s · %s · раунд %d%s" % [team, u.get("name", "—"), state.turn_count, prep]

	_rebuild_squad(u.get("id", ""))
	enemy_label.text = "Врагов осталось: %d" % state.alive_units("enemy").size()

	var is_player: bool = u.get("team", "") == "player" and state.phase == "combat"
	card_name.text = u.get("name", "—")
	var armor_id := str(u.get("armor_id", "light_armor"))
	var armor_name: String = {"officer_uniform": "Officer uniform", "light_armor": "Light armor",
		"medium_armor": "Medium armor", "heavy_armor": "Heavy armor"}.get(armor_id, armor_id)
	card_stats.text = "Броня: %s (%d) · ход %d · HP %d/%d · инв. %d/%d" % [
		armor_name, int(u.get("armor", 0)), int(u.get("move", 5)),
		int(u.get("hp", 0)), int(u.get("max_hp", 1)),
		state.inventory_used(u), state.inventory_capacity(u)]
	armor_icon.texture = _icon(armor_id)
	hp_bar.max_value = maxf(1, float(u.get("max_hp", 1)))
	hp_bar.value = float(u.get("hp", 0))

	_fill_slot(slot_primary, state.weapon_of(u, "primary"), "Основное", not state.can_use_primary(u), state.attack_range(u, "primary"))
	slot_primary.modulate = Color(0.55, 0.55, 0.55, 1.0) if not state.can_use_primary(u) else Color.WHITE
	_fill_slot(slot_secondary, state.weapon_of(u, "secondary"), "Дополнительное", u.get("secondary_used", false), state.attack_range(u, "secondary"))

	btn_crouch.text = "▲" if u.get("crouched", false) else "▼"
	btn_crouch.tooltip_text = "Встать (действие)" if u.get("crouched", false) else "Присесть (действие)"
	btn_crouch.disabled = not is_player or u.get("secondary_used", false)
	btn_dash.disabled = not is_player or (u.get("crouched", false) and not state.dash_active) or (u.get("secondary_used", false) and not state.dash_active)
	btn_dash.text = "↺" if state.dash_active else "»"
	btn_dash.tooltip_text = "Отменить рывок" if state.dash_active else "Рывок: +3 шага (нельзя в приседе)"
	btn_end.disabled = false
	if btn_replay != null:
		btn_replay.disabled = not replay_available
	btn_inv.disabled = not is_player



func show_world_label(pos: Vector2, text: String, color: Color) -> void:
	if world_label == null:
		return
	world_label.visible = true
	world_label.text = text
	world_label.add_theme_color_override("font_color", color)
	world_label.position = pos + Vector2(10, -34)


func hide_world_label() -> void:
	if world_label:
		world_label.visible = false


func _short(id: String) -> String:
	return {"medkit": "Апт", "grenade": "Граната", "shield": "Щит"}.get(id, id)


func _rebuild_squad(current_id: String) -> void:
	for c in squad_box.get_children():
		c.queue_free()
	unit_rows.clear()
	for id in ["officer", "medic", "heavy", "sniper"]:
		if not state.units.has(id):
			continue
		var u: Dictionary = state.units[id]
		var row := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.16, 0.15, 0.9) if id == current_id else Color(0, 0, 0, 0)
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(6)
		row.add_theme_stylebox_override("panel", sb)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		row.add_child(v)

		var head := HBoxContainer.new()
		v.add_child(head)
		var nm := _label(u.name, 14, C_AMBER if id == current_id else C_TEXT)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(nm)
		var spent := not state.has_actions(u)
		head.add_child(_label("—" if spent else "•", 12, C_RED if spent else C_MUTED))

		var hp := ProgressBar.new()
		hp.max_value = maxf(1, float(u.max_hp))
		hp.value = float(u.hp)
		hp.show_percentage = false
		hp.custom_minimum_size = Vector2(0, 8)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.15, 0.18, 0.18)
		bg.set_corner_radius_all(3)
		hp.add_theme_stylebox_override("background", bg)
		var fill := StyleBoxFlat.new()
		fill.bg_color = C_AMBER if id == current_id else C_BLUE
		fill.set_corner_radius_all(3)
		hp.add_theme_stylebox_override("fill", fill)
		v.add_child(hp)

		squad_box.add_child(row)
		unit_rows[id] = row
	_ignore_mouse(squad_box)


func set_pending(mode: String) -> void:
	for pair in [[slot_primary, "primary"], [slot_secondary, "secondary"]]:
		var box: SlotBox = pair[0]
		var on: bool = mode == pair[1] or (pair[1] == "primary" and mode == "primary_area")
		if box == null:
			continue
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.14, 0.11, 0.05, 0.95) if on else Color(0.09, 0.11, 0.11, 0.9)
		sb.border_color = Color("f2a03d") if on else Color(0.2, 0.25, 0.23)
		sb.set_border_width_all(2 if on else 1)
		sb.set_corner_radius_all(5)
		sb.set_content_margin_all(6)
		box.add_theme_stylebox_override("panel", sb)


func set_replay_available(v: bool) -> void:
	replay_available = v
	if btn_replay != null:
		btn_replay.disabled = not v


func set_replay_active(v: bool) -> void:
	if btn_replay == null:
		return
	btn_replay.text = "■" if v else "↺"
	btn_replay.tooltip_text = "Остановить повтор" if v else "Повторить прошлый раунд"
	btn_replay.disabled = v or not replay_available


func _fill_slot(box: SlotBox, w: Dictionary, caption: String, used: bool, reach: int = -1) -> void:
	for c in box.get_children():
		c.queue_free()
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 54)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var id := str(w.get("id", ""))
	var icon := _icon_rect(id, 52)
	icon.position = Vector2(6, 2)
	icon.size = Vector2(52, 52)
	holder.add_child(icon)
	var nm := _label(str(w.get("name", w.get("id", "пусто"))), 13, C_TEXT)
	nm.position = Vector2(66, 4)
	holder.add_child(nm)
	var dmg := str(w.get("damage", ""))
	var sub := caption + (" · " + dmg if dmg != "" and dmg != "<null>" else "")
	if reach > 0:
		sub += " · %d кл." % reach
	sub += " · использовано" if used else ""
	var sub_label := _label(sub, 10, C_MUTED)
	sub_label.position = Vector2(66, 30)
	holder.add_child(sub_label)
	box.add_child(holder)


func add_log(text: String) -> void:
	log_lines.push_front(text)
	if log_lines.size() > 9:
		log_lines.resize(9)
	for c in log_box.get_children():
		c.queue_free()
	for line in log_lines:
		var l := _label("• " + line, 11, C_TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		log_box.add_child(l)


func show_card(u: Dictionary, s: SimState, preview: Dictionary = {}) -> void:
	if u.is_empty():
		hide_card()
		return
	card_panel.visible = true
	var team := "СВОЙ" if u.get("team", "") == "player" else "ВРАГ"
	card_title.text = "%s · %s" % [u.get("name", "?"), team]
	card_hp.max_value = maxf(1, float(u.get("max_hp", 1)))
	card_hp.value = float(u.get("hp", 0))
	var w := s.weapon_of(u, "primary")
	var sec := s.weapon_of(u, "secondary")
	var lines: Array[String] = []
	lines.append("HP [b]%d/%d[/b] · броня [b]%d[/b] · движение [b]%d[/b]" % [int(u.hp), int(u.max_hp), int(u.armor), int(u.move)])
	if not w.is_empty():
		lines.append("Оружие: %s — %s" % [str(w.get("name", w.get("id", "?"))), str(w.get("damage", "—"))])
	if not sec.is_empty():
		lines.append("Доп.: %s — %s" % [str(sec.get("name", sec.get("id", "?"))), str(sec.get("damage", "—"))])
	var states: Array[String] = []
	if u.get("crouched", false):
		states.append("присед")
	if u.get("dying", false):
		states.append("умирает")
	if u.get("healing_icon", false):
		states.append("иконка лечения")
	if u.get("team", "") == "enemy" and not u.get("active", true):
		states.append("не активен")
	if states.size() > 0:
		lines.append("Состояние: " + ", ".join(states))
	if not preview.is_empty():
		lines.append("")
		lines.append("[color=#f2a03d]Шанс урона: [b]%d%%[/b] · урон %d–%d (ср. %.1f)[/color]" % [
			int(round(float(preview.get("chance", 0.0)) * 100.0)),
			int(preview.get("min_pos", preview.get("min", 0))), int(preview.get("max", 0)),
			float(preview.get("avg", 0.0))])
		if u.get("team", "") == "enemy":
			var hp := int(u.hp)
			var lo: int = maxi(0, hp - int(preview.get("max", 0)))
			var hi: int = maxi(0, hp - int(preview.get("min_pos", 0)))
			lines.append("HP после попадания: [b]%d[/b] → %d…%d" % [hp, lo, hi])
	card_body.text = "\n".join(lines)


func hide_card() -> void:
	if card_panel:
		card_panel.visible = false


func show_inventory() -> void:
	if inv_modal == null:
		return
	inv_modal.visible = true
	var cu := state.current_unit()
	inv_title.text = "ИНВЕНТАРЬ · %s · %d/%d" % [cu.get("name", ""),
		state.inventory_used(cu), state.inventory_capacity(cu)]
	for c in inv_grid.get_children():
		c.queue_free()
	var u := state.current_unit()
	for it in u.get("items", []):
		var id := str(it.id)
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var icon := DragIcon.new()
		icon.item_id = id
		icon.texture = _icon(id)
		icon.custom_minimum_size = Vector2(72, 72)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.add_child(icon)
		cell.add_child(_label("%s ×%d" % [_short(id), int(it.count)], 10, C_MUTED))
		inv_grid.add_child(cell)


func hide_inventory() -> void:
	if inv_modal:
		inv_modal.visible = false


func inventory_visible() -> bool:
	return inv_modal != null and inv_modal.visible


func show_result(won: bool, detail: String = "", has_next: bool = false) -> void:
	overlay.visible = true
	if next_btn:
		next_btn.visible = has_next
	overlay_title.text = "СТАНЦИЯ ЗАЧИЩЕНА" if won else "ОТРЯД ПОГИБ"
	overlay_title.add_theme_color_override("font_color", C_AMBER if won else C_RED)
	overlay_text.text = detail


func hide_result() -> void:
	overlay.visible = false


func result_visible() -> bool:
	return overlay != null and overlay.visible


func set_hint(text: String) -> void:
	if hint:
		hint.text = text
