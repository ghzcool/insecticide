extends RefCounted
## Базовые свойства сетки.


func run(t) -> void:
	t.begin("grid")
	var g := Grid.new(5, 4)
	t.eq(g.is_inside(Vector2i(0, 0)), true, "левый верхний угол внутри")
	t.eq(g.is_inside(Vector2i(4, 3)), true, "правый нижний угол внутри")
	t.eq(g.is_inside(Vector2i(5, 3)), false, "за правой границей")
	t.eq(g.is_inside(Vector2i(-1, 0)), false, "за левой границей")

	t.begin("grid/walls")
	g.set_blocked(Vector2i(2, 2), true)
	t.eq(g.is_walkable(Vector2i(2, 2)), false, "стена непроходима")
	t.eq(g.is_walkable(Vector2i(2, 3)), true, "сосед проходим")
	g.set_blocked(Vector2i(2, 2), false)
	t.eq(g.is_walkable(Vector2i(2, 2)), true, "стена снимается")

	t.begin("grid/neighbors")
	var center := Vector2i(2, 2)
	var n := g.neighbors(center)
	t.eq(n.size(), 4, "у центральной клетки 4 соседа")
	t.eq(n[0], Vector2i(3, 2), "первый сосед — вправо (детерминизм)")
	var corner := g.neighbors(Vector2i(0, 0))
	t.eq(corner.size(), 2, "у угла 2 соседа")

	t.begin("grid/from_map")
	var def := {
		"size": [4, 3],
		"terrain": ["####", "#..#", "#.##"],
	}
	var gm := Grid.from_map(def)
	t.eq(gm.is_walkable(Vector2i(1, 1)), true, "пол из карты проходим")
	t.eq(gm.is_walkable(Vector2i(0, 0)), false, "решётка из карты — стена")
	t.eq(gm.width, 4, "ширина из карты")
	t.eq(gm.height, 3, "высота из карты")

	t.begin("grid/void_and_floors")
	var def2 := {"size": [3, 2], "terrain": ["O..", "  G"]}
	var g2 := Grid.from_map(def2)
	t.eq(g2.is_walkable(Vector2i(0, 1)), false, "пустая клетка не проходима")
	t.eq(g2.void_cells.has(Vector2i(1, 1)), true, "пустая клетка помечена как void")
	t.eq(str(g2.floor_kind.get(Vector2i(0, 0), "")), "floor_office", "офисный пол читается")
	t.eq(str(g2.floor_kind.get(Vector2i(2, 1), "")), "floor_cargo", "складской пол читается")
