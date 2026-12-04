class_name LineOfSight
extends RefCounted
## Видимость по центрам клеток. Стены блокируют, укрытия — нет.


static func visible(grid: Grid, a: Vector2i, b: Vector2i) -> bool:
	if a == b:
		return true
	var dx: int = absi(b.x - a.x)
	var dy: int = absi(b.y - a.y)
	var sx: int = 1 if a.x < b.x else -1
	var sy: int = 1 if a.y < b.y else -1
	var err: int = dx - dy
	var x: int = a.x
	var y: int = a.y

	while true:
		if not (x == a.x and y == a.y) and not (x == b.x and y == b.y):
			if grid.blocked.has(Vector2i(x, y)):
				return false
		if x == b.x and y == b.y:
			break
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
	return true
