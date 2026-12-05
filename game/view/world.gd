class_name WorldView
extends Node3D
## Строит трёхмерную сцену: пол, стены разных типов, объекты, юнитов.

const CELL := 1.0
const COL_FLOOR_A := Color("47534e")
const COL_FLOOR_B := Color("3f4a45")
const COL_GRATE := Color("2c3532")
const COL_HAZARD := Color("8a6a2a")
const COL_WALL := Color("5d6862")
const COL_WALL_TOP := Color("4a5450")
const COL_SELECT := Color("f2a03d")
const COL_REACH := Color("2f6152")

var state: SimState
var grid: Grid
var floors: Dictionary = {}
var walls: Dictionary = {}
var props_view: Dictionary = {}
var units: Dictionary = {}
var anim_players: Dictionary = {}
var materials: Dictionary = {}
var tex_cache: Dictionary = {}


func _texture(name: String) -> Texture2D:
	if tex_cache.has(name):
		return tex_cache[name]
	var path := "res://assets/textures/%s.png" % name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	tex_cache[name] = t
	return t


func _mat(color: Color, rough: float = 0.92) -> StandardMaterial3D:
	var key := "c_" + color.to_html()
	if materials.has(key):
		return materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	materials[key] = m
	return m


func _tex_mat(tex: String, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "t_" + tex + tint.to_html()
	if materials.has(key):
		return materials[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.95
	var t := _texture(tex)
	if t:
		m.albedo_texture = t
		m.albedo_color = tint
	materials[key] = m
	return m


func floor_tex(kind: String) -> String:
	match kind:
		"floor_grate":
			return "floor_grate"
		"floor_hazard":
			return "floor_hazard"
		"floor_tile":
			return "floor_tile"
		"floor_blood":
			return "floor_blood"
		"floor_office":
			return "floor_office"
		"floor_lab":
			return "floor_lab"
		"floor_dock":
			return "floor_dock"
		"floor_cargo":
			return "floor_cargo"
		_:
			return "floor_deck"


func build(s: SimState) -> void:
	state = s
	grid = s.grid
	clear()
	for cell in grid.cells():
		if not grid.void_cells.has(cell):
			_add_floor(cell, str(grid.floor_kind.get(cell, "floor_deck")))
		if grid.blocked.has(cell):
			_add_wall(cell, str(grid.wall_kind.get(cell, "panel")))
		if grid.props.has(cell):
			_add_prop(cell, str(grid.props[cell]), int(grid.props_rot.get(cell, 0)))
	for id in s.units:
		_add_unit(id, s.units[id])
		var u: Dictionary = s.units[id]
		if u.get("dying", false):
			set_dying(id, true)
		if u.get("crouched", false):
			set_crouch(id, true)


func clear() -> void:
	for c in floors.values():
		c.queue_free()
	for c in walls.values():
		c.queue_free()
	for c in props_view.values():
		c.queue_free()
	for c in units.values():
		c.queue_free()
	floors.clear()
	walls.clear()
	props_view.clear()
	units.clear()
	anim_players.clear()


func _add_floor(cell: Vector2i, kind: String) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(CELL * 0.97, 0.12, CELL * 0.97)
	mesh.mesh = box
	mesh.position = Vector3(cell.x * CELL, -0.06, cell.y * CELL)
	mesh.material_override = _tex_mat(floor_tex(kind))
	add_child(mesh)
	floors[cell] = mesh


func _add_wall(cell: Vector2i, kind: String = "panel") -> void:
	if walls.has(cell):
		walls[cell].queue_free()
		walls.erase(cell)
	var wall := ModelLibrary.make_wall(kind)
	wall.position = Vector3(cell.x * CELL, 0, cell.y * CELL)
	add_child(wall)
	walls[cell] = wall


func _add_prop(cell: Vector2i, kind: String, rot: int = 0) -> void:
	var root := ModelLibrary.make_prop(kind, rot)
	root.position = Vector3(cell.x * CELL, 0, cell.y * CELL)
	add_child(root)
	props_view[cell] = root


func set_wall(cell: Vector2i, present: bool, kind: String = "panel") -> void:
	if present:
		if walls.has(cell):
			walls[cell].queue_free()
			walls.erase(cell)
		grid.set_blocked(cell, true)
		grid.wall_kind[cell] = kind
		_add_wall(cell, kind)
	elif walls.has(cell):
		walls[cell].queue_free()
		walls.erase(cell)
		grid.set_blocked(cell, false)
		grid.wall_kind.erase(cell)


func set_prop(cell: Vector2i, kind: String, rot: int = 0) -> void:
	remove_prop(cell)
	grid.props[cell] = kind
	grid.props_rot[cell] = rot
	grid.set_blocked(cell, true)
	_add_prop(cell, kind, rot)


func rotate_prop(cell: Vector2i) -> int:
	if not grid.props.has(cell):
		return 0
	var rot: int = (int(grid.props_rot.get(cell, 0)) + 90) % 360
	grid.props_rot[cell] = rot
	var kind := str(grid.props[cell])
	remove_prop(cell, true)
	grid.props[cell] = kind
	grid.props_rot[cell] = rot
	grid.set_blocked(cell, true)
	_add_prop(cell, kind, rot)
	return rot


func remove_prop(cell: Vector2i, keep := false) -> void:
	if props_view.has(cell):
		props_view[cell].queue_free()
		props_view.erase(cell)
	if keep:
		return
	grid.props.erase(cell)
	grid.props_rot.erase(cell)
	if not walls.has(cell):
		grid.set_blocked(cell, false)


func set_floor_kind(cell: Vector2i, kind: String) -> void:
	if kind == "void":
		grid.void_cells[cell] = true
		grid.floor_kind.erase(cell)
		if floors.has(cell):
			floors[cell].queue_free()
			floors.erase(cell)
		return
	grid.void_cells.erase(cell)
	grid.floor_kind[cell] = kind
	if floors.has(cell):
		floors[cell].material_override = _tex_mat(floor_tex(kind))
	else:
		_add_floor(cell, kind)


func build_from_grid() -> void:
	clear()
	for cell in grid.cells():
		if not grid.void_cells.has(cell):
			_add_floor(cell, str(grid.floor_kind.get(cell, "floor_deck")))
		if grid.blocked.has(cell) and not grid.props.has(cell):
			_add_wall(cell, str(grid.wall_kind.get(cell, "panel")))
		if grid.props.has(cell):
			_add_prop(cell, str(grid.props[cell]), int(grid.props_rot.get(cell, 0)))


# ---------- units ----------

func _add_unit(id: String, u: Dictionary) -> void:
	var root := ModelLibrary.make_unit(u)
	root.position = cell_pos(u.cell)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.36
	ring.mesh = torus
	ring.material_override = _mat(COL_SELECT)
	ring.position.y = 0.04
	ring.visible = false
	root.add_child(ring)

	if u.team == "enemy" and not u.get("active", true):
		_dim_unit(root, true)
	add_child(root)
	units[id] = root
	_cache_anim(id, root)
	play_unit_anim(id, "idle")


## Ищет AnimationPlayer внутри модели (своей или импортированной из GLB).
func _cache_anim(id: String, root: Node) -> void:
	var ap := _find_anim_player(root)
	if ap == null:
		return
	anim_players[id] = ap
	ap.animation_finished.connect(_on_anim_finished.bind(id))


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for c in node.get_children():
		var found := _find_anim_player(c)
		if found != null:
			return found
	return null


## Клипы для будущих моделей: idle, walk, attack, death. Нет клипа — тихо пропускаем.
func play_unit_anim(id: String, anim: String) -> void:
	var ap: AnimationPlayer = anim_players.get(id, null)
	if ap == null or not ap.has_animation(anim):
		return
	ap.play(anim)


func has_anim(id: String, anim: String) -> bool:
	var ap: AnimationPlayer = anim_players.get(id, null)
	return ap != null and ap.has_animation(anim)


func _on_anim_finished(anim_name: StringName, id: String) -> void:
	if str(anim_name) == "attack" and units.has(id):
		play_unit_anim(id, "idle")


func _dim_unit(node: Node, dim: bool) -> void:
	for c in node.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).transparency = 0.5 if dim else 0.0
		_dim_unit(c, dim)


func add_unit_view(id: String, u: Dictionary) -> void:
	if units.has(id):
		return
	_add_unit(id, u)


func sync_activity(s: SimState) -> void:
	for id in units:
		if not s.units.has(id):
			continue
		var u: Dictionary = s.units[id]
		if u.get("team", "") == "enemy":
			_dim_unit(units[id], not u.get("active", true))


func set_unit_active(id: String, active: bool) -> void:
	if units.has(id):
		_dim_unit(units[id], not active)


func set_selected(unit_id: String) -> void:
	for id in units:
		var ring: MeshInstance3D = units[id].get_child(units[id].get_child_count() - 1)
		if ring and ring.mesh is TorusMesh:
			ring.visible = (id == unit_id)


func set_units_visible(v: bool) -> void:
	for id in units:
		units[id].visible = v


func unit_node(id: String) -> Node3D:
	return units.get(id, null)


func cell_pos(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * CELL, 0.0, cell.y * CELL)


func place_unit(unit_id: String, cell: Vector2i) -> void:
	var node := unit_node(unit_id)
	if node:
		node.position = cell_pos(cell)


func set_crouch(unit_id: String, crouched: bool) -> void:
	var node := unit_node(unit_id)
	if node == null:
		return
	node.scale = Vector3(1.0, 0.78, 1.0) if crouched else Vector3.ONE


func set_dying(unit_id: String, dying: bool) -> void:
	var node := unit_node(unit_id)
	if node == null:
		return
	if dying and has_anim(unit_id, "death"):
		play_unit_anim(unit_id, "death")
		return
	node.rotation_degrees.z = 90.0 if dying else 0.0
	node.position.y = 0.18 if dying else 0.0


func highlight(cells: Array, color: Color = COL_REACH) -> void:
	for cell in cells:
		if floors.has(cell):
			floors[cell].material_override = _mat(color)


func clear_highlights() -> void:
	for cell in floors:
		var kind := str(grid.floor_kind.get(cell, "floor_deck"))
		floors[cell].material_override = _tex_mat(floor_tex(kind))
var hover_mesh: MeshInstance3D
var hover_mat: StandardMaterial3D


func _ensure_hover() -> void:
	if hover_mesh != null:
		return
	hover_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 0.02, 0.9)
	hover_mesh.mesh = box
	hover_mat = StandardMaterial3D.new()
	hover_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hover_mat.albedo_color = Color(0.95, 0.65, 0.25, 0.35)
	hover_mat.emission_enabled = true
	hover_mat.emission = Color("f2a03d")
	hover_mat.emission_energy_multiplier = 0.6
	hover_mesh.material_override = hover_mat
	hover_mesh.visible = false
	add_child(hover_mesh)


