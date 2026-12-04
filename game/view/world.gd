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

const PLAYER_LOOK := {
	"officer": {"color": Color("c8a24a"), "height": 1.02, "wide": 1.0},
	"medic": {"color": Color("e6e2d8"), "height": 1.0, "wide": 1.0},
	"heavy": {"color": Color("c2622e"), "height": 1.1, "wide": 1.2},
	"sniper": {"color": Color("5fa8d3"), "height": 1.08, "wide": 0.95},
}

const ENEMY_LOOK := {
	"large_cockroach": {"color": Color("7a3b32"), "size": 0.72},
	"large_wasp": {"color": Color("d0a02a"), "size": 0.76},
	"large_spider": {"color": Color("4a3b4a"), "size": 0.82},
	"large_ant": {"color": Color("8a5a3a"), "size": 0.74},
	"huge_mantis": {"color": Color("6f8f4a"), "size": 1.1},
	"huge_birdeater": {"color": Color("5a4a6a"), "size": 1.15},
	"huge_hornet": {"color": Color("c8a020"), "size": 1.0},
	"huge_bug": {"color": Color("6a6a5a"), "size": 1.2},
	"hive": {"color": Color("6a4a3a"), "size": 1.5},
}

var state: SimState
var grid: Grid
var floors: Dictionary = {}
var walls: Dictionary = {}
var wall_tops: Dictionary = {}
var props_view: Dictionary = {}
var units: Dictionary = {}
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


func wall_tex(kind: String) -> String:
	match kind:
		"hazard":
			return "wall_hazard"
		"door":
			return "wall_door"
		"dark":
			return "wall_panel"
		"light":
			return "wall_panel"
		"thin":
			return "wall_panel"
		_:
			return "wall_panel"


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


func clear() -> void:
	for c in floors.values():
		c.queue_free()
	for c in walls.values():
		c.queue_free()
	for c in wall_tops.values():
		c.queue_free()
	wall_tops.clear()
	for c in props_view.values():
		c.queue_free()
	for c in units.values():
		c.queue_free()
	floors.clear()
	walls.clear()
	props_view.clear()
	units.clear()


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
	if wall_tops.has(cell):
		wall_tops[cell].queue_free()
		wall_tops.erase(cell)
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	var thick := 0.35 if kind == "thin" else 1.0
	box.size = Vector3(CELL * thick, 1.25, CELL)
	wall.mesh = box
	var tint := Color.WHITE
	if kind == "dark":
		tint = Color("6b7570")
	elif kind == "light":
		tint = Color("d8e0dc")
	wall.material_override = _tex_mat(wall_tex(kind), tint)
	wall.position = Vector3(cell.x * CELL, 0.625, cell.y * CELL)
	add_child(wall)
	walls[cell] = wall

	if kind != "thin" and kind != "door":
		var top := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(CELL, 0.06, CELL)
		top.mesh = tbox
		top.material_override = _mat(COL_WALL_TOP)
		top.position = Vector3(cell.x * CELL, 1.28, cell.y * CELL)
		add_child(top)
		wall_tops[cell] = top


