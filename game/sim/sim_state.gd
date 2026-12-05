class_name SimState
extends RefCounted
## Состояние боя: сетка, юниты, очередь, действия, бой, ИИ.
## Никаких сцен и рендера — всё гоняется headless.

signal unit_moved(unit_id: String, path: Array)
signal turn_changed(unit_id: String)
signal action_failed(unit_id: String, reason: String)
signal attacked(attacker_id: String, target_id: String, result: Dictionary)
signal unit_died(unit_id: String)
signal logged(text: String)
signal battle_over(player_won: bool)

## Средний враг просыпается в радиусе 4 клеток сквозь стены (360°) или видит
## отряд в радиусе 10 клеток по прямой видимости.
const WAKE_RADIUS := 4
const SIGHT_RADIUS := 10
signal inventory_changed(unit_id: String)
signal unit_spawned(unit_id: String)

var grid: Grid
var units: Dictionary = {}
var order: Array[String] = []
var current: int = 0
var rng := RandomNumberGenerator.new()
var phase := "combat"      # combat | victory | defeat
var weapons_db: Dictionary = {}
var attacks_db: Dictionary = {}
var turn_count := 1
var auto_enemy := true
var rounds_started := 0
const ARMOR_CAP := {"officer_uniform": 8, "light_armor": 6, "medium_armor": 4, "heavy_armor": 3}
var dash_active := false
var dash_snapshot := 0
var extraction: Array[Vector2i] = []
var crates: Dictionary = {}
var bestiary: Dictionary = {}


static func from_map(def: Dictionary, units_db: Dictionary, enemies_db: Dictionary,
		weapons_db: Dictionary = {}, attacks_db: Dictionary = {}) -> SimState:
	var s := SimState.new()
	s.grid = Grid.from_map(def)
	s.weapons_db = weapons_db
	s.attacks_db = attacks_db
	for eid in enemies_db:
		s.bestiary[eid] = str(enemies_db[eid].get("name", eid))
	s.rng.seed = int(def.get("seed", 12345))

	var classes: Array = ["officer", "medic", "heavy", "sniper"]
	var starts: Array = def.get("markers", {}).get("player_start", [])
	for i in classes.size():
		if i >= starts.size():
			break
		var cell_arr: Array = starts[i]
		var class_id: String = classes[i]
		var stats: Dictionary = units_db.get(class_id, {})
		s.add_unit({
			"id": class_id,
			"name": str(stats.get("name", class_id)),
			"class_id": class_id,
			"team": "player",
			"cell": _free_cell(s.grid, s.units, Vector2i(int(cell_arr[0]), int(cell_arr[1]))),
			"hp": int(stats.get("hp", 10)),
			"max_hp": int(stats.get("hp", 10)),
			"armor": 1,
			"armor_id": str(stats.get("armor", "light_armor")),
			"move": 5,
			"move_left": 0,
			"primary": str(stats.get("primary", "assault_rifle")),
			"secondary": str(stats.get("secondary", "pistol")),
			"crouched": false,
			"primary_used": false,
			"secondary_used": false,
			"dying": false,
			"healing_icon": false,
			"items": _starting_items(class_id),
		})

	var hives: Array = def.get("markers", {}).get("hive", [])
	for hi in hives.size():
		var hc: Array = hives[hi]
		s.add_unit({
			"id": "hive_%d" % hi,
			"name": "Hive",
			"class_id": "hive",
			"team": "enemy",
			"cell": Vector2i(int(hc[0]), int(hc[1])),
			"hp": 10,
			"max_hp": 10,
			"armor": 0,
			"move": 0,
			"move_left": 0,
			"primary": "",
			"secondary": "",
			"crouched": false,
			"primary_used": false,
			"secondary_used": false,
			"dying": false,
			"healing_icon": false,
			"is_hive": true,
			"active": true,
			"spawns": "",
			"items": [],
		})

	var spawns: Array = def.get("markers", {}).get("enemy_spawns", [])
	var kinds: Array = def.get("markers", {}).get("enemy_kinds", [])
	for i in spawns.size():
		var cell_arr: Array = spawns[i]
		var kind: String = "large_cockroach"
		if i < kinds.size():
			kind = str(kinds[i])
		if kind == "small_spawner":
			var pool_s := ["large_cockroach", "large_wasp", "large_spider", "large_ant"]
			kind = pool_s[s.rng.randi_range(0, pool_s.size() - 1)]
		elif kind == "medium_spawner":
			var pool_m := ["huge_mantis", "huge_birdeater", "huge_hornet", "huge_bug"]
			kind = pool_m[s.rng.randi_range(0, pool_m.size() - 1)]
		var enemy: Dictionary = enemies_db.get(kind, {})
		if enemy.is_empty():
			continue
		var eid := "enemy_%d" % i
		s.add_unit({
			"id": eid,
			"name": str(enemy.get("name", kind)),
			"class_id": kind,
			"team": "enemy",
			"cell": _free_cell(s.grid, s.units, Vector2i(int(cell_arr[0]), int(cell_arr[1]))),
			"hp": int(enemy.get("hp", 5)),
			"max_hp": int(enemy.get("hp", 5)),
			"armor": int(enemy.get("armor_class", 0)),
			"move": int(enemy.get("move", 5)),
			"move_left": 0,
			"primary": str((enemy.get("attacks", ["bite"]) as Array)[0]),
			"secondary": "",
			"crouched": false,
			"primary_used": false,
			"secondary_used": false,
			"dying": false,
			"healing_icon": false,
			"spawns": "",
			"active": str(enemy.get("tier", "small")) != "large",
		})

	var exit_cells: Array = def.get("markers", {}).get("exit", [])
	var extraction_cells: Array = def.get("markers", {}).get("extraction", [])
	if extraction_cells.is_empty():
		extraction_cells = exit_cells
	for cell in extraction_cells:
		s.extraction.append(Vector2i(int(cell[0]), int(cell[1])))
	for cell in s.grid.props:
		var kind := str(s.grid.props[cell])
		if kind == "loot_weapon":
			s.crates[cell] = ["smg", "shotgun", "sniper_rifle"]
		elif kind == "loot_armor":
			s.crates[cell] = ["medium_armor", "heavy_armor", "light_armor"]

	s._reset_players()
	s._build_order()
	s.begin_turn()
	s._check_extraction()
	return s


