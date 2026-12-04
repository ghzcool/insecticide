extends Node3D
## Витрина всех 3D-слотов: заглушки или GLB из res://assets/models.
## Запуск: tools/preview_models.bat
## Скриншот: godot --path game res://view/models_preview.tscn -- --shot=C:/abs/path.png

const COLS := 8
const GAP_X := 2.4
const GAP_Z := 2.6
const LABEL_Y := 2.0


func _ready() -> void:
	DisplayServer.window_set_title("Insecticide — модели")
	_build_environment()
	_build_floor()
	_build_models()
	_build_camera()
	_build_ui()
	var shot := _arg_value("--shot=")
	if shot != "":
		await _take_shot(shot)


func _arg_value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b1012")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("2a3438")
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, 140, 0)
	fill.light_energy = 0.45
	add_child(fill)


func _build_floor() -> void:
	var rows := ceili(ModelLibrary.slots().size() / float(COLS))
	var w := (COLS - 1) * GAP_X + 3.0
	var d := (rows - 1) * GAP_Z + 3.0
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(w, 0.1, d)
	mi.mesh = box
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("1b2326")
	m.roughness = 0.95
	mi.material_override = m
	mi.position = Vector3(0, -0.05, 0)
	add_child(mi)


func _build_models() -> void:
	var slots := ModelLibrary.slots()
	var rows := ceili(slots.size() / float(COLS))
	var z0 := (rows - 1) * GAP_Z * 0.5
	for i in slots.size():
		var slot: Dictionary = slots[i]
		var col := i % COLS
		var row := i / COLS
		var pos := Vector3((col - (COLS - 1) * 0.5) * GAP_X, 0, row * GAP_Z - z0)
		var node := ModelLibrary.make_for_slot(slot)
		node.position = pos
		add_child(node)
		_add_label(slot, pos)


func _add_label(slot: Dictionary, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = str(slot.get("id", ""))
	l.font_size = 44
	l.pixel_size = 0.005
	l.outline_size = 10
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = _group_color(str(slot.get("group", "")))
	l.position = pos + Vector3(0, LABEL_Y, 0)
	add_child(l)


func _group_color(group: String) -> Color:
	match group:
		"units":
			return Color("8fd3a8")
		"enemies":
			return Color("e08a7a")
		"props":
			return Color("f2a03d")
		_:
			return Color("a9b6b2")


func _build_camera() -> void:
	var slots := ModelLibrary.slots()
	var rows := ceili(slots.size() / float(COLS))
	var cam := Camera3D.new()
	cam.fov = 44.0
	cam.position = Vector3(0, 18.5, 9.0)
	cam.look_at_from_position(cam.position, Vector3(0, 0.4, 0), Vector3.UP)
	cam.current = true
	add_child(cam)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.text = "3D-МОДЕЛИ  ·  заглушки и GLB"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color("d6e4e0"))
	title.position = Vector2(24, 18)
	layer.add_child(title)
	var sub := Label.new()
	sub.text = "res://assets/models/<group>/<id>.glb   ·   нет файла — процедурная заглушка"
	sub.add_theme_font_size_override("font_size", 13)
	sub.add_theme_color_override("font_color", Color("8c8578"))
	sub.position = Vector2(26, 48)
	layer.add_child(sub)


func _take_shot(path: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("models shot -> ", path, " err=", err)
	get_tree().quit(0 if err == OK else 1)
