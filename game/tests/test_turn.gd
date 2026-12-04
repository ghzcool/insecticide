extends RefCounted
## Ходы, действия и бой на уровне состояния.


func _units_db() -> Dictionary:
	return {
		"officer": {"name": "Officer", "hp": 10, "primary": "assault_rifle", "secondary": "pistol"},
		"medic": {"name": "Medic", "hp": 10, "primary": "smg", "secondary": "medical_kit"},
		"heavy": {"name": "Heavy", "hp": 10, "primary": "shotgun", "secondary": "pistol"},
		"sniper": {"name": "Sniper", "hp": 10, "primary": "sniper_rifle", "secondary": "pistol"},
	}


func _weapons_db() -> Dictionary:
	return {
		"assault_rifle": {"id": "assault_rifle", "damage": "1d8", "range": "ranged", "properties": []},
		"smg": {"id": "smg", "damage": "1d6", "range": "ranged", "properties": []},
		"shotgun": {"id": "shotgun", "damage": "2d6", "range": "ranged", "properties": ["distance_penalty"]},
		"sniper_rifle": {"id": "sniper_rifle", "damage": "1d10", "range": "ranged", "properties": []},
		"pistol": {"id": "pistol", "damage": "1d4", "range": "ranged", "properties": []},
		"machete": {"id": "machete", "damage": "2d6", "range": "melee", "properties": []},
		"medical_kit": {"id": "medical_kit", "damage": null, "range": "self", "properties": ["heal"], "heal": "1d4"},
	}


func _enemies_db() -> Dictionary:
	return {"large_cockroach": {"name": "Large cockroach", "hp": 5, "armor_class": 2, "move": 5, "attacks": ["bite"]}}


func _attacks_db() -> Dictionary:
	return {"bite": {"id": "bite", "damage": "1d4", "range": "melee", "properties": []}}


func _state(enemy_hp: int = 5, enemy_cell: Array = [3, 1]) -> SimState:
	var def := {
		"id": "test",
		"seed": 99,
		"size": [8, 6],
		"terrain": ["########", "#......#", "#......#", "#......#", "#......#", "########"],
		"markers": {
			"player_start": [[1, 1], [1, 2], [2, 1], [2, 2]],
			"enemy_spawns": [enemy_cell],
			"enemy_kinds": ["large_cockroach"],
		},
	}
	var s := SimState.from_map(def, _units_db(), _enemies_db(), _weapons_db(), _attacks_db())
	s.units["enemy_0"].hp = enemy_hp
	s.units["enemy_0"].max_hp = enemy_hp
	return s


