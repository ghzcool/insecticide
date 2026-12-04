extends RefCounted
## Бой: кубики, броня, дистанция, преимущество, лечение.


func _rng(seed_value: int = 7) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func run(t) -> void:
	t.begin("dice/parse")
	var p := Dice.parse("2d6+1")
	t.eq(int(p.count), 2, "два кубика")
	t.eq(int(p.sides), 6, "грань d6")
	t.eq(int(p.modifier), 1, "модификатор +1")
	var pm := Dice.parse("1d8-2")
	t.eq(int(pm.modifier), -2, "отрицательный модификатор")
	t.eq(Dice.max_value("2d6+1"), 13, "максимум 13")

	t.begin("dice/roll_range")
	var r := _rng()
	for i in 200:
		var v := Dice.roll("1d6", r)
		t.ok(v >= 1 and v <= 6, "бросок 1d6 в диапазоне")

	t.begin("combat/armor")
	var a := {"cell": Vector2i(0, 0), "crouched": false}
	var b := {"cell": Vector2i(1, 0), "armor": 2, "crouched": false}
	var res := Combat.resolve(a, b, "1d4", [], _rng())
	t.ok(int(res.damage) >= 0, "урон не отрицательный")
	t.eq(int(res.armor), 2, "броня учтена")

	t.begin("combat/armor_floor")
	var r2 := _rng(3)
	var res2 := Combat.resolve(a, b, "1d4", [], r2)
	t.eq(int(res2.damage), maxi(0, int(res2.raw) - 2), "урон = бросок - броня")

	t.begin("combat/distance_penalty")
	var far := {"cell": Vector2i(3, 0), "armor": 0, "crouched": false}
	var r3 := _rng(11)
	var res3 := Combat.resolve(a, far, "2d6", ["distance_penalty"], r3)
	t.eq(int(res3.distance), 3, "дистанция 3")
	t.ok(int(res3.raw) <= 12 - 2, "штраф за дистанцию применён")

	t.begin("combat/advantage")
	var crouched := {"cell": Vector2i(0, 0), "crouched": true}
	var plain := {"cell": Vector2i(1, 0), "crouched": false}
	t.eq(Combat.advantage_mode(crouched, plain, []), 1, "присед даёт преимущество")
	t.eq(Combat.advantage_mode(crouched, {"cell": Vector2i(1, 0), "crouched": true}, []), 0, "преимущество и помеха гасятся")
	t.eq(Combat.advantage_mode({"crouched": false}, {"crouched": false, "in_cover": true}, []), -1, "укрытие даёт помеху")

	t.begin("los/wall")
	var g := Grid.new(5, 5)
	g.set_blocked(Vector2i(2, 0), true)
	t.eq(LineOfSight.visible(g, Vector2i(0, 0), Vector2i(4, 0)), false, "стена блокирует")
	t.eq(LineOfSight.visible(g, Vector2i(0, 1), Vector2i(4, 1)), true, "без стены видно")
