class_name Pathfinder
extends RefCounted
## A* по 4 направлениям. Детерминирован: соседи обходятся в фиксированном порядке.


static func find_path(grid: Grid, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var empty: Array[Vector2i] = []
	if not grid.is_walkable(from) or not grid.is_walkable(to):
		return empty
	if from == to:
		var single: Array[Vector2i] = [from]
		return single

	var open: Array[Dictionary] = [{"cell": from, "g": 0, "f": _h(from, to)}]
	var came: Dictionary = {}
	var cost: Dictionary = {from: 0}
	var closed: Dictionary = {}

	while not open.is_empty():
		# берём узел с минимальной f, при равенстве — с меньшей клеткой (детерминизм)
		var best := 0
		for i in range(1, open.size()):
			if open[i].f < open[best].f or (open[i].f == open[best].f and _less(open[i].cell, open[best].cell)):
				best = i
		var cur: Dictionary = open[best]
		open.remove_at(best)
		var cell: Vector2i = cur.cell
		if cell == to:
			return _reconstruct(came, cell)
		closed[cell] = true
		for n in grid.neighbors(cell):
			if closed.has(n):
				continue
			var ng: int = int(cost.get(cell, 0)) + 1
			if cost.has(n) and ng >= int(cost[n]):
				continue
			cost[n] = ng
			came[n] = cell
			open.append({"cell": n, "g": ng, "f": ng + _h(n, to)})

	return empty


static func _h(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func _less(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


static func _reconstruct(came: Dictionary, end: Vector2i) -> Array[Vector2i]:
	var path: Array[Vector2i] = [end]
	var cur := end
	while came.has(cur):
		cur = came[cur]
		path.push_front(cur)
	return path
