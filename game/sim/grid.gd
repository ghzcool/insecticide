class_name Grid
extends RefCounted
## Квадратная сетка с 4-направленным движением.

var width: int = 0
var height: int = 0
var blocked: Dictionary = {}      # Vector2i -> true (стены и крупные объекты)
var floor_kind: Dictionary = {}   # Vector2i -> String
var wall_kind: Dictionary = {}    # Vector2i -> String
var void_cells: Dictionary = {}   # Vector2i -> true (нет пола)
var props: Dictionary = {}        # Vector2i -> String
var props_rot: Dictionary = {}    # Vector2i -> int (0/90/180/270)


func _init(w: int = 16, h: int = 16) -> void:
	width = w
	height = h


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_walkable(cell: Vector2i) -> bool:
	return is_inside(cell) and not blocked.has(cell) and not void_cells.has(cell)


func set_blocked(cell: Vector2i, value: bool = true) -> void:
	if value:
		blocked[cell] = true
	else:
		blocked.erase(cell)


func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	# фиксированный порядок — детерминизм обхода
	for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		var n: Vector2i = cell + d
		if is_walkable(n):
			out.append(n)
	return out


func cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in height:
		for x in width:
			out.append(Vector2i(x, y))
	return out


static func from_map(def: Dictionary) -> Grid:
	var g := Grid.new()
	g.from_map_into(def)
	return g


func from_map_into(def: Dictionary) -> void:
	var size: Array = def.get("size", [16, 16])
	width = int(size[0])
	height = int(size[1])
	blocked.clear()
	floor_kind.clear()
	void_cells.clear()
	wall_kind.clear()
	props.clear()
	props_rot.clear()
	var terrain: Array = def.get("terrain", [])
	for y in min(terrain.size(), height):
		var row: String = str(terrain[y])
		for x in min(row.length(), width):
			var ch := row[x]
			if ch == "#":
				set_blocked(Vector2i(x, y), true)
				wall_kind[Vector2i(x, y)] = "panel"
			elif ch == "H":
				set_blocked(Vector2i(x, y), true)
				wall_kind[Vector2i(x, y)] = "hazard"
			elif ch == "D":
				set_blocked(Vector2i(x, y), true)
				wall_kind[Vector2i(x, y)] = "door"
			elif ch == "K":
				set_blocked(Vector2i(x, y), true)
				wall_kind[Vector2i(x, y)] = "dark"
			elif ch == "L":
				set_blocked(Vector2i(x, y), true)
				wall_kind[Vector2i(x, y)] = "light"
			elif ch == "t":
				set_blocked(Vector2i(x, y), true)
				wall_kind[Vector2i(x, y)] = "thin"
			elif ch == "=":
				floor_kind[Vector2i(x, y)] = "floor_grate"
			elif ch == "!":
				floor_kind[Vector2i(x, y)] = "floor_hazard"
			elif ch == "T":
				floor_kind[Vector2i(x, y)] = "floor_tile"
			elif ch == "B":
				floor_kind[Vector2i(x, y)] = "floor_blood"
			elif ch == "O":
				floor_kind[Vector2i(x, y)] = "floor_office"
			elif ch == "Y":
				floor_kind[Vector2i(x, y)] = "floor_lab"
			elif ch == "C":
				floor_kind[Vector2i(x, y)] = "floor_dock"
			elif ch == "G":
				floor_kind[Vector2i(x, y)] = "floor_cargo"
			elif ch == " " or ch == "~":
				void_cells[Vector2i(x, y)] = true
	for p in def.get("props", []):
		var cell: Array = p.get("cell", [0, 0])
		var c := Vector2i(int(cell[0]), int(cell[1]))
		props[c] = str(p.get("type", "crate"))
		props_rot[c] = int(p.get("rot", 0))
		if not bool(p.get("walkable", false)):
			set_blocked(c, true)
