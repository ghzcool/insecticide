class_name Dice
extends RefCounted
## Разбор и бросок кубиков вида "1d8", "2d6", "1d6-1".

static func parse(expr: String) -> Dictionary:
	var s := expr.strip_edges().to_lower()
	var modifier := 0
	var sign := 1
	if s.contains("+"):
		var parts := s.split("+")
		s = parts[0]
		modifier = int(parts[1])
	elif s.contains("-"):
		var idx := s.find("-")
		sign = -1
		modifier = sign * int(s.substr(idx + 1))
		s = s.substr(0, idx)
	var d := s.split("d")
	if d.size() != 2:
		return {"count": 1, "sides": 6, "modifier": modifier}
	return {"count": maxi(1, int(d[0])), "sides": maxi(2, int(d[1])), "modifier": modifier}


static func roll(expr: String, rng: RandomNumberGenerator) -> int:
	var p := parse(expr)
	var total := 0
	for i in range(int(p.count)):
		total += rng.randi_range(1, int(p.sides))
	return total + int(p.modifier)


static func max_value(expr: String) -> int:
	var p := parse(expr)
	return int(p.count) * int(p.sides) + int(p.modifier)


## Максимум одной кости: для "2d6" это 6, для "1d10+2" — 10.
static func max_face(expr: String) -> int:
	return int(parse(expr).sides)


static func distribution(expr: String) -> Array:
	var p := parse(expr)
	var dist: Array = [1.0]
	for i in int(p.count):
		var next: Array = []
		next.resize(dist.size() + int(p.sides))
		for d in next.size():
			next[d] = 0.0
		for v in dist.size():
			for f in range(1, int(p.sides) + 1):
				next[v + f] += dist[v] / float(p.sides)
		dist = next
	var shift: int = int(p.modifier)
	if shift != 0:
		var shifted: Array = []
		shifted.resize(dist.size() + absi(shift))
		for i in shifted.size():
			shifted[i] = 0.0
		for v in dist.size():
			var t := v + shift
			if t >= 0:
				shifted[t] += dist[v]
		dist = shifted
	return dist