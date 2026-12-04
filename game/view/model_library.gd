class_name ModelLibrary
extends RefCounted
## Мосты между игрой и 3D-ассетами. Модель ищется в res://assets/models/<group>/<id>.glb.
## Если файла нет — возвращается процедурная заглушка того же размера и цвета.

const ROOT := "res://assets/models"

const PLAYERS := ["officer", "medic", "heavy", "sniper"]
const ENEMIES := [
	"large_cockroach", "large_wasp", "large_spider", "large_ant",
	"huge_mantis", "huge_birdeater", "huge_hornet", "huge_bug", "hive",
]
const PROPS := [
	"crate", "barrel", "table", "cabinet", "locker", "console", "generator",
	"loot_weapon", "loot_armor", "chair", "tank", "crate_stack", "pipes",
]
const WALLS := ["panel", "hazard", "door", "dark", "light", "thin"]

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

static var _textures: Dictionary = {}
static var _materials: Dictionary = {}
static var _scenes: Dictionary = {}


## Все слоты для галереи и экспорта заглушек.
static func slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in PLAYERS:
		out.append({"group": "units", "id": id, "kind": "player", "label": "боец"})
	for id in ENEMIES:
		out.append({"group": "enemies", "id": id, "kind": "enemy", "label": "враг"})
	for id in PROPS:
		out.append({"group": "props", "id": id, "kind": "prop", "label": "объект"})
	for id in WALLS:
		out.append({"group": "walls", "id": id, "kind": "wall", "label": "стена"})
	return out


static func path_for(group: String, id: String) -> String:
	return "%s/%s/%s.glb" % [ROOT, group, id]


static func has_model(group: String, id: String) -> bool:
	return ResourceLoader.exists(path_for(group, id))


static func _model(group: String, id: String) -> Node3D:
	var path := path_for(group, id)
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = _scenes.get(path, null)
	if scene == null:
		var res: Resource = load(path)
		if not res is PackedScene:
			return null
		scene = res
		_scenes[path] = scene
	var node: Node = scene.instantiate()
	if node is Node3D:
		return node
	node.queue_free()
	return null


static func make_for_slot(slot: Dictionary) -> Node3D:
	var id := str(slot.get("id", ""))
	match str(slot.get("kind", "")):
		"player":
			return make_unit({"class_id": id, "team": "player"})
		"enemy":
			return make_unit({"class_id": id, "team": "enemy"})
		"prop":
			return make_prop(id, 0)
		"wall":
			return make_wall(id)
	return Node3D.new()


static func placeholder_for(slot: Dictionary) -> Node3D:
	var id := str(slot.get("id", ""))
	match str(slot.get("kind", "")):
		"player":
			return placeholder_unit({"class_id": id, "team": "player"})
		"enemy":
			return placeholder_unit({"class_id": id, "team": "enemy"})
		"prop":
			return placeholder_prop(id)
		"wall":
			return placeholder_wall(id)
	return Node3D.new()


# ---------- юниты и враги ----------

static func make_unit(u: Dictionary) -> Node3D:
	var is_player: bool = str(u.get("team", "")) == "player"
	var group := "units" if is_player else "enemies"
	var id := str(u.get("class_id", ""))
	var model := _model(group, id)
	if model != null:
		return model
	return placeholder_unit(u)