static func _free_cell(g: Grid, units_so_far: Dictionary, from: Vector2i) -> Vector2i:
	var q: Array[Vector2i] = [from]
	var seen := {from: true}
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if g.is_walkable(c):
			var busy := false
			for id in units_so_far:
				if units_so_far[id].cell == c:
					busy = true
					break
			if not busy:
				return c
		for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nn: Vector2i = c + n
			if g.is_inside(nn) and not seen.has(nn):
				seen[nn] = true
				q.append(nn)
	return from
func add_unit(u: Dictionary) -> void:
	units[str(u.id)] = u


static func _starting_items(class_id: String) -> Array:
	var items: Array = [{"id": "grenade", "count": 1}]
	if class_id == "medic":
		items = [{"id": "medkit", "count": 2}, {"id": "grenade", "count": 1}]
	elif class_id == "officer":
		items = [{"id": "medkit", "count": 1}, {"id": "grenade", "count": 1}]
	else:
		items = [{"id": "grenade", "count": 1}]
	return items


func inventory_capacity(u: Dictionary) -> int:
	return int(ARMOR_CAP.get(str(u.get("armor_id", "light_armor")), 6))


func inventory_used(u: Dictionary) -> int:
	var total := 0
	for it in u.get("items", []):
		total += int(it.count)
	return total


func has_space(u: Dictionary, add: int = 1) -> bool:
	return inventory_used(u) + add <= inventory_capacity(u)


func item_count(unit_id: String, item_id: String) -> int:
	var u: Dictionary = units.get(unit_id, {})
	for it in u.get("items", []):
		if str(it.id) == item_id:
			return int(it.count)
	return 0


