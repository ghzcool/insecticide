extends Node
## Глобальное состояние приложения: текущий бой, карта, режим.

var state: SimState = null
var map_id: String = "test_room"
var editor_mode: bool = false
var campaign: Array = ["station_02", "station_01"]
var campaign_index: int = 0


func next_map_id() -> String:
	var idx := campaign_index + 1
	if idx >= 0 and idx < campaign.size():
		return str(campaign[idx])
	return ""


func set_map(id: String) -> void:
	var idx := campaign.find(id)
	if idx >= 0:
		campaign_index = idx


func start_battle(id: String = "test_room") -> SimState:
	map_id = id
	var def: Dictionary = ContentDB.map_def(id)
	if def.is_empty():
		push_error("Game: нет карты %s" % id)
		return null
	state = SimState.from_map(def, ContentDB.units, ContentDB.enemies, ContentDB.weapons, ContentDB.attacks)
	return state


func end_turn() -> void:
	if state != null:
		state.end_turn()
