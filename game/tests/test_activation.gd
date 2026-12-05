extends RefCounted
## Активация средних (tier == large) врагов: зрение, звук, попадание, ход.
## Границы: ровно 10 клеток видно, 11 — нет; стена и объект закрывают обзор,
## но не звук; попадание и свой ход будят; мелкий враг активен всегда.
## Дистанция — манхэттенская, как Combat.distance.


func _db() -> Dictionary:
	var enemies := {
		"large_test": {"name": "Large test", "tier": "large", "hp": 10, "armor_class": 0, "move": 4, "attacks": ["bite"]},
		"small_test": {"name": "Small test", "tier": "small", "hp": 5, "armor_class": 0, "move": 5, "attacks": ["bite"]},
	}
	return {
		"units": {
			"officer": {"name": "Officer", "hp": 10, "primary": "pistol", "secondary": "pistol"},
			"medic": {"name": "Medic", "hp": 10, "primary": "pistol", "secondary": "pistol"},
			"heavy": {"name": "Heavy", "hp": 10, "primary": "pistol", "secondary": "pistol"},
			"sniper": {"name": "Sniper", "hp": 10, "primary": "pistol", "secondary": "pistol"},
		},
		"weapons": {
			"pistol": {"id": "pistol", "name": "Pistol", "damage": "1d4", "range": "ranged", "properties": []},
		},
		"enemies": enemies,
		"attacks": {
			"bite": {"id": "bite", "name": "Bite", "damage": "1d4", "range": "melee", "properties": []},
		},
	}


## 15x4: коридор x=1..13. Враг в (13,1), отряд в x<=3 — все дальше 10 клеток.
## wall_x — стена в коридоре, props — объекты (тоже закрывают обзор).
func _state(kind: String = "large_test", wall_x: int = -1, props: Array = []) -> SimState:
	var row := "#.............#"
	if wall_x >= 0:
		row = row.substr(0, wall_x) + "#" + row.substr(wall_x + 1)
	var db := _db()
	var def := {
		"id": "activation", "seed": 7, "size": [15, 4],
		"terrain": ["###############", row, "#.............#", "###############"],
		"props": props,
		"markers": {
			"player_start": [[1, 1], [1, 2], [2, 2], [3, 2]],
			"enemy_spawns": [[13, 1]],
			"enemy_kinds": [kind],
		},
	}
	return SimState.from_map(def, db.units, db.enemies, db.weapons, db.attacks)


