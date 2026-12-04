extends RefCounted
## Дополнительные действия: рывок, подготовка, граната, передача, аптечка.


func _db() -> Dictionary:
	return {
		"units": {
			"officer": {"name": "Officer", "hp": 10, "primary": "assault_rifle", "secondary": "pistol"},
			"medic": {"name": "Medic", "hp": 10, "primary": "smg", "secondary": "medical_kit"},
			"heavy": {"name": "Heavy", "hp": 10, "primary": "shotgun", "secondary": "pistol"},
			"sniper": {"name": "Sniper", "hp": 10, "primary": "sniper_rifle", "secondary": "pistol"},
		},
		"weapons": {
			"assault_rifle": {"id": "assault_rifle", "name": "Assault rifle", "damage": "1d8", "range": "ranged", "properties": []},
			"smg": {"id": "smg", "name": "SMG", "damage": "1d6", "range": "ranged", "properties": []},
			"shotgun": {"id": "shotgun", "name": "Shotgun", "damage": "2d6", "range": "ranged", "properties": ["distance_penalty"]},
			"sniper_rifle": {"id": "sniper_rifle", "name": "Sniper rifle", "damage": "1d10", "range": "ranged", "properties": []},
			"pistol": {"id": "pistol", "name": "Pistol", "damage": "1d4", "range": "ranged", "properties": []},
			"medical_kit": {"id": "medical_kit", "name": "Medical kit", "damage": null, "range": "self", "properties": ["heal"], "heal": "1d4"},
		},
		"enemies": {"large_cockroach": {"name": "Large cockroach", "hp": 5, "armor_class": 0, "move": 5, "attacks": ["bite"]}},
		"attacks": {"bite": {"id": "bite", "name": "Bite", "damage": "1d4", "range": "melee", "properties": []}},
	}


func _state(enemy_cell: Array = [5, 1]) -> SimState:
	var db := _db()
	var def := {
		"id": "test",
		"seed": 5,
		"size": [8, 6],
		"terrain": ["########", "#......#", "#......#", "#......#", "#......#", "########"],
		"markers": {
			"player_start": [[1, 1], [1, 2], [2, 1], [2, 2]],
			"enemy_spawns": [enemy_cell],
			"enemy_kinds": ["large_cockroach"],
		},
	}
	return SimState.from_map(def, db.units, db.enemies, db.weapons, db.attacks)


