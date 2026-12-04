extends Node
## Загружает контент из data/*.json и отдаёт по id.

var units: Dictionary = {}
var weapons: Dictionary = {}
var enemies: Dictionary = {}
var bosses: Dictionary = {}
var attacks: Dictionary = {}
var maps: Dictionary = {}
var errors: Array[String] = []


func _ready() -> void:
	_load_table("res://data/units.json", "units", units)
	_load_table("res://data/weapons.json", "weapons", weapons)
	_load_table("res://data/enemies.json", "enemies", enemies)
	_load_table("res://data/bosses.json", "bosses", bosses)
	_load_table("res://data/attacks.json", "attacks", attacks)
	_load_maps_dir("res://data/maps")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://maps"))
	_load_maps_dir("user://maps")
	for e in errors:
		push_error("ContentDB: %s" % e)


func _load_table(path: String, key: String, into: Dictionary, fixed_id: String = "") -> void:
	if not FileAccess.file_exists(path):
		errors.append("нет файла %s" % path)
		return
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not parsed is Dictionary:
		errors.append("битый JSON: %s" % path)
		return
	var rows: Array = parsed.get(key, [])
	for row in rows:
		if not row is Dictionary:
			continue
		var id: String = fixed_id if fixed_id != "" else str(row.get("id", ""))
		if id == "":
			errors.append("запись без id в %s" % path)
			continue
		into[id] = row


func _load_maps_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		errors.append("нет каталога карт %s" % path)
		return
	for f in dir.get_files():
		if f.ends_with(".json"):
			_load_map(path + "/" + f, f.get_basename())


func _load_map(path: String, id: String) -> void:
	if not FileAccess.file_exists(path):
		errors.append("нет карты %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null or not parsed is Dictionary:
		errors.append("битая карта %s" % path)
		return
	maps[id] = parsed


func unit(id: String) -> Dictionary:
	return units.get(id, {})


func weapon(id: String) -> Dictionary:
	return weapons.get(id, {})


func map_def(id: String) -> Dictionary:
	return maps.get(id, {})


func map_ids() -> Array:
	return maps.keys()
