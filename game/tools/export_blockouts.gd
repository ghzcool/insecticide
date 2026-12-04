extends SceneTree
## Один раз создаёт GLB-заглушки из процедурных моделей:
##   godot --headless --path game --script res://tools/export_blockouts.gd
## Дизайнер заменяет файлы в res://assets/models/... своими моделями.


func _init() -> void:
	var made := 0
	var failed := 0
	for slot in ModelLibrary.slots():
		var group := str(slot.get("group", ""))
		var id := str(slot.get("id", ""))
		var dir := "res://assets/models/%s" % group
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var node := ModelLibrary.placeholder_for(slot)
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		var err := doc.append_from_scene(node, st)
		if err != OK:
			print("append fail ", group, "/", id, " err=", err)
			failed += 1
			node.free()
			continue
		var path := "%s/%s.glb" % [dir, id]
		var werr := doc.write_to_filesystem(st, path)
		if werr != OK:
			print("write fail ", path, " err=", werr)
			failed += 1
		else:
			made += 1
		node.free()
	print("BLOCKOUTS made=%d failed=%d" % [made, failed])
	quit(0 if failed == 0 else 1)
