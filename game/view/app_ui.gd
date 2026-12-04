class_name AppUI
extends CanvasLayer
## Все экраны вне боя: меню, настройки, механики, выбор уровня, пауза.

signal new_game_pressed
signal continue_pressed
signal levels_pressed
signal editor_pressed
signal settings_pressed
signal mechanics_pressed
signal quit_pressed
signal level_chosen(map_id: String)
signal resume_pressed
signal save_pressed
signal load_pressed
signal menu_pressed
signal restart_pressed

const C_BG := Color("14181a")
const C_PANEL := Color(0.07, 0.085, 0.09, 0.98)
const C_TEXT := Color("d6e4e0")
const C_MUTED := Color("8c8578")
const C_AMBER := Color("f2a03d")
const C_GREEN := Color("6fbf8f")
const C_RED := Color("d64533")

var menu_screen: Control
var settings_screen: Control
var mechanics_screen: Control
var levels_screen: Control
var pause_screen: Control
var continue_label := ""
var back_target := "menu"


func _ready() -> void:
	layer = 20
	_build_menu()
	_build_settings()
	_build_mechanics()
	_build_levels()
	_build_pause()
	show_menu()


# ---------- helpers ----------

func _panel(color: Color = C_PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _label(text: String, size: int = 15, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, color: Color = C_AMBER, w: float = 320.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 46)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", Color("14181a"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(6)
	b.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = color.lightened(0.12)
	hover.set_corner_radius_all(6)
	b.add_theme_stylebox_override("hover", hover)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = color.darkened(0.15)
	pressed.set_corner_radius_all(6)
	b.add_theme_stylebox_override("pressed", pressed)
	return b


func _screen(name: String) -> Control:
	var c := Control.new()
	c.name = name
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.visible = false
	add_child(c)
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.add_child(bg)
	return c


func _hide_all() -> void:
	menu_screen.visible = false
	settings_screen.visible = false
	mechanics_screen.visible = false
	levels_screen.visible = false
	pause_screen.visible = false


# ---------- menu ----------

func _build_menu() -> void:
	menu_screen = _screen("Menu")
	var title := _label("INSECTICIDE", 64, C_TEXT)
	title.position = Vector2(120, 120)
	menu_screen.add_child(title)

	var sub := _label("тактический шутер на станции, захваченной насекомыми", 18, C_MUTED)
	sub.position = Vector2(124, 200)
	menu_screen.add_child(sub)

	var box := VBoxContainer.new()
	box.position = Vector2(120, 280)
	box.add_theme_constant_override("separation", 12)
	menu_screen.add_child(box)

	var b_new := _button("Новая игра")
	b_new.pressed.connect(func(): new_game_pressed.emit())
	box.add_child(b_new)

	var b_cont := _button("Продолжить", C_GREEN)
	b_cont.pressed.connect(func(): continue_pressed.emit())
	box.add_child(b_cont)
	continue_label = "b_continue"

	var b_levels := _button("Выбор уровня", Color("8fa39b"))
	b_levels.pressed.connect(func(): levels_pressed.emit())
	box.add_child(b_levels)

	var b_editor := _button("Редактор уровней", Color("b8a26a"))
	b_editor.pressed.connect(func(): editor_pressed.emit())
	box.add_child(b_editor)

	var b_mech := _button("Механики", Color("8fa39b"))
	b_mech.pressed.connect(func(): mechanics_pressed.emit())
	box.add_child(b_mech)

	var b_set := _button("Настройки", Color("8fa39b"))
	b_set.pressed.connect(func(): settings_pressed.emit())
	box.add_child(b_set)

	var b_quit := _button("Выход", C_RED)
	b_quit.pressed.connect(func(): quit_pressed.emit())
	box.add_child(b_quit)

	var hint := _label("ЛКМ — идти · ЛКМ по врагу — атака · 1/2 — режимы · C — присед · Пробел — конец хода · F2 — редактор", 13, C_MUTED)
	hint.position = Vector2(120, 820)
	menu_screen.add_child(hint)


func show_menu() -> void:
	_hide_all()
	menu_screen.visible = true
	_update_continue()


func _update_continue() -> void:
	var btn := _find_button(menu_screen, "Продолжить")
	if btn:
		btn.disabled = not Saves.has_save()


func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for c in node.get_children():
		var r := _find_button(c, text)
		if r:
			return r
	return null


# ---------- settings ----------

func _build_settings() -> void:
	settings_screen = _screen("Settings")
	settings_screen.add_child(_label("НАСТРОЙКИ", 40, C_TEXT))
	settings_screen.get_child(1).position = Vector2(120, 80)

	var panel := _panel()
	panel.position = Vector2(120, 170)
	panel.size = Vector2(760, 600)
	settings_screen.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	panel.add_child(v)

	v.add_child(_label("ЗВУК", 18, C_AMBER))
	v.add_child(_slider_row("Общая громкость", "audio", "master", 0.0, 1.0, 0.01))
	v.add_child(_slider_row("Музыка", "audio", "music", 0.0, 1.0, 0.01))
	v.add_child(_slider_row("Эффекты", "audio", "sfx", 0.0, 1.0, 0.01))

	v.add_child(_label("ГРАФИКА", 18, C_AMBER))
	v.add_child(_check_row("Полный экран", "graphics", "fullscreen"))
	v.add_child(_check_row("Вертикальная синхронизация", "graphics", "vsync"))
	v.add_child(_check_row("Тени", "graphics", "shadows"))
	v.add_child(_option_row("Сглаживание", "graphics", "msaa", ["Выкл", "2×", "4×"], [0, 2, 4]))

	v.add_child(_label("УПРАВЛЕНИЕ", 18, C_AMBER))
	var keys := _label("ЛКМ — движение/атака · 1 — атака · 2 — действие · C — присед · Пробел — конец хода", 13, C_MUTED)
	v.add_child(keys)
	var keys2 := _label("WASD — камера · колесо — зум · Q/E — поворот · F2 — редактор · Esc — пауза", 13, C_MUTED)
	v.add_child(keys2)

	var back := _button("Назад", Color("8fa39b"))
	back.pressed.connect(func(): show_screen(back_target))
	back.position = Vector2(120, 800)
	settings_screen.add_child(back)


func _slider_row(title: String, group: String, key: String, mn: float, mx: float, step: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := _label(title, 14, C_TEXT)
	l.custom_minimum_size = Vector2(240, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = float(Settings.get_value(group, key, mn))
	s.custom_minimum_size = Vector2(300, 24)
	var value_label := _label("%d%%" % int(s.value * 100), 13, C_MUTED)
	s.value_changed.connect(func(v):
		Settings.set_value(group, key, v)
		value_label.text = "%d%%" % int(v * 100))
	row.add_child(s)
	row.add_child(value_label)
	return row


func _check_row(title: String, group: String, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := _label(title, 14, C_TEXT)
	l.custom_minimum_size = Vector2(240, 0)
	row.add_child(l)
	var c := CheckButton.new()
	c.button_pressed = bool(Settings.get_value(group, key, false))
	c.toggled.connect(func(v): Settings.set_value(group, key, v))
	row.add_child(c)
	return row


func _option_row(title: String, group: String, key: String, items: Array, values: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := _label(title, 14, C_TEXT)
	l.custom_minimum_size = Vector2(240, 0)
	row.add_child(l)
	var o := OptionButton.new()
	for i in items.size():
		o.add_item(items[i], values[i])
	var cur = Settings.get_value(group, key, values[0])
	for i in values.size():
		if values[i] == cur:
			o.select(i)
	o.item_selected.connect(func(idx): Settings.set_value(group, key, values[idx]))
	row.add_child(o)
	return row


# ---------- mechanics ----------

func _build_mechanics() -> void:
	mechanics_screen = _screen("Mechanics")
	var title := _label("МЕХАНИКИ", 40, C_TEXT)
	title.position = Vector2(120, 80)
	mechanics_screen.add_child(title)

	var sub := _label("Изменения применяются сразу и сохраняются между запусками", 14, C_MUTED)
	sub.position = Vector2(124, 132)
	mechanics_screen.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(120, 170)
	scroll.size = Vector2(900, 600)
	mechanics_screen.add_child(scroll)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size = Vector2(880, 0)
	scroll.add_child(box)

	for group in Tuning.groups():
		box.add_child(_label(str(group.label).to_upper(), 18, C_AMBER))
		for p in group.params:
			box.add_child(_param_row(p))
		box.add_child(HSeparator.new())

	var reset := _button("Сбросить всё", Color("b8a26a"), 240)
	reset.pressed.connect(func():
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tunables_override.json"))
		Tuning.clear_overrides()
		_rebuild_mechanics())
	reset.position = Vector2(1040, 700)
	mechanics_screen.add_child(reset)

	var back := _button("Назад", Color("8fa39b"))
	back.pressed.connect(func(): show_screen(back_target))
	back.position = Vector2(1040, 760)
	mechanics_screen.add_child(back)


var mechanics_box: VBoxContainer


func _param_row(p: Dictionary) -> Control:
	var meta: Dictionary = p.meta
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := _label(str(meta.get("label", p.id)), 14, C_TEXT)
	l.custom_minimum_size = Vector2(280, 0)
	l.tooltip_text = str(meta.get("description", ""))
	row.add_child(l)

	var type := str(meta.get("type", "int"))
	if type == "float" or type == "int":
		var s := HSlider.new()
		s.min_value = float(meta.get("min", 0))
		s.max_value = float(meta.get("max", 10))
		s.step = float(meta.get("step", 1 if type == "int" else 0.1))
		s.value = float(Tuning.get_f(str(p.id), 0.0) if type == "float" else Tuning.get_i(str(p.id), 0))
		s.custom_minimum_size = Vector2(360, 24)
		var val := _label(_fmt(s.value, type), 13, C_MUTED)
		s.value_changed.connect(func(v):
			if type == "int":
				Tuning.set_override(str(p.id), int(v))
			else:
				Tuning.set_override(str(p.id), v)
			Tuning.save_override()
			val.text = _fmt(v, type))
		row.add_child(s)
		row.add_child(val)
	elif type == "bool":
		var c := CheckButton.new()
		c.button_pressed = bool(Tuning.get_i(str(p.id), 0) != 0)
		c.toggled.connect(func(v):
			Tuning.set_override(str(p.id), 1 if v else 0)
			Tuning.save_override())
		row.add_child(c)
	else:
		row.add_child(_label(str(Tuning.all().get(str(p.id), "")), 13, C_MUTED))
	return row


func _fmt(v: float, type: String) -> String:
	return str(int(round(v))) if type == "int" else "%.2f" % v


func _rebuild_mechanics() -> void:
	mechanics_screen.queue_free()
	_build_mechanics()
	mechanics_screen.visible = true


func show_mechanics() -> void:
	_hide_all()
	mechanics_screen.visible = true


# ---------- levels ----------

func _build_levels() -> void:
	levels_screen = _screen("Levels")
	var title := _label("УРОВНИ", 40, C_TEXT)
	title.position = Vector2(120, 80)
	levels_screen.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(120, 160)
	scroll.size = Vector2(700, 640)
	levels_screen.add_child(scroll)
	var box := VBoxContainer.new()
	box.name = "List"
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	var back := _button("Назад", Color("8fa39b"))
	back.pressed.connect(show_menu)
	back.position = Vector2(880, 760)
	levels_screen.add_child(back)


func show_levels() -> void:
	_hide_all()
	levels_screen.visible = true
	var box: VBoxContainer = levels_screen.find_child("List", true, false)
	for c in box.get_children():
		c.queue_free()
	for id in ContentDB.maps:
		var def: Dictionary = ContentDB.maps[id]
		var size: Array = def.get("size", [0, 0])
		var enemies: int = def.get("markers", {}).get("enemy_spawns", []).size()
		var b := _button("%s  ·  %d×%d · врагов %d" % [id, int(size[0]), int(size[1]), enemies], Color("8fa39b"), 640)
		b.pressed.connect(func(): level_chosen.emit(id))
		box.add_child(b)


# ---------- pause ----------

func _build_pause() -> void:
	pause_screen = _screen("Pause")
	var panel := _panel()
	panel.position = Vector2(600, 240)
	panel.size = Vector2(400, 420)
	pause_screen.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(_label("ПАУЗА", 28, C_AMBER))

	var b_resume := _button("Продолжить", C_GREEN)
	b_resume.pressed.connect(func(): resume_pressed.emit())
	v.add_child(b_resume)

	var b_save := _button("Сохранить", Color("8fa39b"))
	b_save.pressed.connect(func(): save_pressed.emit())
	v.add_child(b_save)

	var b_load := _button("Загрузить", Color("8fa39b"))
	b_load.pressed.connect(func(): load_pressed.emit())
	v.add_child(b_load)

	var b_settings := _button("Настройки", Color("8fa39b"))
	b_settings.pressed.connect(func(): settings_pressed.emit())
	v.add_child(b_settings)

	var b_restart := _button("Начать заново", Color("b8a26a"))
	b_restart.pressed.connect(func(): restart_pressed.emit())
	v.add_child(b_restart)

	var b_menu := _button("В главное меню", C_RED)
	b_menu.pressed.connect(func(): menu_pressed.emit())
	v.add_child(b_menu)


func show_pause() -> void:
	pause_screen.visible = true


func hide_pause() -> void:
	pause_screen.visible = false


func show_settings(from: String = "menu") -> void:
	back_target = from
	_hide_all()
	settings_screen.visible = true


func hide_all() -> void:
	_hide_all()

func show_screen(name: String) -> void:
	match name:
		"menu": show_menu()
		"settings": show_settings()
		"mechanics": show_mechanics()
		"levels": show_levels()
		"pause": pause_screen.visible = true