func _add_prop(cell: Vector2i, kind: String, rot: int = 0) -> void:
	var root := Node3D.new()
	root.position = Vector3(cell.x * CELL, 0, cell.y * CELL)
	root.rotation_degrees.y = rot
	var body := MeshInstance3D.new()

	match kind:
		"barrel":
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.3
			cyl.bottom_radius = 0.3
			cyl.height = 0.9
			body.mesh = cyl
			body.material_override = _tex_mat("prop_barrel")
			body.position.y = 0.45
		"table":
			var b := BoxMesh.new()
			b.size = Vector3(0.92, 0.1, 0.62)
			body.mesh = b
			body.material_override = _tex_mat("wall_panel")
			body.position.y = 0.72
			var leg := BoxMesh.new()
			leg.size = Vector3(0.1, 0.7, 0.1)
			for dx in [-0.35, 0.35]:
				for dz in [-0.22, 0.22]:
					var l := MeshInstance3D.new()
					l.mesh = leg
					l.material_override = _mat(Color("3a4340"))
					l.position = Vector3(dx, 0.35, dz)
					root.add_child(l)
		"cabinet", "locker":
			var b2 := BoxMesh.new()
			b2.size = Vector3(0.62, 1.3 if kind == "locker" else 1.1, 0.42)
			body.mesh = b2
			body.material_override = _tex_mat("wall_panel", Color("b8b2a0") if kind == "cabinet" else Color("8fa39b"))
			body.position.y = 0.65 if kind == "locker" else 0.55
		"console":
			var b3 := BoxMesh.new()
			b3.size = Vector3(0.62, 0.72, 0.36)
			body.mesh = b3
			body.material_override = _tex_mat("prop_console")
			body.position.y = 0.36
			var glow := MeshInstance3D.new()
			var g := BoxMesh.new()
			g.size = Vector3(0.5, 0.02, 0.28)
			glow.mesh = g
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color("f2a03d")
			gm.emission_enabled = true
			gm.emission = Color("f2a03d")
			gm.emission_energy_multiplier = 1.6
			glow.material_override = gm
			glow.position.y = 0.76
			root.add_child(glow)
		"loot_weapon":
			var lw := MeshInstance3D.new()
			var lwb := BoxMesh.new()
			lwb.size = Vector3(0.7, 0.34, 0.7)
			lw.mesh = lwb
			lw.material_override = _mat(Color("3f5a4a"))
			lw.position.y = 0.17
			root.add_child(lw)
			var strip := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.6, 0.03, 0.1)
			strip.mesh = sb
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color("6fbf8f")
			sm.emission_enabled = true
			sm.emission = Color("6fbf8f")
			sm.emission_energy_multiplier = 1.4
			strip.material_override = sm
			strip.position.y = 0.36
			root.add_child(strip)
		"loot_armor":
			var la := MeshInstance3D.new()
			var lab := BoxMesh.new()
			lab.size = Vector3(0.7, 0.34, 0.7)
			la.mesh = lab
			la.material_override = _mat(Color("4a4f63"))
			la.position.y = 0.17
			root.add_child(la)
			var strip2 := MeshInstance3D.new()
			var sb2 := BoxMesh.new()
			sb2.size = Vector3(0.6, 0.03, 0.1)
			strip2.mesh = sb2
			var sm2 := StandardMaterial3D.new()
			sm2.albedo_color = Color("5fa8d3")
			sm2.emission_enabled = true
			sm2.emission = Color("5fa8d3")
			sm2.emission_energy_multiplier = 1.4
			strip2.material_override = sm2
			strip2.position.y = 0.36
			root.add_child(strip2)
		"chair":
			var seat := BoxMesh.new()
			seat.size = Vector3(0.42, 0.08, 0.42)
			body.mesh = seat
			body.material_override = _mat(Color("3a4340"))
			body.position.y = 0.45
			var legm := BoxMesh.new()
			legm.size = Vector3(0.06, 0.45, 0.06)
			for dx in [-0.16, 0.16]:
				for dz in [-0.16, 0.16]:
					var lg := MeshInstance3D.new()
					lg.mesh = legm
					lg.material_override = _mat(Color("2f3a38"))
					lg.position = Vector3(dx, 0.22, dz)
					root.add_child(lg)
			var back := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(0.42, 0.5, 0.06)
			back.mesh = bb
			back.material_override = _mat(Color("3a4340"))
			back.position = Vector3(0, 0.72, -0.18)
			root.add_child(back)
		"tank":
			var tank := CylinderMesh.new()
			tank.top_radius = 0.28
			tank.bottom_radius = 0.28
			tank.height = 1.2
			body.mesh = tank
			var tm := StandardMaterial3D.new()
			tm.albedo_color = Color(0.5, 0.75, 0.7, 0.55)
			tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tm.emission_enabled = true
			tm.emission = Color("7e9b4e")
			tm.emission_energy_multiplier = 0.5
			body.material_override = tm
			body.position.y = 0.6
		"crate_stack":
			var cb := BoxMesh.new()
			cb.size = Vector3(0.9, 1.1, 0.9)
			body.mesh = cb
			body.material_override = _tex_mat("prop_crate")
			body.position.y = 0.55
		"pipes":
			var pipe := CylinderMesh.new()
			pipe.top_radius = 0.14
			pipe.bottom_radius = 0.14
			pipe.height = 1.0
			body.mesh = pipe
			body.material_override = _mat(Color("5a6666"))
			body.rotation_degrees.z = 90
			body.position.y = 0.7
		"generator":
			var b4 := BoxMesh.new()
			b4.size = Vector3(0.78, 0.62, 0.62)
			body.mesh = b4
			body.material_override = _tex_mat("wall_hazard")
			body.position.y = 0.31
		_:
			var b5 := BoxMesh.new()
			b5.size = Vector3(0.72, 0.72, 0.72)
			body.mesh = b5
			body.material_override = _tex_mat("prop_crate")
			body.position.y = 0.36

	root.add_child(body)
	add_child(root)
	props_view[cell] = root


func set_wall(cell: Vector2i, present: bool, kind: String = "panel") -> void:
	if present:
		if walls.has(cell):
			walls[cell].queue_free()
			walls.erase(cell)
		if wall_tops.has(cell):
			wall_tops[cell].queue_free()
			wall_tops.erase(cell)
		grid.set_blocked(cell, true)
		grid.wall_kind[cell] = kind
		_add_wall(cell, kind)
	elif walls.has(cell):
		walls[cell].queue_free()
		walls.erase(cell)
		if wall_tops.has(cell):
			wall_tops[cell].queue_free()
			wall_tops.erase(cell)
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

