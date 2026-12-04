class_name Combat
extends RefCounted
## Разрешение атаки. Правила — docs/01-gdd/combat.md.

static func distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## Возвращает словарь: damage, raw, armor, mode, distance.
static func resolve(attacker: Dictionary, target: Dictionary, expr: String,
		properties: Array, rng: RandomNumberGenerator, armor_flat: bool = true) -> Dictionary:
	var dist: int = distance(attacker.cell, target.cell)
	var rolls: Array[int] = []
	var raw := Dice.roll(expr, rng)
	rolls.append(raw)

	if properties.has("distance_penalty"):
		raw -= maxi(0, dist - 1)
	raw = maxi(0, raw)

	var mode := advantage_mode(attacker, target, properties)
	if mode != 0:
		var second := Dice.roll(expr, rng)
		rolls.append(second)
		raw = maxi(raw, second) if mode > 0 else mini(raw, second)

	var armor := int(target.get("armor", 0))
	var dmg: int = raw
	if armor_flat:
		dmg = maxi(0, raw - armor)

	return {
		"damage": dmg,
		"raw": raw,
		"armor": armor,
		"mode": mode,
		"distance": dist,
		"rolls": rolls,
		"expr": expr,
	}


## +1 преимущество, -1 помеха, 0 обычный бросок.
static func advantage_mode(attacker: Dictionary, target: Dictionary, properties: Array) -> int:
	var adv := 0
	var dis := 0
	if attacker.get("crouched", false):
		adv += 1
	if target.get("crouched", false) or target.get("in_cover", false):
		dis += 1
	if properties.has("inaccurate"):
		dis += 1
	if properties.has("accurate"):
		adv += 1
	if adv > 0 and dis > 0:
		return 0
	if adv > 0:
		return 1
	if dis > 0:
		return -1
	return 0


## Предпросмотр: шанс нанести урон и диапазон урона.
static func preview(expr: String, armor: int, distance: int, properties: Array, mode: int) -> Dictionary:
	var dist := Dice.distribution(expr)
	if properties.has("distance_penalty"):
		var shift: int = maxi(0, distance - 1)
		dist = _shift_down(dist, shift)
	var dmg := _after_armor(dist, armor)
	if mode > 0:
		dmg = _combine(dmg, dmg, true)
	elif mode < 0:
		dmg = _combine(dmg, dmg, false)
	var chance := 0.0
	var mn := 999
	var mn_pos := 999
	var mx := 0
	var avg := 0.0
	for v in dmg.size():
		var prob: float = dmg[v]
		if prob <= 0.0:
			continue
		if v > 0:
			chance += prob
			mn_pos = mini(mn_pos, v)
		mn = mini(mn, v)
		mx = maxi(mx, v)
		avg += v * prob
	if mn == 999:
		mn = 0
	var min_pos: int = 0 if mn_pos == 999 else mn_pos
	return {"chance": chance, "min": mn, "min_pos": min_pos, "max": mx, "avg": avg}


static func _shift_down(dist: Array, k: int) -> Array:
	var out: Array = []
	out.resize(dist.size())
	for i in out.size():
		out[i] = 0.0
	for v in dist.size():
		var t: int = maxi(0, v - k)
		if t >= out.size():
			out.resize(t + 1)
		out[t] += dist[v]
	return out


static func _after_armor(dist: Array, armor: int) -> Array:
	var out: Array = []
	for v in dist.size():
		var d: int = maxi(0, v - armor)
		if d >= out.size():
			var old: int = out.size()
			out.resize(d + 1)
			for i in range(old, out.size()):
				out[i] = 0.0
		out[d] += float(dist[v])
	return out


static func _combine(a: Array, b: Array, take_max: bool) -> Array:
	var n: int = maxi(a.size(), b.size())
	var out: Array = []
	out.resize(n)
	for i in n:
		out[i] = 0.0
	for i in a.size():
		for j in b.size():
			var v: int = maxi(i, j) if take_max else mini(i, j)
			out[v] += a[i] * b[j]
	return out