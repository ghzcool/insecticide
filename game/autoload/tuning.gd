extends Node
## Живые параметры из data/tunables.json + отладочные переопределения.
## Любое число в правилах читается отсюда, чтобы панель тюнинга работала на лету.

var _values: Dictionary = {}
var _meta: Dictionary = {}
var _overrides: Dictionary = {}


func _ready() -> void:
	reload()
	_load_override()


func _load_override() -> void:
	var path := "user://tunables_override.json"
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for id in parsed:
			set_override(str(id), parsed[id])


func save_override() -> void:
	var f := FileAccess.open("user://tunables_override.json", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_overrides, "  "))
	f.close()


func groups() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for id in _meta:
		var p: Dictionary = _meta[id]
		var gid: String = str(id).split(".")[0]
		if not seen.has(gid):
			seen[gid] = {"id": gid, "label": _group_label(gid), "params": []}
			out.append(seen[gid])
		seen[gid].params.append({"id": id, "meta": p, "value": _values.get(id)})
	return out


func _group_label(gid: String) -> String:
	return {"combat": "Бой", "ai": "ИИ", "movement": "Движение", "camera": "Камера"}.get(gid, gid)


func reload() -> void:
	_values.clear()
	_meta.clear()
	var path := "res://data/tunables.json"
	if not FileAccess.file_exists(path):
		push_error("Tuning: нет %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null or not parsed is Dictionary:
		push_error("Tuning: битый JSON")
		return
	for group in parsed.get("groups", []):
		for p in group.get("params", []):
			var id := str(p.get("id", ""))
			if id == "":
				continue
			_values[id] = p.get("value")
			_meta[id] = p
	_apply_overrides()


func _apply_overrides() -> void:
	for id in _overrides:
		if _values.has(id):
			_values[id] = _overrides[id]


func get_f(id: String, fallback: float = 0.0) -> float:
	var v: Variant = _values.get(id, fallback)
	return float(v) if v is float or v is int else fallback


func get_i(id: String, fallback: int = 0) -> int:
	var v: Variant = _values.get(id, fallback)
	return int(v) if v is int or v is float else fallback


func get_s(id: String, fallback: String = "") -> String:
	var v: Variant = _values.get(id, fallback)
	return str(v)


func set_override(id: String, value: Variant) -> void:
	if not _values.has(id):
		return
	_overrides[id] = value
	_values[id] = value


func clear_overrides() -> void:
	_overrides.clear()
	reload()


func all() -> Dictionary:
	return _values.duplicate()


func meta(id: String) -> Dictionary:
	return _meta.get(id, {})
