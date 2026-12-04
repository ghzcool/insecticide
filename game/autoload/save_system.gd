extends Node
## Сохранение и загрузка боя в user://save_1.json.

const PATH := "user://save_1.json"


func has_save() -> bool:
	return FileAccess.file_exists(PATH)


func save_battle(map_id: String, state: SimState) -> bool:
	var data := {
		"version": 1,
		"map_id": map_id,
		"turn": state.turn_count,
		"current": state.current,
		"phase": state.phase,
		"seed": state.rng.seed,
		"units": [],
	}
	for id in state.units:
		var u: Dictionary = state.units[id]
		data.units.append({
			"id": u.id, "name": u.name, "class_id": u.class_id, "team": u.team,
			"cell": [u.cell.x, u.cell.y], "hp": u.hp, "max_hp": u.max_hp,
			"armor": u.armor, "move": u.move, "move_left": u.move_left,
			"primary": u.primary, "secondary": u.secondary,
			"crouched": u.crouched, "dying": u.dying, "healing_icon": u.healing_icon,
			"primary_used": u.primary_used, "secondary_used": u.secondary_used,
			"active": bool(u.get("active", true)),
			"is_hive": bool(u.get("is_hive", false)),
			"spawns": str(u.get("spawns", "")),
			"prepared": u.get("prepared", {}),
		"items": u.get("items", []),
		})
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "  "))
	f.close()
	return true


func load_save() -> Dictionary:
	if not has_save():
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		return parsed
	return {}


func apply_to(state: SimState, data: Dictionary) -> void:
	state.units.clear()
	for row in data.get("units", []):
		var cell: Array = row.get("cell", [0, 0])
		var u := {
			"id": str(row.id), "name": str(row.name), "class_id": str(row.class_id),
			"team": str(row.team), "cell": Vector2i(int(cell[0]), int(cell[1])),
			"hp": int(row.hp), "max_hp": int(row.max_hp), "armor": int(row.armor),
			"move": int(row.move), "move_left": int(row.move_left),
			"primary": str(row.primary), "secondary": str(row.secondary),
			"crouched": bool(row.crouched), "dying": bool(row.dying),
			"healing_icon": bool(row.healing_icon),
			"primary_used": bool(row.primary_used), "secondary_used": bool(row.secondary_used),
			"active": bool(row.get("active", true)),
			"is_hive": bool(row.get("is_hive", false)),
			"spawns": str(row.get("spawns", "")),
			"prepared": row.get("prepared", {}),
		"items": row.get("items", []),
		}
		if u.get("is_hive", false):
			u.active = true
		state.units[u.id] = u
	state.order.clear()
	for row in data.get("units", []):
		state.order.append(str(row.id))
	state.order.sort_custom(func(a, b):
		if state.units[a].team != state.units[b].team:
			return state.units[a].team == "player"
		return a < b)
	state.current = int(data.get("current", 0))
	state.turn_count = int(data.get("turn", 1))
	state.phase = str(data.get("phase", "combat"))
	state.begin_turn()