func set_hover(cell: Vector2i, color: Color) -> void:
	_ensure_hover()
	if cell == Vector2i(-1, -1):
		hover_mesh.visible = false
		return
	hover_mesh.position = Vector3(cell.x * CELL, 0.04, cell.y * CELL)
	hover_mat.albedo_color = Color(color.r, color.g, color.b, 0.35)
	hover_mat.emission = color
	hover_mesh.visible = true

var hover_ring: MeshInstance3D
var hover_label: Label3D


func _ensure_hover_unit() -> void:
	if hover_ring != null:
		return
	hover_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.34
	torus.outer_radius = 0.42
	hover_ring.mesh = torus
	hover_ring.rotation_degrees = Vector3(90, 0, 0)
	hover_ring.visible = false
	add_child(hover_ring)

	hover_label = Label3D.new()
	hover_label.font_size = 110
	hover_label.pixel_size = 0.006
	hover_label.outline_size = 18
	hover_label.outline_modulate = Color(0, 0, 0, 0.85)
	hover_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hover_label.no_depth_test = true
	hover_label.visible = false
	add_child(hover_label)


func hover_unit(unit_id: String, text: String, color: Color) -> void:
	_ensure_hover_unit()
	if unit_id == "" or not units.has(unit_id):
		hover_ring.visible = false
		hover_label.visible = false
		return
	var node: Node3D = units[unit_id]
	hover_ring.visible = true
	hover_ring.position = node.position + Vector3(0, 0.9, 0)
	hover_ring.material_override = _mat(color)
	hover_label.visible = true
	hover_label.text = text
	hover_label.modulate = color
	hover_label.position = node.position + Vector3(0, 1.7, 0)


var path_marks: Array[MeshInstance3D] = []


func clear_path() -> void:
	for m in path_marks:
		m.queue_free()
	path_marks.clear()


func show_path(path: Array, color: Color = Color("f2a03d"), unit_id: String = "") -> void:
	clear_path()
	for i in range(1, path.size()):
		var cell: Vector2i = path[i]
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.18, 0.02, 0.18)
		m.mesh = box
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.2
		m.material_override = mat
		m.position = cell_pos(cell) + Vector3(0, 0.09, 0)
		add_child(m)
		path_marks.append(m)


func animate_path(unit_id: String, path: Array, step_time: float = 0.11) -> void:
	var node := unit_node(unit_id)
	if node == null or path.is_empty():
		return
	play_unit_anim(unit_id, "walk")
	var tw := create_tween()
	for i in range(1, path.size()):
		tw.tween_property(node, "position", cell_pos(path[i]), step_time)
	await tw.finished
	play_unit_anim(unit_id, "idle")
