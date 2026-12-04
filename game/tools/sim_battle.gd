extends SceneTree
## Автопрогон боя: игроки играют тем же ИИ, что и враги. Для проверки проходимости.
##
##   godot --headless --path game --script res://tools/sim_battle.gd

func _initialize() -> void:
	var map_id := "station_01"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			map_id = a.substr(6)

	var cdb = load("res://autoload/content_db.gd").new()
	cdb._ready()

	var def: Dictionary = cdb.map_def(map_id)
	if def.is_empty():
		print("нет карты ", map_id)
		quit(1)
		return

	var s := SimState.from_map(def, cdb.units, cdb.enemies, cdb.weapons, cdb.attacks)
	var turns := 0
	var max_turns := 400

	while s.phase == "combat" and turns < max_turns:
		turns += 1
		var u := s.current_unit()
		if u.is_empty():
			break
		if u.team == "player":
			_player_act(s, u)
			if s.phase != "combat":
				break
			s.end_turn()
		turns += 0

	print("map=%s turns=%d phase=%s players=%d enemies=%d hp_left=%d" % [
		map_id, turns, s.phase,
		s.alive_units("player").size(), s.alive_units("enemy").size(), _total_hp(s, "player")])
	quit(0)


func _player_act(s: SimState, u: Dictionary) -> void:
	var enemies := s.alive_units("enemy")
	if enemies.is_empty():
		return
	# атака, если достаёт
	for eid in enemies:
		if s.can_attack(u.id, eid, "primary"):
			s.attack(u.id, eid, "primary")
			return
	# лечение, если медик и рядом раненый
	if u.class_id == "medic":
		for pid in s.alive_units("player"):
			if pid != u.id and s.can_attack(u.id, pid, "secondary"):
				s.attack(u.id, pid, "secondary")
				return
	# движение к ближайшему врагу
	var best := ""
	var best_dist := 9999
	for eid in enemies:
		var d := Combat.distance(u.cell, s.units[eid].cell)
		if d < best_dist:
			best_dist = d
			best = eid
	if best == "":
		return
	var target_cell: Vector2i = s.units[best].cell
	var approach := target_cell
	var best_len := 9999
	for n in s.grid.neighbors(target_cell):
		if s.unit_at(n) != "":
			continue
		var path := Pathfinder.find_path(s.grid, u.cell, n)
		if path.is_empty():
			continue
		if path.size() - 1 < best_len:
			best_len = path.size() - 1
			approach = n
	var path2 := Pathfinder.find_path(s.grid, u.cell, approach)
	var steps := mini(path2.size() - 1, int(u.move_left))
	if steps > 0:
		s.move_unit(u.id, path2[steps])
		for eid in enemies:
			if s.can_attack(u.id, eid, "primary"):
				s.attack(u.id, eid, "primary")
				return


func _total_hp(s: SimState, team: String) -> int:
	var total := 0
	for id in s.alive_units(team):
		total += int(s.units[id].hp)
	return total