func run(t) -> void:
	t.begin("actions/dash")
	var s := _state()
	var u := s.current_unit()
	var before := int(u.move_left)
	t.eq(s.dash(u.id), true, "рывок доступен")
	t.eq(int(s.units[u.id].move_left), before + 3, "рывок даёт +3 шага")
	t.eq(bool(s.units[u.id].secondary_used), true, "рывок тратит дополнительное действие")
	t.eq(s.dash(u.id), false, "второй рывок запрещён")

	t.begin("actions/prepare")
	var s2 := _state()
	var u2 := s2.current_unit()
	t.eq(s2.prepare_overwatch(u2.id), true, "подготовка доступна")
	t.eq(bool(u2.primary_used), true, "подготовка тратит основное")
	t.eq(bool(u2.secondary_used), true, "подготовка тратит дополнительное")
	t.eq(not u2.prepared.is_empty(), true, "состояние подготовки выставлено")

	t.begin("actions/overwatch")
	var s3 := _state([4, 1])
	var u3 := s3.current_unit()
	u3.cell = Vector2i(1, 1)
	u3.move_left = 5
	s3.prepare_overwatch(u3.id)
	var eid := "enemy_0"
	s3.units[eid].cell = Vector2i(3, 1)
	var hp_before := int(s3.units[eid].hp)
	s3._trigger_overwatch()
	t.ok(int(s3.units[eid].hp) < hp_before, "подготовленный выстрел сработал")
	t.eq(s3.units[u3.id].prepared.is_empty(), true, "подготовка израсходована")

	t.begin("actions/grenade")
	var s4 := _state([3, 1])
	var u4 := s4.current_unit()
	t.eq(s4.item_count(u4.id, "grenade"), 1, "граната в инвентаре")
	t.eq(s4.can_throw_grenade(u4.id, Vector2i(3, 1)), true, "бросок в радиусе доступен")
	var ehp := int(s4.units["enemy_0"].hp)
	t.eq(s4.throw_grenade(u4.id, Vector2i(3, 1)), true, "граната брошена")
	t.ok(int(s4.units["enemy_0"].hp) <= ehp, "урон по цели нанесён")
	t.eq(s4.item_count(u4.id, "grenade"), 0, "граната израсходована")

	t.begin("actions/transfer")
	var s5 := _state()
	var a := s5.order[0]
	var b := s5.order[1]
	s5.units[a].cell = Vector2i(2, 2)
	s5.units[b].cell = Vector2i(2, 3)
	s5.current = s5.order.find(a)
	s5.begin_turn()
	var count_before := s5.item_count(b, "grenade")
	t.eq(s5.transfer_item(a, b), true, "передача рядом")
	t.eq(s5.item_count(b, "grenade"), count_before + 1, "предмет перешёл союзнику")

	t.begin("actions/medkit")
	var s6 := _state()
	var medic := "medic"
	s6.units[medic].cell = Vector2i(2, 3)
	s6.units["heavy"].cell = Vector2i(3, 3)
	s6.units["heavy"].hp = 3
	s6.current = s6.order.find(medic)
	s6.begin_turn()
	t.eq(s6.item_count(medic, "medkit") >= 1, true, "аптечка есть")
	t.eq(s6.use_medkit(medic, "heavy"), true, "лечение союзника")
	t.ok(int(s6.units["heavy"].hp) > 3, "HP выросло")

	t.begin("actions/mg_needs_bonus")
	var s9 := _state([3, 1])
	var u9 := s9.current_unit()
	u9.primary = "mg"
	s9.weapons_db["mg"] = {"id": "mg", "name": "MG", "damage": "3d6", "range": "ranged", "properties": ["distance_penalty"]}
	u9.secondary_used = true
	t.eq(s9.can_attack(u9.id, "enemy_0", "primary"), false, "пулемёт без доп. действия не стреляет")
	u9.secondary_used = false
	t.eq(s9.can_attack(u9.id, "enemy_0", "primary"), true, "с доп. действием стреляет")
	s9.attack(u9.id, "enemy_0", "primary")
	t.eq(bool(s9.units[u9.id].secondary_used), true, "пулемёт съел доп. действие")

	t.begin("actions/extraction")
	var s11 := _state()
	s11.extraction = [Vector2i(6, 4), Vector2i(6, 3)]
	for id in s11.alive_units("player"):
		s11.units[id].cell = Vector2i(6, 4)
	s11._check_extraction()
	t.eq(s11.phase, "victory", "все в зоне эвакуации — победа")

	t.begin("actions/crate")
	var s12 := _state()
	s12.crates[Vector2i(3, 2)] = ["shotgun", "smg"]
	s12.grid.props[Vector2i(3, 2)] = "loot_weapon"
	var u12 := s12.current_unit()
	u12.cell = Vector2i(2, 2)
	t.eq(s12.can_open_crate(u12.id, Vector2i(3, 2)), true, "ящик рядом")
	t.eq(s12.take_from_crate(u12.id, Vector2i(3, 2), "shotgun"), true, "взял из ящика")
	t.eq(s12.item_count(u12.id, "shotgun"), 1, "предмет в инвентаре")
	t.eq(bool(u12.secondary_used), true, "взятие стоит доп. действия")

	t.begin("actions/switch")
	var s13 := _state()
	var first13: String = str(s13.current_unit().id)
	var other13 := ""
	for id in s13.order:
		if s13.units[id].team == "player" and id != first13:
			other13 = id
			break
	t.eq(s13.select_unit(other13), true, "переключение на другого бойца")
	t.eq(s13.current_unit().id, other13, "активный сменился")
	t.eq(s13.select_unit(first13), true, "можно вернуться обратно")
	t.eq(s13.current_unit().id, first13, "вернулись к первому")

	t.begin("actions/end_active")
	var s14 := _state()
	var first14: String = str(s14.current_unit().id)
	s14.end_active_turn()
	t.ok(s14.current_unit().get("team", "") == "player", "ход остался у игроков, пока есть действия")
	for id in s14.units:
		if s14.units[id].team == "player":
			s14.units[id].move_left = 0
			s14.units[id].primary_used = true
			s14.units[id].secondary_used = true
	s14.end_active_turn()
	t.eq(s14.current_unit().get("team", ""), "enemy", "когда все отработали — ход врагам")

	t.begin("actions/dash_cancel")
	var s16 := _state()
	var u16 := s16.current_unit()
	var before16 := int(u16.move_left)
	t.eq(s16.dash(u16.id), true, "рывок включён")
	t.eq(int(u16.move_left), before16 + 3, "добавлено 3 шага")
	t.eq(s16.cancel_dash(), true, "рывок можно отменить до движения")
	t.eq(int(u16.move_left), before16, "шаги вернулись")
	t.eq(bool(u16.secondary_used), false, "доп. действие вернулось")

	t.begin("actions/dash_no_cancel_after_move")
	var s17 := _state()
	var u17 := s17.current_unit()
	s17.dash(u17.id)
	var spot := Vector2i(-1, -1)
	for n in s17.grid.neighbors(u17.cell):
		if s17.unit_at(n) == "":
			spot = n
			break
	s17.move_unit(u17.id, spot)
	t.eq(s17.cancel_dash(), false, "после шага рывок не отменяется")

	t.begin("actions/finish_unit")
	var s18 := _state()
	var u18 := s18.current_unit()
	s18.finish_active_unit()
	t.eq(bool(u18.primary_used), true, "конец хода тратит основное")
	t.eq(bool(u18.secondary_used), true, "конец хода тратит дополнительное")
	t.eq(int(u18.move_left), 0, "движение обнулено")

	t.begin("actions/inventory_capacity")
	var s19 := _state()
	var u19 := s19.current_unit()
	u19.armor_id = "heavy_armor"
	u19.items = [{"id": "grenade", "count": 3}]
	t.eq(s19.inventory_capacity(u19), 3, "тяжёлая броня вмещает 3")
	t.eq(s19.inventory_used(u19), 3, "занято 3")
	t.eq(s19.has_space(u19), false, "места нет")
	s19.crates[Vector2i(3, 2)] = ["shotgun"]
	s19.grid.props[Vector2i(3, 2)] = "loot_weapon"
	u19.cell = Vector2i(2, 2)
	t.eq(s19.take_from_crate(u19.id, Vector2i(3, 2), "shotgun"), false, "в переполненный инвентарь не взять")
	u19.items = [{"id": "grenade", "count": 2}]
	t.eq(s19.take_from_crate(u19.id, Vector2i(3, 2), "shotgun"), true, "в освободившееся место берётся")

	t.begin("enemies/spawner")
	var s20 := _state()
	s20.add_unit({
		"id": "sp1", "name": "Spawner", "class_id": "small_spawner", "team": "enemy",
		"cell": Vector2i(5, 4), "hp": 4, "max_hp": 4, "armor": 0, "move": 4,
		"move_left": 0, "primary": "bite", "secondary": "", "crouched": false,
		"primary_used": false, "secondary_used": false, "dying": false,
		"healing_icon": false, "items": [], "spawns": "small", "active": true,
	})
	var before_count := s20.units.size()
	s20._spawner_spawn()
	t.ok(s20.units.size() > before_count, "спавнер выводит врага")

	t.begin("enemies/inactive_silent")
	var db21 := _db()
	var def21 := {
		"id": "t21", "seed": 1, "size": [15, 5],
		"terrain": ["###############", "#.............#", "#.............#", "#.............#", "###############"],
		"markers": {
			"player_start": [[1, 1], [1, 2], [2, 1], [2, 2]],
			"enemy_spawns": [[13, 2]],
			"enemy_kinds": ["large_cockroach"],
		},
	}
	var s21 := SimState.from_map(def21, db21.units, db21.enemies, db21.weapons, db21.attacks)
	var e21: Dictionary = s21.units["enemy_0"]
	e21.active = false
	e21.hp = 10
	s21.current = s21.order.find("enemy_0")
	s21.begin_turn()
	var start_cell: Vector2i = e21.cell
	s21.run_enemy_turn()
	t.eq(s21.units["enemy_0"].cell, start_cell, "неактивный враг вне поля зрения не двигается")

	t.begin("enemies/activate_sight")
	var s22 := _state([4, 3])
	var e22: Dictionary = s22.units["enemy_0"]
	e22.active = false
	s22.units["heavy"].cell = Vector2i(2, 3)
	s22._activate_by_sight()
	t.eq(bool(e22.active), true, "враг заметил игрока в поле зрения")

	t.begin("enemies/activate_sound")
	var s23 := _state([6, 4])
	var e23: Dictionary = s23.units["enemy_0"]
	e23.active = false
	s23._activate_by_sound(Vector2i(2, 4), 12)
	t.eq(bool(e23.active), true, "враг услышал выстрел")

	t.begin("enemies/spawner_replaced_at_start")
	var db24 := _db()
	for extra in ["large_wasp", "large_spider", "large_ant", "huge_mantis", "huge_birdeater", "huge_hornet", "huge_bug"]:
		db24.enemies[extra] = {"name": extra, "hp": 5, "armor_class": 0, "move": 5, "attacks": ["bite"]}
	var def24 := {
		"id": "t24", "seed": 11, "size": [8, 6],
		"terrain": ["########", "#......#", "#......#", "#......#", "#......#", "########"],
		"markers": {
			"player_start": [[1, 1], [1, 2], [2, 1], [2, 2]],
			"enemy_spawns": [[4, 2], [5, 3]],
			"enemy_kinds": ["small_spawner", "medium_spawner"],
		},
	}
	var s24 := SimState.from_map(def24, db24.units, db24.enemies, db24.weapons, db24.attacks)
	var small_pool := ["large_cockroach", "large_wasp", "large_spider", "large_ant"]
	var large_pool := ["huge_mantis", "huge_birdeater", "huge_hornet", "huge_bug"]
	t.ok(small_pool.has(str(s24.units["enemy_0"].class_id)), "мелкий спавнер стал случайным мелким врагом")
	t.ok(large_pool.has(str(s24.units["enemy_1"].class_id)), "средний спавнер стал случайным крупным врагом")
	t.eq(str(s24.units["enemy_0"].get("spawns", "")), "", "у заменённого врага нет спавна")

	t.begin("enemies/hive_turn")
	var db25 := _db()
	for extra in ["large_wasp", "large_spider", "large_ant"]:
		db25.enemies[extra] = {"name": extra, "hp": 3, "armor_class": 0, "move": 5, "attacks": ["bite"]}
	var def25 := {
		"id": "t25", "seed": 3, "size": [8, 6],
		"terrain": ["########", "#......#", "#......#", "#......#", "#......#", "########"],
		"markers": {
			"player_start": [[1, 1], [1, 2], [2, 1], [2, 2]],
			"enemy_spawns": [],
			"enemy_kinds": [],
			"hive": [[6, 4]],
		},
	}
	var s25 := SimState.from_map(def25, db25.units, db25.enemies, db25.weapons, db25.attacks)
	var hive_id := ""
	for id in s25.units:
		if s25.units[id].get("is_hive", false):
			hive_id = id
	t.ok(hive_id != "", "улей создан")
	var hive_before := s25.units.size()
	s25.current = s25.order.find(hive_id)
	s25.begin_turn()
	s25.run_enemy_turn(false)
	t.ok(s25.units.size() > hive_before, "улей заспавнил врага в свой ход")
	var spawned := ""
	for id in s25.units:
		if id.begins_with("spawn_"):
			spawned = id
	t.ok(spawned != "", "спавн существует")
	if spawned != "":
		t.ok(str(s25.units[spawned].name) != "Spawn", "у спавна нормальное имя")
		t.eq(s25.order.find(spawned), s25.order.find(hive_id) + 1, "спавн ходит сразу после улья")

	t.begin("enemies/tier_active")
	var db26 := _db()
	db26.enemies["large_cockroach"]["tier"] = "small"
	db26.enemies["huge_test"] = {"name": "Huge", "tier": "large", "hp": 10, "armor_class": 0, "move": 5, "attacks": ["bite"]}
	var def26 := {
		"id": "t26", "seed": 2, "size": [15, 5],
		"terrain": ["###############", "#.............#", "#.............#", "#.............#", "###############"],
		"markers": {
			"player_start": [[1, 1], [1, 2], [2, 1], [2, 2]],
			"enemy_spawns": [[13, 1], [13, 2]],
			"enemy_kinds": ["large_cockroach", "huge_test"],
		},
	}
	var s26 := SimState.from_map(def26, db26.units, db26.enemies, db26.weapons, db26.attacks)
	t.eq(bool(s26.units["enemy_0"].active), true, "мелкий враг активен")
	t.eq(bool(s26.units["enemy_1"].active), false, "крупный враг спит")

	t.begin("enemies/wake_on_player_move")
	var db27 := _db()
	db27.enemies["huge_test"] = {"name": "Huge", "tier": "large", "hp": 10, "armor_class": 0, "move": 5, "attacks": ["bite"]}
	var def27 := {
		"id": "t27", "seed": 2, "size": [15, 5],
		"terrain": ["###############", "#.............#", "#.............#", "#.............#", "###############"],
		"markers": {
			"player_start": [[1, 2], [2, 2], [1, 3], [2, 3]],
			"enemy_spawns": [[13, 2]],
			"enemy_kinds": ["huge_test"],
		},
	}
	var s27 := SimState.from_map(def27, db27.units, db27.enemies, db27.weapons, db27.attacks)
	var e27: Dictionary = s27.units["enemy_0"]
	t.eq(bool(e27.active), false, "враг спит до сближения")
	var p27 := s27.current_unit()
	p27.move_left = 10
	t.eq(s27.move_unit(p27.id, Vector2i(5, 2)), true, "игрок подошёл")
	t.eq(bool(e27.active), true, "враг проснулся после шага игрока в поле зрения")

	t.begin("enemies/wake_on_own_turn")
	var s28 := SimState.from_map(def27, db27.units, db27.enemies, db27.weapons, db27.attacks)
	var e28: Dictionary = s28.units["enemy_0"]
	s28.units["heavy"].cell = Vector2i(12, 2)
	s28.current = s28.order.find("enemy_0")
	s28.begin_turn()
	s28.run_enemy_turn(true)
	t.eq(bool(e28.active), true, "враг замечает игрока в свой ход")

	t.begin("enemies/approach_fallback")
	var db29 := _db()
	db29.enemies["huge_test"] = {"name": "Huge", "tier": "large", "hp": 10, "armor_class": 0, "move": 5, "attacks": ["bite"]}
	var def29 := {
		"id": "t29", "seed": 2, "size": [7, 5],
		"terrain": ["#######", "##.##.#", "##.##.#", "#.....#", "#######"],
		"markers": {
			"player_start": [[2, 1], [5, 3], [5, 2], [5, 1]],
			"enemy_spawns": [[1, 3]],
			"enemy_kinds": ["huge_test"],
		},
	}
	var s29 := SimState.from_map(def29, db29.units, db29.enemies, db29.weapons, db29.attacks)
	var e29: Dictionary = s29.units["enemy_0"]
	e29.active = true
	var start29: Vector2i = e29.cell
	s29.current = s29.order.find("enemy_0")
	s29.begin_turn()
	s29.run_enemy_turn(true)
	t.ok(e29.cell != start29, "если ближайший игрок недостижим, враг идёт к другому")

	t.begin("enemies/wake_on_damage")
	var db30 := _db()
	db30.enemies["huge_test"] = {"name": "Huge", "tier": "large", "hp": 10, "armor_class": 0, "move": 5, "attacks": ["bite"]}
	var def30 := {
		"id": "t30", "seed": 2, "size": [15, 5],
		"terrain": ["###############", "#.............#", "#.............#", "#.............#", "###############"],
		"markers": {
			"player_start": [[1, 2], [2, 2], [1, 3], [2, 3]],
			"enemy_spawns": [[13, 2]],
			"enemy_kinds": ["huge_test"],
		},
	}
	var s30 := SimState.from_map(def30, db30.units, db30.enemies, db30.weapons, db30.attacks)
	var e30: Dictionary = s30.units["enemy_0"]
	t.eq(bool(e30.active), false, "враг спит до выстрела")
	var p30 := s30.current_unit()
	p30.cell = Vector2i(11, 2)
	var res30 := s30.attack(p30.id, "enemy_0")
	t.ok(int(res30.get("damage", 0)) >= 0, "выстрел прошёл")
	t.eq(bool(e30.active), true, "враг проснулся от попадания")

	t.begin("enemies/approach_cluster")
	var db31 := _db()
	db31.enemies["huge_test"] = {"name": "Huge", "tier": "large", "hp": 10, "armor_class": 0, "move": 5, "attacks": ["bite"]}
	var def31 := {
		"id": "t31", "seed": 2, "size": [9, 5],
		"terrain": ["#########", "#.......#", "#.......#", "#....#..#", "#########"],
		"markers": {
			"player_start": [[5, 2], [4, 2], [6, 2], [5, 1]],
			"enemy_spawns": [[2, 2]],
			"enemy_kinds": ["huge_test"],
		},
	}
	var s31 := SimState.from_map(def31, db31.units, db31.enemies, db31.weapons, db31.attacks)
	var e31: Dictionary = s31.units["enemy_0"]
	e31.active = true
	var start31: Vector2i = e31.cell
	s31.current = s31.order.find("enemy_0")
	s31.begin_turn()
	s31.run_enemy_turn(true)
	t.ok(e31.cell != start31, "враг подходит к игроку, окружённому союзниками")

	t.begin("extraction/exit_fallback")
	var db33 := _db()
	var def33 := {
		"id": "ex", "seed": 1, "size": [6, 4],
		"terrain": ["######", "#....#", "#....#", "######"],
		"markers": {
			"player_start": [[1, 1], [2, 1], [3, 1], [4, 1]],
			"enemy_spawns": [[5, 2]],
			"enemy_kinds": ["large_cockroach"],
			"exit": [[1, 1], [2, 1], [3, 1], [4, 1]],
		},
	}
	var s33 := SimState.from_map(def33, db33.units, db33.enemies, db33.weapons, db33.attacks)
	t.eq(s33.phase, "victory", "exit без extraction считается зоной эвакуации")

	t.begin("extraction/not_all")
	var def34 := {
		"id": "ex2", "seed": 1, "size": [6, 4],
		"terrain": ["######", "#....#", "#....#", "######"],
		"markers": {
			"player_start": [[1, 1], [2, 1], [3, 1], [4, 2]],
			"enemy_spawns": [[5, 2]],
			"enemy_kinds": ["large_cockroach"],
			"exit": [[1, 1], [2, 1], [3, 1], [4, 1]],
		},
	}
	var s34 := SimState.from_map(def34, db33.units, db33.enemies, db33.weapons, db33.attacks)
	t.eq(s34.phase, "combat", "победа только когда на выходе все живые")

	t.begin("actions/corpse_walkable")
	var s35 := _state([3, 1])
	var e35: Dictionary = s35.units["enemy_0"]
	e35.dying = true
	e35.hp = 0
	var p35: Dictionary = s35.current_unit()
	t.eq(s35.can_move(p35.id, Vector2i(3, 1)), true, "Ð½Ð° ÐºÐ»ÐµÑ‚ÐºÑƒ Ñ Ñ‚Ñ€ÑƒÐ¿Ð¾Ð¼ Ð¼Ð¾Ð¶Ð½Ð¾ Ð²ÑÑ‚Ð°Ñ‚ÑŒ")
	var living35 := _state([3, 1])
	t.eq(living35.can_move(living35.current_unit().id, Vector2i(3, 1)), false, "Ð¶Ð¸Ð²Ð¾Ð¹ Ð²Ñ€Ð°Ð³ ÐºÐ»ÐµÑ‚ÐºÑƒ Ð½Ðµ Ð¾ÑÐ²Ð¾Ð±Ð¾Ð¶Ð´Ð°ÐµÑ‚")
	var moved35 := s35.move_unit(p35.id, Vector2i(3, 1))
	t.eq(moved35, true, "Ð¿ÐµÑ€ÐµÑ…Ð¾Ð´ Ð½Ð° Ñ‚Ñ€ÑƒÐ¿ Ð²Ñ‹Ð¿Ð¾Ð»Ð½ÑÐµÑ‚ÑÑ")
	t.eq(s35.units[p35.id].cell, Vector2i(3, 1), "Ð±Ð¾ÐµÑ† ÑÑ‚Ð¾Ð¸Ñ‚ Ð½Ð° ÐºÐ»ÐµÑ‚ÐºÐµ Ñ‚Ñ€ÑƒÐ¿Ð°")

	t.begin("actions/corpse_stack")
	var s36 := _state([3, 1])
	s36.units["enemy_0"].dying = true
	s36.units["enemy_0"].hp = 0
	var p36: Dictionary = s36.current_unit()
	p36.cell = Vector2i(3, 1)
	t.eq(s36.unit_at(Vector2i(3, 1)), p36.id, "живой юнит приоритетнее трупа на клетке")
	t.eq(s36.unit_at(Vector2i(3, 1), false), p36.id, "без учёта трупов находится живой")

	t.begin("enemies/hive_spawn_surrounded")
	var db37 := _db()
	var def37 := {
		"id": "t37", "seed": 4, "size": [7, 6],
		"terrain": ["#######", "#.....#", "#.....#", "#.....#", "#.....#", "#######"],
		"markers": {
			"player_start": [[5, 1], [5, 2], [5, 3], [5, 4]],
			"enemy_spawns": [],
			"enemy_kinds": [],
			"hive": [[2, 2]],
		},
	}
	var s37 := SimState.from_map(def37, db37.units, db37.enemies, db37.weapons, db37.attacks)
	var hive37: Dictionary = s37.units["hive_0"]
	hive37.active = false
	s37.units["officer"].cell = Vector2i(3, 2)
	s37.units["medic"].cell = Vector2i(2, 1)
	s37.units["heavy"].cell = Vector2i(2, 3)
	s37.units["sniper"].cell = Vector2i(1, 2)
	s37.current = s37.order.find("hive_0")
	s37.begin_turn()
	var before37 := s37.units.size()
	s37.run_enemy_turn(true)
	t.ok(s37.units.size() > before37, "улей спавнит, даже когда соседние клетки заняты")
	t.eq(bool(hive37.active), true, "улей активен в свой ход")