func run(t) -> void:
	t.begin("turn/init")
	var s := _state()
	t.eq(s.order.size(), 5, "четыре игрока и один враг")
	t.eq(s.current_unit().id, "heavy", "первым в очереди идёт heavy (порядок по id)")
	t.eq(s.current_unit().team, "player", "первым ходит игрок")
	t.eq(s.current_unit().move_left, 5, "очки движения на старте хода")

	t.begin("turn/order")
	var ids: Array = []
	for id in s.order:
		ids.append(id)
	t.eq(ids.slice(0, 4), ["heavy", "medic", "officer", "sniper"], "игроки отсортированы по id")

	t.begin("turn/move")
	var ok := s.move_unit("heavy", Vector2i(2, 2))
	t.eq(ok, false, "занятая клетка отклонена")
	var ok2 := s.move_unit("heavy", Vector2i(2, 3))
	t.eq(ok2, true, "свободная клетка принята")
	t.eq(s.units["heavy"].cell, Vector2i(2, 3), "юнит переместился")
	t.eq(s.units["heavy"].move_left, 3, "потрачено два шага")

	t.begin("turn/too_far")
	t.eq(s.move_unit("heavy", Vector2i(6, 5)), false, "дальний ход отклонён")
	t.eq(s.units["heavy"].cell, Vector2i(2, 3), "позиция не изменилась")

	t.begin("turn/not_your_turn")
	t.eq(s.move_unit("medic", Vector2i(1, 3)), false, "чужой юнит не ходит")

	t.begin("turn/cycle")
	s.end_turn()
	t.eq(s.current_unit().id, "medic", "после heavy идёт medic")
	s.end_turn()
	s.end_turn()
	s.end_turn()
	t.eq(s.current_unit().team, "player", "после хода врагов очередь вернулась к игроку")
	t.eq(s.current_unit().id, "heavy", "круг замкнулся на heavy")

	t.begin("combat/attack")
	var s2 := _state(5, [2, 3])
	s2.units["heavy"].cell = Vector2i(2, 4)
	t.eq(s2.can_attack("heavy", "enemy_0"), true, "враг в зоне видимости")
	var res := s2.attack("heavy", "enemy_0")
	t.ok(int(res.get("damage", 0)) >= 0, "урон посчитан")
	t.eq(int(s2.units["enemy_0"].hp), maxi(0, 5 - int(res.damage)), "HP врага уменьшилось")
	t.eq(s2.units["heavy"].primary_used, true, "primary потрачен")
	t.eq(s2.can_attack("heavy", "enemy_0"), false, "второй раз за ход нельзя")

	t.begin("combat/melee_range")
	var s3 := _state(5, [6, 4])
	s3.units["heavy"].cell = Vector2i(2, 4)
	t.eq(s3.can_attack("heavy", "enemy_0"), true, "дальняя атака доступна")

	t.begin("combat/range_by_die")
	var sr := _state(5, [6, 4])
	sr.units["heavy"].cell = Vector2i(2, 4)
	t.eq(sr.attack_range(sr.units["heavy"], "secondary"), 4, "пистолет 1d4 стреляет на 4 клетки")
	t.eq(sr.can_attack("heavy", "enemy_0", "secondary"), true, "на 4 клетках пистолет достаёт")
	sr.units["heavy"].cell = Vector2i(1, 4)
	t.eq(sr.can_attack("heavy", "enemy_0", "secondary"), false, "на 5 клетках пистолет не достаёт")
	t.eq(sr.attack_range(sr.units["heavy"], "primary"), 6, "дробовик 2d6 — 6 клеток, а не 12")
	t.eq(sr.attack_range(sr.units["officer"], "primary"), 8, "винтовка 1d8 — 8 клеток")
	t.eq(sr.attack_range(sr.units["sniper"], "primary"), 10, "снайперка 1d10 — 10 клеток")
	sr.units["officer"].primary = "machete"
	t.eq(sr.attack_range(sr.units["officer"], "primary"), 1, "мачете бьёт только на соседнюю клетку")
	t.eq(sr.attack_range(sr.units["medic"], "secondary"), 1, "аптечка — только на себя")

	t.begin("combat/wall_blocks")
	var s4 := _state(5, [6, 4])
	s4.grid.set_blocked(Vector2i(4, 4), true)
	s4.units["heavy"].cell = Vector2i(2, 4)
	t.eq(s4.can_attack("heavy", "enemy_0"), false, "стена блокирует выстрел")

	t.begin("combat/heal")
	var s5 := _state()
	s5.units["medic"].cell = Vector2i(1, 3)
	s5.units["heavy"].cell = Vector2i(1, 4)
	s5.units["heavy"].hp = 4
	s5.current = s5.order.find("medic")
	s5.begin_turn()
	t.eq(s5.can_attack("medic", "heavy", "secondary"), true, "медик может лечить союзника")
	var heal := s5.attack("medic", "heavy", "secondary")
	t.ok(int(heal.get("heal", 0)) > 0, "лечение сработало")
	t.ok(int(s5.units["heavy"].hp) > 4, "HP выросло")
	t.eq(s5.units["heavy"].healing_icon, true, "иконка лечения выдана")

	t.begin("combat/dying_and_victory")
	var s6 := _state(1, [2, 3])
	s6.units["heavy"].cell = Vector2i(2, 4)
	s6.attack("heavy", "enemy_0")
	t.eq(s6.units["enemy_0"].dying, true, "враг при нуле HP умирает")
	t.eq(s6.phase, "victory", "уничтожение всех врагов даёт победу")

	t.begin("combat/enemy_turn")
	var s7 := _state(5, [3, 3])
	s7.units["heavy"].cell = Vector2i(3, 4)
	s7.current = 4
	s7.begin_turn()
	s7.run_enemy_turn()
	t.eq(s7.phase, "combat", "бой продолжается")
	t.ok(int(s7.units["heavy"].hp) < 10 or s7.units["enemy_0"].cell != Vector2i(3, 3), "враг атаковал или сдвинулся")