func _player_look(u: Dictionary) -> Dictionary:
	return PLAYER_LOOK.get(str(u.class_id), {"color": Color("5fa8d3"), "height": 1.0, "wide": 1.0})


func _enemy_look(u: Dictionary) -> Dictionary:
	return ENEMY_LOOK.get(str(u.class_id), {"color": Color("d64533"), "size": 0.8})


func _add_unit(id: String, u: Dictionary) -> void:
	var root := Node3D.new()
	root.position = cell_pos(u.cell)

	if u.team == "player":
		var look := _player_look(u)
		var color: Color = look.color
		var h: float = look.height
		var wide: float = look.wide

		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.21 * wide
		cap.height = 0.82 * h
		body.mesh = cap
		body.material_override = _mat(color)
		body.position.y = 0.46 * h
		root.add_child(body)

		var head := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.15
		sph.height = 0.28
		head.mesh = sph
		head.material_override = _mat(color.lightened(0.3))
		head.position.y = 1.0 * h
		root.add_child(head)

		# отличительные детали класса
		if u.class_id == "medic":
			var pack := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.3, 0.36, 0.18)
			pack.mesh = pb
			pack.material_override = _mat(Color("d8d5cc"))
			pack.position = Vector3(0, 0.62, -0.24)
			root.add_child(pack)
		elif u.class_id == "heavy":
			for dx in [-0.26, 0.26]:
				var sh := MeshInstance3D.new()
				var sb := BoxMesh.new()
				sb.size = Vector3(0.16, 0.14, 0.24)
				sh.mesh = sb
				sh.material_override = _mat(color.darkened(0.15))
				sh.position = Vector3(dx, 0.82, 0)
				root.add_child(sh)
		elif u.class_id == "sniper":
			var rifle := MeshInstance3D.new()
			var rb := BoxMesh.new()
			rb.size = Vector3(0.06, 0.06, 0.72)
			rifle.mesh = rb
			rifle.material_override = _mat(Color("2f3a38"))
			rifle.position = Vector3(0.2, 0.7, -0.1)
			rifle.rotation_degrees = Vector3(0, 0, 20)
			root.add_child(rifle)
		else:
			var pad := MeshInstance3D.new()
			var pb2 := BoxMesh.new()
			pb2.size = Vector3(0.1, 0.1, 0.1)
			pad.mesh = pb2
			pad.material_override = _mat(Color("c8a24a"))
			pad.position = Vector3(0.2, 0.86, 0.12)
			root.add_child(pad)
	else:
		var look2 := _enemy_look(u)
		var color2: Color = look2.color
		var s: float = look2.size

		var body2 := MeshInstance3D.new()
		var sph2 := SphereMesh.new()
		sph2.radius = 0.3 * s
		sph2.height = 0.42 * s
		body2.mesh = sph2
		body2.material_override = _mat(color2)
		body2.position.y = 0.26 * s
		body2.scale = Vector3(1.25, 0.8, 1.0)
		root.add_child(body2)

		var head2 := MeshInstance3D.new()
		var sph3 := SphereMesh.new()
		sph3.radius = 0.16 * s
		sph3.height = 0.24 * s
		head2.mesh = sph3
		head2.material_override = _mat(color2.darkened(0.15))
		head2.position = Vector3(0.3 * s, 0.24 * s, 0)
		root.add_child(head2)

		for i in 3:
			var leg := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(0.05, 0.04, 0.34 * s)
			leg.mesh = lb
			leg.material_override = _mat(color2.darkened(0.3))
			leg.position = Vector3(-0.18 * s + i * 0.16 * s, 0.05, 0)
			leg.rotation_degrees = Vector3(0, 25 if i % 2 == 0 else -25, 0)
			root.add_child(leg)

		var eyes := MeshInstance3D.new()
		var eb := BoxMesh.new()
		eb.size = Vector3(0.02, 0.05, 0.12 * s)
		eyes.mesh = eb
		var em := StandardMaterial3D.new()
		em.albedo_color = Color("ffe08a")
		em.emission_enabled = true
		em.emission = Color("ffe08a")
		em.emission_energy_multiplier = 2.0
		eyes.material_override = em
		eyes.position = Vector3(0.42 * s, 0.3 * s, 0)
		root.add_child(eyes)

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
	var tw := create_tween()
	for i in range(1, path.size()):
		tw.tween_property(node, "position", cell_pos(path[i]), step_time)
	await tw.finished