func run(t) -> void:
	t.begin("activation/tier")
	var s0 := _state("small_test")
	t.eq(bool(s0.units["enemy_0"].active), true, "мелкий враг активен с первого хода")
	var s1 := _state()
	t.eq(bool(s1.units["enemy_0"].active), false, "средний враг спит, пока не заметил отряд")

	t.begin("activation/sight_range_10")
	var s2 := _state()
	var e2: Dictionary = s2.units["enemy_0"]
	e2.active = false
	s2.units["officer"].cell = Vector2i(3, 1)
	s2._activate_by_sight()
	t.eq(bool(e2.active), true, "на дистанции 10 в чистом коридоре враг просыпается")

	t.begin("activation/sight_range_11")
	var s3 := _state()
	var e3: Dictionary = s3.units["enemy_0"]
	e3.active = false
	s3.units["officer"].cell = Vector2i(2, 1)
	s3._activate_by_sight()
	t.eq(bool(e3.active), false, "на дистанции 11 враг не просыпается")

	t.begin("activation/sight_wall")
	var s4 := _state("large_test", 7)
	var e4: Dictionary = s4.units["enemy_0"]
	e4.active = false
	s4.units["officer"].cell = Vector2i(3, 1)
	s4._activate_by_sight()
	t.eq(bool(e4.active), false, "стена закрывает обзор")

	t.begin("activation/sight_prop")
	var s5 := _state("large_test", -1, [{"cell": [7, 1], "type": "cabinet"}])
	var e5: Dictionary = s5.units["enemy_0"]
	e5.active = false
	s5.units["officer"].cell = Vector2i(3, 1)
	s5._activate_by_sight()
	t.eq(bool(e5.active), false, "объект-укрытие закрывает обзор")

	t.begin("activation/move_into_sight")
	var s6 := _state()
	var e6: Dictionary = s6.units["enemy_0"]
	e6.active = false
	var p6: Dictionary = s6.current_unit()
	p6.cell = Vector2i(2, 1)  # 11 клеток
	t.eq(s6.move_unit(p6.id, Vector2i(3, 1)), true, "боец шагнул в коридор")
	t.eq(bool(e6.active), true, "шаг в поле зрения (10) будит врага")

	t.begin("activation/move_blocked_sight")
	var s7 := _state("large_test", 7)
	var e7: Dictionary = s7.units["enemy_0"]
	e7.active = false
	var p7: Dictionary = s7.current_unit()
	p7.cell = Vector2i(2, 1)
	t.eq(s7.move_unit(p7.id, Vector2i(3, 1)), true, "боец шагнул за стеной")
	t.eq(bool(e7.active), false, "стена не даёт заметить шаг")

	t.begin("activation/own_turn")
	var s8 := _state()
	var e8: Dictionary = s8.units["enemy_0"]
	e8.active = false
	s8.units["officer"].cell = Vector2i(3, 1)
	s8.current = s8.order.find("enemy_0")
	s8.begin_turn()
	s8.run_enemy_turn(true)
	t.eq(bool(e8.active), true, "в свой ход враг замечает отряд")

	t.begin("activation/sound_range_10")
	var s9 := _state()
	var e9: Dictionary = s9.units["enemy_0"]
	e9.active = false
	s9._activate_by_sound(Vector2i(3, 1), 10)
	t.eq(bool(e9.active), true, "выстрел в радиусе дальности будит")

	t.begin("activation/sound_range_9")
	var s10 := _state()
	var e10: Dictionary = s10.units["enemy_0"]
	e10.active = false
	s10._activate_by_sound(Vector2i(3, 1), 9)
	t.eq(bool(e10.active), false, "выстрел за радиусом не будит")

	t.begin("activation/sound_through_wall")
	var s11 := _state("large_test", 7)
	var e11: Dictionary = s11.units["enemy_0"]
	e11.active = false
	s11._activate_by_sound(Vector2i(3, 1), 10)
	t.eq(bool(e11.active), true, "звук проходит сквозь стену")

	t.begin("activation/damage")
	var s12 := _state()
	var e12: Dictionary = s12.units["enemy_0"]
	e12.active = false
	e12.hp = 5
	s12._wake_if_damaged(e12)
	t.eq(bool(e12.active), true, "попадание будит врага")
	var e12b: Dictionary = s12.units["enemy_0"]
	e12b.active = false
	e12b.hp = 0
	s12._wake_if_damaged(e12b)
	t.eq(bool(e12b.active), false, "убитый враг не просыпается")

	t.begin("activation/sleep_skips_turn")
	var s13 := _state()
	var e13: Dictionary = s13.units["enemy_0"]
	e13.active = false
	s13.current = s13.order.find("enemy_0")
	s13.begin_turn()
	var was: Vector2i = e13.cell
	s13.run_enemy_turn(true)
	t.eq(e13.cell, was, "спящий враг пропускает ход")
	t.eq(bool(e13.active), false, "и остаётся спящим, если никого не видит и не слышит")

	t.begin("activation/path_pass")
	var db32 := _db()
	var def32 := {
		"id": "pass", "seed": 2, "size": [25, 5],
		"terrain": [
			"#########################",
			"#.......................#",
			"#.......................#",
			"#.......................#",
			"#########################",
		],
		"markers": {
			"player_start": [[1, 1], [1, 2], [1, 3], [2, 3]],
			"enemy_spawns": [[12, 2]],
			"enemy_kinds": ["large_test"],
		},
	}
	var s32 := SimState.from_map(def32, db32.units, db32.enemies, db32.weapons, db32.attacks)
	var e32: Dictionary = s32.units["enemy_0"]
	t.eq(bool(e32.active), false, "до пробега враг спит")
	var p32: Dictionary = s32.units["heavy"]
	p32.move_left = 30
	t.eq(s32.move_unit("heavy", Vector2i(23, 3)), true, "боец пробежал мимо")
	t.eq(bool(e32.active), true, "враг заметил отряд по пути, хотя конец хода вне зрения")

	t.begin("activation/sight_5")
	var s14 := _state()
	var e14: Dictionary = s14.units["enemy_0"]
	e14.active = false
	s14.units["officer"].cell = Vector2i(8, 1)
	s14._activate_by_sight()
	t.eq(bool(e14.active), true, "на 5 клетках по прямой видимости враг просыпается")

	t.begin("activation/wake_wall_4")
	var s15 := _state("large_test", 10)
	var e15: Dictionary = s15.units["enemy_0"]
	e15.active = false
	s15.units["officer"].cell = Vector2i(9, 1)
	s15._activate_by_sight()
	t.eq(bool(e15.active), true, "в радиусе 4 клеток стена не мешает")

	t.begin("activation/wall_5")
	var s16 := _state("large_test", 10)
	var e16: Dictionary = s16.units["enemy_0"]
	e16.active = false
	s16.units["officer"].cell = Vector2i(8, 1)
	s16._activate_by_sight()
	t.eq(bool(e16.active), false, "на 5 клетках стена всё ещё закрывает обзор")
