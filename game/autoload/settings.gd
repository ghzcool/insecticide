extends Node
## Настройки игрока: звук, графика, управление. Хранятся в user://settings.json.

const PATH := "user://settings.json"

var data := {
	"audio": {"master": 0.8, "music": 0.6, "sfx": 0.9},
	"graphics": {"fullscreen": false, "vsync": true, "msaa": 2, "shadows": true},
	"game": {"show_hints": true, "fast_enemy": true},
}


func _ready() -> void:
	load_settings()
	apply_all()


func load_settings() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		for group in parsed:
			if data.has(group) and parsed[group] is Dictionary:
				for k in parsed[group]:
					data[group][k] = parsed[group][k]


func save_settings() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()


func get_value(group: String, key: String, fallback: Variant = 0.0) -> Variant:
	if data.has(group) and data[group].has(key):
		return data[group][key]
	return fallback


func set_value(group: String, key: String, value: Variant) -> void:
	if not data.has(group):
		data[group] = {}
	data[group][key] = value
	apply_all()
	save_settings()


func apply_all() -> void:
	var master := float(data.audio.master)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, master)))
	var music := float(data.audio.music)
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Music")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, music)))
	var sfx := float(data.audio.sfx)
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "SFX")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(0.0001, sfx)))

	var full: bool = bool(data.graphics.fullscreen)
	var mode := DisplayServer.window_get_mode()
	if full and mode != DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif not full and mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var vsync := DisplayServer.VSYNC_ENABLED if bool(data.graphics.vsync) else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vsync:
		DisplayServer.window_set_vsync_mode(vsync)
	var vp := get_viewport()
	if vp and vp.msaa_3d != int(data.graphics.msaa):
		vp.msaa_3d = int(data.graphics.msaa)