static func placeholder_unit(u: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Placeholder_%s" % str(u.get("class_id", "unit"))

	if str(u.get("team", "")) == "player":
		var look: Dictionary = PLAYER_LOOK.get(str(u.get("class_id", "")), {"color": Color("5fa8d3"), "height": 1.0, "wide": 1.0})
		var color: Color = look.color
		var h: float = look.height
		var wide: float = look.wide

		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radial_segments = 16
		cap.rings = 8
		cap.radius = 0.21 * wide
		cap.height = 0.82 * h
		body.mesh = cap
		body.material_override = _mat(color)
		body.position.y = 0.46 * h
		root.add_child(body)

		var head := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radial_segments = 24
		sph.rings = 12
		sph.radius = 0.15
		sph.height = 0.28
		head.mesh = sph
		head.material_override = _mat(color.lightened(0.3))
		head.position.y = 1.0 * h
		root.add_child(head)

		if u.get("class_id", "") == "medic":
			var pack := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.3, 0.36, 0.18)
			pack.mesh = pb
			pack.material_override = _mat(Color("d8d5cc"))
			pack.position = Vector3(0, 0.62, -0.24)
			root.add_child(pack)
		elif u.get("class_id", "") == "heavy":
			for dx in [-0.26, 0.26]:
				var sh := MeshInstance3D.new()
				var sb := BoxMesh.new()
				sb.size = Vector3(0.16, 0.14, 0.24)
				sh.mesh = sb
				sh.material_override = _mat(color.darkened(0.15))
				sh.position = Vector3(dx, 0.82, 0)
				root.add_child(sh)
		elif u.get("class_id", "") == "sniper":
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
		var look2: Dictionary = ENEMY_LOOK.get(str(u.get("class_id", "")), {"color": Color("d64533"), "size": 0.8})
		var color2: Color = look2.color
		var s: float = look2.size

		var body2 := MeshInstance3D.new()
		var sph2 := SphereMesh.new()
		sph2.radial_segments = 24
		sph2.rings = 12
		sph2.radius = 0.3 * s
		sph2.height = 0.42 * s
		body2.mesh = sph2
		body2.material_override = _mat(color2)
		body2.position.y = 0.26 * s
		body2.scale = Vector3(1.25, 0.8, 1.0)
		root.add_child(body2)

		var head2 := MeshInstance3D.new()
		var sph3 := SphereMesh.new()
		sph3.radial_segments = 20
		sph3.rings = 10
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
	return root


# ---------- объекты ----------

static func make_prop(kind: String, rot: int = 0) -> Node3D:
	var model := _model("props", kind)
	var root: Node3D = model if model != null else placeholder_prop(kind)
	root.rotation_degrees.y = rot
	return root


static func placeholder_prop(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Placeholder_%s" % kind
	var body := MeshInstance3D.new()

	match kind:
		"barrel":
			var cyl := CylinderMesh.new()
			cyl.radial_segments = 24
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
			tank.radial_segments = 24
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
			pipe.radial_segments = 16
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

	if body.mesh != null:
		root.add_child(body)
	return root


# ---------- стены ----------

static func make_wall(kind: String) -> Node3D:
	var model := _model("walls", kind)
	if model != null:
		return model
	return placeholder_wall(kind)


static func placeholder_wall(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Placeholder_wall_%s" % kind
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	var thick := 0.35 if kind == "thin" else 1.0
	box.size = Vector3(1.0 * thick, 1.25, 1.0)
	wall.mesh = box
	var tint := Color.WHITE
	if kind == "dark":
		tint = Color("6b7570")
	elif kind == "light":
		tint = Color("d8e0dc")
	wall.material_override = _tex_mat(_wall_tex(kind), tint)
	wall.position = Vector3(0, 0.625, 0)
	root.add_child(wall)

	if kind != "thin" and kind != "door":
		var top := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(1.0, 0.06, 1.0)
		top.mesh = tbox
		top.material_override = _mat(Color("4a5450"))
		top.position = Vector3(0, 1.28, 0)
		root.add_child(top)
	return root


# ---------- материалы ----------

static func _wall_tex(kind: String) -> String:
	match kind:
		"hazard":
			return "wall_hazard"
		"door":
			return "wall_door"
		_:
			return "wall_panel"


static func _texture(name: String) -> Texture2D:
	if _textures.has(name):
		return _textures[name]
	var path := "res://assets/textures/%s.png" % name
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	_textures[name] = t
	return t


static func _mat(color: Color, rough: float = 0.92) -> StandardMaterial3D:
	var key := "c_" + color.to_html()
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	_materials[key] = m
	return m


static func _tex_mat(tex: String, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var key := "t_" + tex + tint.to_html()
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.95
	var t := _texture(tex)
	if t:
		m.albedo_texture = t
		m.albedo_color = tint
	_materials[key] = m
	return m