func _take_item(unit_id: String, item_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	var list: Array = u.get("items", [])
	for i in range(list.size()):
		if str(list[i].id) == item_id and int(list[i].count) > 0:
			list[i].count = int(list[i].count) - 1
			if int(list[i].count) <= 0:
				list.remove_at(i)
			inventory_changed.emit(unit_id)
			return true
	return false


func _give_item(unit_id: String, item_id: String) -> void:
	var u: Dictionary = units.get(unit_id, {})
	var list: Array = u.get("items", [])
	for it in list:
		if str(it.id) == item_id:
			it.count = int(it.count) + 1
			inventory_changed.emit(unit_id)
			return
	list.append({"id": item_id, "count": 1})
	u["items"] = list
	inventory_changed.emit(unit_id)


func add_item(unit_id: String, item_id: String) -> void:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty():
		return
	_give_item(unit_id, item_id)


func assign_item(unit_id: String, slot: String, item_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.id != current_unit().get("id", ""):
		return false
	if slot != "primary" and slot != "secondary":
		return false
	if slot == "primary" and not weapons_db.has(item_id):
		return false
	if item_count(unit_id, item_id) <= 0:
		return false
	if not _take_item(unit_id, item_id):
		return false
	if u.get("secondary_used", false):
		return false
	var old := str(u.get(slot, ""))
	u[slot] = item_id
	if old != "":
		_give_item(unit_id, old)
	u.secondary_used = true
	inventory_changed.emit(unit_id)
	logged.emit("%s меняет снаряжение: %s → %s" % [u.name, item_id, slot])
	return true
func can_throw_grenade(unit_id: String, cell: Vector2i) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.id != current_unit().get("id", ""):
		return false
	if u.get("secondary_used", false) or item_count(unit_id, "grenade") <= 0:
		return false
	if not grid.is_inside(cell):
		return false
	return Combat.distance(u.cell, cell) <= 4


func throw_grenade(unit_id: String, cell: Vector2i) -> bool:
	if not can_throw_grenade(unit_id, cell):
		return false
	var u: Dictionary = units[unit_id]
	if not _take_item(unit_id, "grenade"):
		return false
	u.secondary_used = true
	logged.emit("%s бросает гранату" % u.name)
	for id in units:
		var t: Dictionary = units[id]
		if t.hp <= 0:
			continue
		if Combat.distance(t.cell, cell) <= 1:
			var res := Combat.resolve({"cell": cell, "crouched": false}, t, "1d6", [], rng)
			t.hp = maxi(0, int(t.hp) - int(res.damage))
			_wake_if_damaged(t)
			attacked.emit(unit_id, id, res)
			if t.hp == 0:
				t.dying = true
				unit_died.emit(id)
				logged.emit("%s погибает от взрыва" % t.name)
	_check_end()
	return true


func can_transfer(unit_id: String, target_id: String) -> bool:
	var a: Dictionary = units.get(unit_id, {})
	var t: Dictionary = units.get(target_id, {})
	if a.is_empty() or t.is_empty() or a.team != t.team:
		return false
	if a.id != current_unit().get("id", ""):
		return false
	if a.get("secondary_used", false):
		return false
	if Combat.distance(a.cell, t.cell) > 1:
		return false
	for it in a.get("items", []):
		if int(it.count) > 0:
			return true
	return false


func transfer_item(unit_id: String, target_id: String) -> bool:
	if not can_transfer(unit_id, target_id):
		return false
	var a: Dictionary = units[unit_id]
	var list: Array = a.get("items", [])
	if list.is_empty():
		return false
	var item_id := str(list[0].id)
	if not _take_item(unit_id, item_id):
		return false
	_give_item(target_id, item_id)
	a.secondary_used = true
	logged.emit("%s передаёт %s → %s" % [a.name, item_id, units[target_id].name])
	return true


func use_medkit(unit_id: String, target_id: String) -> bool:
	var a: Dictionary = units.get(unit_id, {})
	var t: Dictionary = units.get(target_id, {})
	if a.is_empty() or t.is_empty() or a.team != t.team:
		return false
	if item_count(unit_id, "medkit") <= 0 or a.get("secondary_used", false):
		return false
	if Combat.distance(a.cell, t.cell) > 1 or t.get("healing_icon", false) or int(t.hp) >= int(t.max_hp):
		return false
	if not _take_item(unit_id, "medkit"):
		return false
	var amount := Dice.roll("1d4", rng)
	t.hp = mini(int(t.max_hp), int(t.hp) + amount)
	t.dying = false
	t.healing_icon = true
	a.secondary_used = true
	logged.emit("%s лечит %s на %d" % [a.name, t.name, amount])
	attacked.emit(unit_id, target_id, {"damage": -amount, "heal": true})
	return true


func _build_order() -> void:
	order.clear()
	for id in units:
		if units[id].team == "player":
			order.append(id)
	order.sort()
	for id in units:
		if units[id].team == "enemy":
			order.append(id)
	order.sort_custom(func(a, b):
		if units[a].team != units[b].team:
			return units[a].team == "player"
		return a < b)


func current_unit() -> Dictionary:
	if order.is_empty():
		return {}
	return units.get(order[current % order.size()], {})


func unit_at(cell: Vector2i, include_dying: bool = true) -> String:
	var dead := ""
	for id in units:
		var u: Dictionary = units[id]
		if u.cell != cell:
			continue
		if not u.get("dying", false):
			return id
		dead = id
	return dead if include_dying else ""


func alive_units(team: String = "") -> Array[String]:
	var out: Array[String] = []
	for id in units:
		var u: Dictionary = units[id]
		if u.hp > 0 and (team == "" or u.team == team):
			out.append(id)
	return out


func has_actions(u: Dictionary) -> bool:
	if u.is_empty() or u.get("dying", false):
		return false
	return int(u.get("move_left", 0)) > 0 or not u.get("primary_used", false) or not u.get("secondary_used", false)


func finish_active_unit() -> void:
	var u := current_unit()
	if u.is_empty() or u.get("team", "") != "player":
		return
	u.move_left = 0
	u.primary_used = true
	u.secondary_used = true
	dash_active = false
	logged.emit("%s заканчивает ход" % u.name)
	end_active_turn()


func end_active_turn() -> void:
	if order.is_empty() or phase != "combat":
		return
	var u := current_unit()
	if u.get("team", "") != "player":
		return
	for i in range(1, order.size() + 1):
		var idx := (current + i) % order.size()
		var cid := order[idx]
		var cu: Dictionary = units[cid]
		if cu.get("team", "") == "player" and has_actions(cu):
			current = idx
			turn_changed.emit(cid)
			return
	for i in range(1, order.size() + 1):
		var idx2 := (current + i) % order.size()
		if units[order[idx2]].get("team", "") == "enemy":
			current = idx2
			begin_turn()
			return
	_check_end()


func select_unit(unit_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.team != "player" or not has_actions(u):
		return false
	if current_unit().get("team", "") != "player" or phase != "combat":
		return false
	var idx := order.find(unit_id)
	if idx < 0:
		return false
	current = idx
	turn_changed.emit(unit_id)
	return true


## Ближайшая свободная клетка вокруг улья: сначала соседние, затем дальше по проходимым.
## Трупы не считаются занятыми.
func _spawn_spot(origin: Vector2i) -> Vector2i:
	var q: Array[Vector2i] = [origin]
	var seen := {origin: true}
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if c != origin and grid.is_walkable(c) and unit_at(c, false) == "":
			return c
		for n in grid.neighbors(c):
			if seen.has(n):
				continue
			seen[n] = true
			q.append(n)
	# Запасной вариант: улей стоит в изолированной клетке — берём ближайшую
	# свободную проходимую клетку на карте.
	var best := Vector2i(-1, -1)
	var best_dist := 99999
	for y in grid.height:
		for x in grid.width:
			var c2 := Vector2i(x, y)
			if not grid.is_walkable(c2) or unit_at(c2, false) != "":
				continue
			var d := absi(c2.x - origin.x) + absi(c2.y - origin.y)
			if d < best_dist:
				best_dist = d
				best = c2
	return best


func _hive_spawn(hive_id: String) -> String:
	var h: Dictionary = units.get(hive_id, {})
	if h.is_empty() or h.hp <= 0:
		return ""
	var pool := ["large_cockroach", "large_wasp", "large_spider", "large_ant"]
	var spot := _spawn_spot(h.cell)
	if spot == Vector2i(-1, -1):
		logged.emit("Улью некуда выводить врага")
		return ""
	var kind: String = pool[rng.randi_range(0, pool.size() - 1)]
	var eid := "spawn_%d_%d" % [turn_count, units.size()]
	add_unit({
		"id": eid, "name": str(bestiary.get(kind, kind)), "class_id": kind, "team": "enemy",
		"cell": spot, "hp": 3, "max_hp": 3, "armor": 0, "move": 5,
		"move_left": 0, "primary": "bite", "secondary": "", "crouched": false,
		"primary_used": false, "secondary_used": false, "dying": false,
		"healing_icon": false, "items": [], "spawns": "", "active": true,
	})
	var idx := order.find(hive_id)
	if idx >= 0:
		order.insert(idx + 1, eid)
	else:
		order.append(eid)
	unit_spawned.emit(eid)
	logged.emit("Улей выводит: %s" % str(bestiary.get(kind, kind)))
	return eid


func _spawner_spawn() -> void:
	var small := ["large_cockroach", "large_wasp", "large_spider", "large_ant"]
	var large := ["huge_mantis", "huge_birdeater", "huge_hornet", "huge_bug"]
	for id in units.keys():
		var u: Dictionary = units[id]
		var kind := str(u.get("spawns", ""))
		if kind == "" or u.hp <= 0:
			continue
		var spot := Vector2i(-1, -1)
		for n in grid.neighbors(u.cell):
			if unit_at(n) == "" and grid.is_walkable(n):
				spot = n
				break
		if spot == Vector2i(-1, -1):
			continue
		var pool: Array = small if kind == "small" else large
		var picked: String = pool[rng.randi_range(0, pool.size() - 1)]
		var eid := "spawned_%d_%d" % [turn_count, units.size()]
		add_unit({
			"id": eid, "name": "Spawn", "class_id": picked, "team": "enemy",
			"cell": spot, "hp": 4 if kind == "small" else 8, "max_hp": 4 if kind == "small" else 8,
			"armor": 0 if kind == "small" else 1, "move": 5,
			"move_left": 0, "primary": "bite" if kind == "small" else "claw", "secondary": "",
			"crouched": false, "primary_used": false, "secondary_used": false,
			"dying": false, "healing_icon": false, "items": [], "spawns": "",
			"active": kind == "small",
		})
		order.append(eid)
		unit_spawned.emit(eid)
		logged.emit("Спавнер выводит врага")


func _activate_by_sight() -> void:
	for id in units:
		var e: Dictionary = units[id]
		if e.get("team", "") != "enemy" or e.get("active", true) or e.hp <= 0:
			continue
		for pid in alive_units("player"):
			var pl: Dictionary = units[pid]
			var d := Combat.distance(e.cell, pl.cell)
			if d <= WAKE_RADIUS or (d <= SIGHT_RADIUS and LineOfSight.visible(grid, e.cell, pl.cell)):
				e.active = true
				logged.emit("%s замечает отряд" % e.name)
				break


## Игрок проходит по клеткам пути: враг просыпается, если видел его в любой момент,
## даже если к концу хода игрок вышел из поля зрения.
func _activate_by_path(player: Dictionary, path: Array[Vector2i]) -> void:
	for id in units:
		var e: Dictionary = units[id]
		if e.get("team", "") != "enemy" or e.get("active", true) or e.hp <= 0:
			continue
		for c in path:
			var d := Combat.distance(e.cell, c)
			if d <= WAKE_RADIUS or (d <= SIGHT_RADIUS and LineOfSight.visible(grid, e.cell, c)):
				e.active = true
				logged.emit("%s замечает отряд" % e.name)
				break


func _activate_by_sound(cell: Vector2i, radius: int) -> void:
	radius = maxi(1, radius)
	for id in units:
		var e: Dictionary = units[id]
		if e.get("team", "") != "enemy" or e.get("active", true) or e.hp <= 0:
			continue
		if Combat.distance(e.cell, cell) <= radius:
			e.active = true
			logged.emit("%s слышит выстрел" % e.name)


func _wake_if_damaged(t: Dictionary) -> void:
	if t.get("team", "") == "enemy" and t.hp > 0 and not t.get("active", true):
		t.active = true
		logged.emit("%s замечает, что его атакуют" % t.name)


func _reset_players() -> void:
	_activate_by_sight()
	rounds_started += 1
	if rounds_started <= 1:
		pass
	if rounds_started > 1:
		_spawner_spawn()
	for id in units:
		if units[id].get("is_hive", false) and int(units[id].get("hp", 0)) > 0:
			units[id].active = true
	for id in units:
		var u: Dictionary = units[id]
		if u.team != "player":
			continue
		var base: int = int(u.move)
		if u.get("crouched", false):
			base = maxi(1, base - 3)
		u.move_left = 0 if u.get("dying", false) else base
		u.primary_used = false
		u.secondary_used = false
		u.prepared = {}
		if u.team == "player" and id == current_unit().get("id", ""):
			dash_active = false


func _maybe_end_unit_turn() -> void:
	if phase != "combat":
		return
	var u := current_unit()
	if u.get("team", "") == "player" and not has_actions(u):
		end_turn()


func begin_turn() -> void:
	if phase != "combat":
		return
	var u := current_unit()
	if u.is_empty():
		return
	var base_move: int = int(u.move)
	if u.get("crouched", false):
		base_move = maxi(1, base_move - 3)
	u.move_left = 0 if u.get("dying", false) else base_move
	u.primary_used = false
	u.secondary_used = false
	turn_changed.emit(u.id)


func end_turn() -> void:
	if phase != "combat":
		return
	if current == order.size() - 1:
		turn_count += 1
	current = (current + 1) % order.size()
	if current == 0:
		_reset_players()
	begin_turn()
	if auto_enemy and current_unit().get("team", "") == "enemy":
		run_enemy_turn()


func can_move(unit_id: String, target: Vector2i) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.team != "player" or u.get("dying", false):
		return false
	if u.id != current_unit().get("id", ""):
		return false
	if unit_at(target, false) != "":
		return false
	if not grid.is_walkable(target):
		return false
	var path := Pathfinder.find_path(grid, u.cell, target)
	if path.is_empty():
		return false
	return path.size() - 1 <= int(u.move_left)


func move_unit(unit_id: String, target: Vector2i) -> bool:
	if not can_move(unit_id, target):
		action_failed.emit(unit_id, "недостижимо")
		return false
	var u: Dictionary = units[unit_id]
	var path := Pathfinder.find_path(grid, u.cell, target)
	var steps := path.size() - 1
	u.move_left = int(u.move_left) - steps
	dash_active = false
	u.cell = target
	_activate_by_path(u, path)
	unit_moved.emit(unit_id, path)
	_check_extraction()
	return true


func _check_extraction() -> void:
	if extraction.is_empty() or phase != "combat":
		return
	var players := alive_units("player")
	if players.is_empty():
		return
	for id in players:
		if not extraction.has(units[id].cell):
			return
	phase = "victory"
	battle_over.emit(true)
	logged.emit("Отряд собрался в зоне эвакуации")


func can_open_crate(unit_id: String, cell: Vector2i) -> bool:
	if not crates.has(cell):
		return false
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.id != current_unit().get("id", ""):
		return false
	if Combat.distance(u.cell, cell) > 1:
		return false
	return true


func crate_items(cell: Vector2i) -> Array:
	return crates.get(cell, [])


func take_from_crate(unit_id: String, cell: Vector2i, item_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.get("secondary_used", false):
		return false
	if not can_open_crate(unit_id, cell):
		return false
	var list: Array = crates.get(cell, [])
	if not list.has(item_id):
		return false
	if not has_space(u):
		logged.emit("В инвентаре нет места (%d/%d)" % [inventory_used(u), inventory_capacity(u)])
		return false
	list.erase(item_id)
	_give_item(unit_id, item_id)
	u.secondary_used = true
	crates[cell] = list
	if list.is_empty():
		crates.erase(cell)
		grid.props.erase(cell)
		grid.set_blocked(cell, false)
	logged.emit("%s забирает из ящика: %s" % [u.name, item_id])
	inventory_changed.emit(unit_id)
	return true


func put_to_crate(unit_id: String, cell: Vector2i, item_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.get("secondary_used", false):
		return false
	if not can_open_crate(unit_id, cell):
		return false
	if not _take_item(unit_id, item_id):
		return false
	var list: Array = crates.get(cell, [])
	list.append(item_id)
	crates[cell] = list
	u.secondary_used = true
	logged.emit("%s кладёт в ящик: %s" % [u.name, item_id])
	return true


func _pick_loot(unit_id: String, cell: Vector2i) -> void:
	if not grid.props.has(cell):
		return
	var kind := str(grid.props[cell])
	if kind != "loot_weapon" and kind != "loot_armor":
		return
	var u: Dictionary = units[unit_id]
	if kind == "loot_weapon":
		var pool := ["smg", "shotgun", "sniper_rifle", "mg", "machete"]
		var item: String = pool[rng.randi_range(0, pool.size() - 1)]
		_give_item(unit_id, item)
		logged.emit("%s находит оружие: %s" % [u.name, item])
	else:
		var armors := [["light_armor", 1], ["medium_armor", 2], ["heavy_armor", 3]]
		var pick: Array = armors[rng.randi_range(0, armors.size() - 1)]
		u.armor_id = pick[0]
		u.armor = int(pick[1]) + (1 if u.class_id == "heavy" else 0)
		logged.emit("%s находит броню: %s" % [u.name, pick[0]])
	grid.props.erase(cell)
	grid.set_blocked(cell, false)


func weapon_of(unit: Dictionary, slot: String = "primary") -> Dictionary:
	var id := str(unit.get(slot, ""))
	if id == "":
		return {}
	if unit.team == "enemy":
		return attacks_db.get(id, {})
	return weapons_db.get(id, {})


func attack_range(unit: Dictionary, slot: String = "primary") -> int:
	var w := weapon_of(unit, slot)
	if w.is_empty():
		return 1
	var r := str(w.get("range", "ranged"))
	if r == "melee" or r == "self":
		return 1
	var dmg: Variant = w.get("damage", null)
	if dmg == null or str(dmg) == "":
		return 1
	# Дальность = максимум одной кости: пистолет 1d4 → 4, дробовик 2d6 → 6.
	return maxi(1, Dice.max_face(str(dmg)))


func can_attack(attacker_id: String, target_id: String, slot: String = "primary") -> bool:
	var a: Dictionary = units.get(attacker_id, {})
	var t: Dictionary = units.get(target_id, {})
	if a.is_empty() or t.is_empty():
		return false
	if a.get("dying", false):
		return false
	if a.id != current_unit().get("id", ""):
		return false
	if slot == "primary" and a.get("primary_used", false):
		return false

	if slot == "secondary" and a.get("secondary_used", false):
		return false
	var w := weapon_of(a, slot)
	if w.is_empty():
		return false
	if slot == "primary" and str(w.get("id", "")) == "mg" and a.get("secondary_used", false):
		return false

	# лечение — по своим, рядом, без иконки лечения
	if slot == "secondary" and w.has("heal"):
		return a.team == t.team and Combat.distance(a.cell, t.cell) <= 1 \
			and not t.get("healing_icon", false) and int(t.hp) < int(t.max_hp)

	if a.team == t.team or t.get("dying", false):
		return false
	var dist: int = Combat.distance(a.cell, t.cell)
	if dist > attack_range(a, slot):
		return false
	if not LineOfSight.visible(grid, a.cell, t.cell):
		return false
	return true


func attack(attacker_id: String, target_id: String, slot: String = "primary") -> Dictionary:
	if not can_attack(attacker_id, target_id, slot):
		return {}
	var a: Dictionary = units[attacker_id]
	var t: Dictionary = units[target_id]
	var w := weapon_of(a, slot)
	var expr := str(w.get("damage", "1d4"))
	var props: Array = w.get("properties", [])
	if slot == "secondary" and w.has("heal"):
		return use_heal(attacker_id, target_id)

	var result := Combat.resolve(a, t, expr, props, rng)
	var rolls: Array = result.get("rolls", [])
	var mode_txt := "" if int(result.get("mode", 0)) == 0 else (" (преимущество)" if int(result.mode) > 0 else " (помеха)")
	logged.emit("%s → %s: %s = %s, броня %d → урон %d%s" % [a.name, t.name, expr, str(rolls), int(result.armor), int(result.damage), mode_txt])
	t.hp = maxi(0, int(t.hp) - int(result.damage))
	if t.hp == 0:
		t.dying = true
		unit_died.emit(target_id)
		logged.emit("%s выводит из строя %s" % [a.name, t.name])

	if slot == "primary":
		a.primary_used = true
		if str(w.get("id", "")) == "mg":
			a.secondary_used = true
			logged.emit("%s тратит дополнительное действие на пулемёт" % a.name)
	else:
		a.secondary_used = true

	# снайперка: если урон не прошёл — переброс за дополнительное действие
	if slot == "primary" and (w.get("properties", []) as Array).has("reroll") \
			and int(result.damage) == 0 and not a.secondary_used and not t.dying:
		var res2 := Combat.resolve(a, t, expr, props, rng)
		if int(res2.damage) > 0:
			t.hp = maxi(0, int(t.hp) - int(res2.damage))
			if t.hp == 0:
				t.dying = true
				unit_died.emit(target_id)
			a.secondary_used = true
			logged.emit("%s перебрасывает кубик: %d урона" % [a.name, res2.damage])
			result = res2

	attacked.emit(attacker_id, target_id, result)
	if a.team == "player":
		_wake_if_damaged(t)
		_activate_by_sound(a.cell, attack_range(a, slot))
	_check_end()
	return result


func use_heal(healer_id: String, target_id: String) -> Dictionary:
	var h: Dictionary = units.get(healer_id, {})
	var t: Dictionary = units.get(target_id, {})
	if h.is_empty() or t.is_empty():
		return {}
	var w := weapon_of(h, "secondary")
	if w.is_empty() or not w.has("heal"):
		return {}
	if t.get("healing_icon", false) and t.hp > 0:
		action_failed.emit(healer_id, "нельзя лечить повторно")
		return {}
	var amount := Dice.roll(str(w.get("heal", "1d4")), rng)
	t.hp = mini(int(t.max_hp), int(t.hp) + amount)
	t.dying = false
	t.healing_icon = true
	h.secondary_used = true
	logged.emit("%s лечит %s на %d" % [h.name, t.name, amount])
	attacked.emit(healer_id, target_id, {"damage": -amount, "heal": true})
	return {"heal": amount}


func toggle_crouch(unit_id: String) -> void:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.id != current_unit().get("id", ""):
		return
	if u.get("secondary_used", false):
		action_failed.emit(unit_id, "действие уже потрачено")
		return
	u.crouched = not u.crouched
	if u.crouched:
		u.move_left = maxi(0, int(u.move_left) - 3)
	else:
		u.move_left = int(u.move_left) + 3
	u.secondary_used = true
	logged.emit("%s %s" % [u.name, "присел" if u.crouched else "встал"])


func dash(unit_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.id != current_unit().get("id", ""):
		return false
	if u.get("secondary_used", false) or u.get("dying", false) or u.get("crouched", false):
		return false
	u.secondary_used = true
	u.move_left = int(u.move_left) + 3
	dash_active = true
	dash_snapshot = int(u.move_left)
	logged.emit("%s делает рывок (+3 шага)" % u.name)
	return true


func cancel_dash() -> bool:
	if not dash_active:
		return false
	var u := current_unit()
	if u.is_empty() or int(u.move_left) != dash_snapshot:
		return false
	u.move_left = maxi(0, int(u.move_left) - 3)
	u.secondary_used = false
	dash_active = false
	logged.emit("%s отменяет рывок" % u.name)
	return true


func prepare_overwatch(unit_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.id != current_unit().get("id", ""):
		return false
	if u.get("primary_used", false) or u.get("secondary_used", false) or u.get("dying", false):
		return false
	u.primary_used = true
	u.secondary_used = true
	u.prepared = {"range": attack_range(u, "primary")}
	logged.emit("%s готовит выстрел" % u.name)
	return true


func _trigger_overwatch() -> void:
	for id in units:
		var u: Dictionary = units[id]
		if u.team != "player" or u.get("dying", false) or not u.has("prepared"):
			continue
		if u.get("prepared", {}).is_empty():
			continue
		for eid in units:
			var e: Dictionary = units[eid]
			if e.team != "enemy" or e.hp <= 0:
				continue
			var dist := Combat.distance(u.cell, e.cell)
			if dist <= int(u.prepared.get("range", 1)) and LineOfSight.visible(grid, u.cell, e.cell):
				var res := Combat.resolve(u, e, str(weapon_of(u, "primary").get("damage", "1d8")),
					weapon_of(u, "primary").get("properties", []), rng)
				e.hp = maxi(0, int(e.hp) - int(res.damage))
				_wake_if_damaged(e)
				attacked.emit(id, eid, res)
				logged.emit("%s срабатывает: %d урона по %s" % [u.name, res.damage, e.name])
				u.prepared = {}
				if e.hp == 0:
					e.dying = true
					unit_died.emit(eid)
				break
func run_enemy_turn(auto_end: bool = true) -> void:
	if phase != "combat":
		return
	var e := current_unit()
	if e.is_empty() or e.team != "enemy" or e.get("dying", false):
		end_turn()
		return
	if e.get("is_hive", false):
		e.active = true
		_hive_spawn(e.id)
		if auto_end:
			end_turn()
		return
	_activate_by_sight()
	if not e.get("active", true):
		if auto_end:
			end_turn()
		return

	var targets := alive_units("player")
	if targets.is_empty():
		_check_end()
		return

	# 1) атака с текущей позиции
	if _enemy_try_attack(e, targets):
		if phase == "combat" and auto_end:
			end_turn()
		return

	# 2) движение к ближайшему достижимому игроку и атака
	var targets_sorted := targets.duplicate()
	targets_sorted.sort_custom(func(a, b):
		return Combat.distance(e.cell, units[a].cell) < Combat.distance(e.cell, units[b].cell))
	var move_path: Array[Vector2i] = []
	for tid in targets_sorted:
		var cand := Pathfinder.find_path(grid, e.cell, units[tid].cell)
		if cand.size() > 1:
			move_path = cand
			break
	if move_path.size() > 1:
		var steps := mini(move_path.size() - 1, int(e.move))
		while steps > 0 and unit_at(move_path[steps], false) != "":
			steps -= 1
		if steps > 0:
			e.cell = move_path[steps]
			_activate_by_sight()
			unit_moved.emit(e.id, move_path.slice(0, steps + 1))
			_trigger_overwatch()
			if phase != "combat":
				return
			_enemy_try_attack(e, targets)
	if phase == "combat" and auto_end:
		end_turn()


func _enemy_try_attack(e: Dictionary, targets: Array[String]) -> bool:
	for tid in targets:
		var t: Dictionary = units[tid]
		var dist := Combat.distance(e.cell, t.cell)
		if dist <= attack_range(e, "primary") and LineOfSight.visible(grid, e.cell, t.cell):
			var res := Combat.resolve(e, t, str(weapon_of(e, "primary").get("damage", "1d4")),
				weapon_of(e, "primary").get("properties", []), rng)
			t.hp = maxi(0, int(t.hp) - int(res.damage))
			if t.hp == 0:
				t.dying = true
				unit_died.emit(tid)
				logged.emit("%s выводит из строя %s" % [e.name, t.name])
			else:
				logged.emit("%s → %s: %d урона" % [e.name, t.name, res.damage])
			attacked.emit(e.id, tid, res)
			_check_end()
			return true
	return false


func _step_toward(from: Vector2i, to: Vector2i) -> Vector2i:
	var dx := to.x - from.x
	var dy := to.y - from.y
	var options: Array[Vector2i] = []
	if absi(dx) >= absi(dy):
		if dx != 0:
			options.append(Vector2i(from.x + signi(dx), from.y))
		if dy != 0:
			options.append(Vector2i(from.x, from.y + signi(dy)))
	else:
		if dy != 0:
			options.append(Vector2i(from.x, from.y + signi(dy)))
		if dx != 0:
			options.append(Vector2i(from.x + signi(dx), from.y))
	for o in options:
		if grid.is_walkable(o) and unit_at(o) == "":
			return o
	return from


func _check_end() -> void:
	if phase != "combat":
		return
	if alive_units("player").is_empty():
		phase = "defeat"
		battle_over.emit(false)
		logged.emit("Отряд уничтожен")
	elif alive_units("enemy").is_empty():
		phase = "victory"
		battle_over.emit(true)
		logged.emit("Все враги уничтожены")
	else:
		_check_extraction()


func end_player_turn() -> void:
	if phase != "combat":
		return
	if current_unit().get("team", "") != "player":
		return
	end_turn()


func can_use_primary(u: Dictionary) -> bool:
	if u.is_empty():
		return false
	if not u.get("primary_used", false):
		return true
	var w := weapon_of(u, "primary")
	return str(w.get("id", "")) == "smg" and not u.get("secondary_used", false)


func can_shoot_again(unit_id: String) -> bool:
	var u: Dictionary = units.get(unit_id, {})
	if u.is_empty() or u.id != current_unit().get("id", ""):
		return false
	if u.get("secondary_used", false) or not u.get("primary_used", false):
		return false
	var w := weapon_of(u, "primary")
	return str(w.get("id", "")) == "smg"


func shoot_again(unit_id: String, target_id: String) -> Dictionary:
	if not can_shoot_again(unit_id):
		return {}
	var a: Dictionary = units[unit_id]
	var t: Dictionary = units.get(target_id, {})
	if t.is_empty() or t.team == a.team or t.dying:
		return {}
	var w := weapon_of(a, "primary")
	if Combat.distance(a.cell, t.cell) > attack_range(a, "primary"):
		return {}
	if not LineOfSight.visible(grid, a.cell, t.cell):
		return {}
	var res := Combat.resolve(a, t, str(w.get("damage", "1d6")), w.get("properties", []), rng)
	t.hp = maxi(0, int(t.hp) - int(res.damage))
	a.secondary_used = true
	if t.hp == 0:
		t.dying = true
		unit_died.emit(target_id)
	logged.emit("%s стреляет ещё раз: %d урона" % [a.name, res.damage])
	_wake_if_damaged(t)
	_activate_by_sound(a.cell, attack_range(a, "primary"))
	attacked.emit(unit_id, target_id, res)
	_check_end()
	return res
