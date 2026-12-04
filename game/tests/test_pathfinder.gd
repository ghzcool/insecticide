extends RefCounted
## Поиск пути: обход стен, отсутствие диагоналей, детерминизм.


func _make_grid() -> Grid:
	# 7x5, стена по колонке 3 от y=0 до y=3
	var g := Grid.new(7, 5)
	for y in 4:
		g.set_blocked(Vector2i(3, y), true)
	return g


func run(t) -> void:
	t.begin("path/around_wall")
	var g := _make_grid()
	var path := Pathfinder.find_path(g, Vector2i(1, 1), Vector2i(5, 1))
	t.ok(path.size() > 0, "путь найден")
	t.eq(path[0], Vector2i(1, 1), "путь начинается в старте")
	t.eq(path[path.size() - 1], Vector2i(5, 1), "путь заканчивается в цели")
	var steps := path.size() - 1
	var manhattan := absi(5 - 1) + absi(1 - 1)
	t.ok(steps >= manhattan, "обход стены не короче манхэттена")
	t.eq(_path_clear(g, path), true, "путь не проходит сквозь стены")

	t.begin("path/no_diagonals")
	var g2 := Grid.new(4, 4)
	var p2 := Pathfinder.find_path(g2, Vector2i(0, 0), Vector2i(2, 2))
	t.eq(p2.size() - 1, 4, "дистанция 2,2 при 4 направлениях = 4 шага")
	for i in range(p2.size() - 1):
		var d := p2[i + 1] - p2[i]
		t.ok(abs(d.x) + abs(d.y) == 1, "каждый шаг — ровно одна клетка")

	t.begin("path/unreachable")
	var g3 := Grid.new(3, 3)
	g3.set_blocked(Vector2i(1, 0), true)
	g3.set_blocked(Vector2i(0, 1), true)
	t.eq(Pathfinder.find_path(g3, Vector2i(0, 0), Vector2i(2, 2)).size(), 0, "пути нет")

	t.begin("path/determinism")
	var p4a := Pathfinder.find_path(g, Vector2i(0, 0), Vector2i(6, 4))
	var p4b := Pathfinder.find_path(g, Vector2i(0, 0), Vector2i(6, 4))
	t.eq(p4a, p4b, "два вызова дают одинаковый путь")

	t.begin("path/same_cell")
	var p5 := Pathfinder.find_path(g, Vector2i(2, 2), Vector2i(2, 2))
	t.eq(p5.size(), 1, "путь в ту же клетку — одна точка")


func _path_clear(g: Grid, path: Array) -> bool:
	for c in path:
		if not g.is_walkable(c):
			return false
	return true
