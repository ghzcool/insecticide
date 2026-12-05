extends Node3D
## Приложение: меню, бой, пауза, редактор.

var state: SimState
var world: WorldView
var hud: BattleHUD
var ui: AppUI
var editor: LevelEditor
var camera: Camera3D
var sun: DirectionalLight3D
var ambient: AudioStreamPlayer
var map_id := "station_02"
var editor_mode := false
var paused := false
var busy := false
var fast_selftest := false
var pending := ""
var camera_focus := Vector3.ZERO
var camera_yaw := 45.0
var camera_pitch := 55.0
var camera_dist := 40.0
var panning := false
var pan_last := Vector2.ZERO
var hover_cell := Vector2i(-1, -1)
var hover_id := ""
var pinned_id := ""
var last_mouse := Vector2(-1, -1)
var last_path: Dictionary = {}
var crate_cell := Vector2i(-1, -1)
var paint_drag := false
var erase_drag := false
var replay_round := -1
var replay_start: Dictionary = {}
var replay_events: Array = []
var last_replay: Dictionary = {}
var replaying := false
var replay_done := true
var replay_ui: CanvasLayer
var replay_label: Label


func _ready() -> void:
	_build_environment()
	_build_camera()
	_setup_audio()
	world = WorldView.new()
	world.visible = false
	add_child(world)
	hud = BattleHUD.new()
	hud.visible = false
	add_child(hud)
	ui = AppUI.new()
	add_child(ui)
	_connect_ui()
	_connect_hud()
	_build_replay_ui()

	if _has_arg("--ui-shot="):
		_maybe_screenshot()
	elif _has_arg("--selftest") or _has_arg("--crate-shot=") or _has_arg("--turntest") or _has_arg("--replaytest") or _has_arg("--cameratest") or _has_arg("--hover-shot=") or _has_arg("--attack-shot=") or _has_arg("--inv-shot=") or _has_arg("--shot=") or _has_arg("--editor-shot="):
		_start_map("station_02")
		_maybe_screenshot()
	else:
		ui.show_menu()


func _connect_ui() -> void:
	ui.new_game_pressed.connect(func(): _start_map("station_02"))
	ui.continue_pressed.connect(_load_saved)
	ui.levels_pressed.connect(func(): ui.show_levels())
	ui.level_chosen.connect(_start_map)
	ui.editor_pressed.connect(func():
		_start_map(map_id)
		_toggle_editor())
	ui.settings_pressed.connect(func(): ui.show_settings("menu"))
	ui.mechanics_pressed.connect(func(): ui.show_mechanics())
	ui.quit_pressed.connect(func(): _quit())
	ui.resume_pressed.connect(_resume)
	ui.save_pressed.connect(_save_game)
	ui.load_pressed.connect(_load_saved)
	ui.menu_pressed.connect(_to_menu)
	ui.restart_pressed.connect(func(): _start_map(map_id))


func _connect_hud() -> void:
	hud.primary_pressed.connect(func():
		var cur := state.current_unit()
		if pending != "" and pending != "primary":
			return
		if pending == "" and not state.can_use_primary(cur):
			return
		pending = "" if pending == "primary" else "primary"
		_refresh_highlights()
		_update_hover(get_viewport().get_mouse_position()))
	hud.secondary_pressed.connect(func():
		var cur := state.current_unit()
		if pending == "" and cur.get("secondary_used", false):
			return
		pending = "secondary" if pending != "secondary" else ""
		_refresh_highlights()
		_update_hover(get_viewport().get_mouse_position()))
	hud.crouch_pressed.connect(_on_crouch)
	hud.end_turn_pressed.connect(_on_end_turn)
	hud.replay_pressed.connect(func(): _play_last_round())
	hud.restart_pressed.connect(func(): _start_map(map_id))
	hud.shoot_again_pressed.connect(func():
		var u := state.current_unit()
		if state.can_shoot_again(u.id):
			pending = "again"
			hud.set_hint("Выбери цель для повторного выстрела"))
	hud.prepare_pressed.connect(func():
		var u := state.current_unit()
		if state.prepare_overwatch(u.id):
			hud.add_log("Подготовка: выстрел по врагу в зоне")
			busy = true
			state.finish_active_unit()
			await _run_enemies_if_needed()
			busy = false
			hud.refresh()
			_refresh_highlights())
	hud.dash_pressed.connect(func():
		var cur := state.current_unit()
		if state.dash_active:
			if state.cancel_dash():
				hud.add_log("Рывок отменён")
		elif state.dash(cur.id):
			hud.add_log("Рывок: +3 шага")
		hud.refresh()
		_refresh_highlights())
	hud.item_pressed.connect(func(id: String):
		if id == "medkit":
			pending = "medkit"
			hud.set_hint("Аптечка: клик по раненому союзнику рядом")
		elif id == "grenade":
			pending = "grenade"
			hud.set_hint("Граната: клик по клетке в радиусе 4"))
	hud.crate_take.connect(func(item: String):
		var u := state.current_unit()
		if state.take_from_crate(u.id, crate_cell, item):
			hud.show_crate(crate_cell, state.crate_items(crate_cell), u.get("items", []))
			hud.refresh()
			_settle_turn())
	hud.crate_put.connect(func(item: String):
		var u := state.current_unit()
		if state.put_to_crate(u.id, crate_cell, item):
			hud.show_crate(crate_cell, state.crate_items(crate_cell), u.get("items", []))
			hud.refresh()
			_settle_turn())
	hud.slot_assigned.connect(func(slot: String, item: String):
		var u := state.current_unit()
		if state.assign_item(u.id, slot, item):
			hud.add_log("Слот %s: %s" % [slot, item])
			hud.refresh())
	hud.menu_pressed.connect(_to_menu)
	hud.next_pressed.connect(_next_mission)
	hud.pause_pressed.connect(func():
		if state != null and state.phase == "combat" and not paused:
			paused = true
			ui.show_pause())


func _has_arg(prefix: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix) or a == prefix:
			return true
	return false


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("121617")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9fb3ac")
	env.ambient_light_energy = 0.5
	env.glow_enabled = true
	env.glow_intensity = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -40, 0)
	sun.light_energy = 1.1
	sun.light_color = Color("e8f0ec")
	sun.shadow_enabled = bool(Settings.get_value("graphics", "shadows", true))
	add_child(sun)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 16.0
	camera.position = Vector3(0, 20, 20)
	add_child(camera)


func _setup_audio() -> void:
	ambient = AudioStreamPlayer.new()
	var path := "res://assets/audio/ambient.wav"
	if ResourceLoader.exists(path):
		var stream: AudioStream = load(path)
		if stream is AudioStreamWAV:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_end = int(stream.get_length() * stream.mix_rate)
		ambient.stream = stream
		ambient.volume_db = -18.0
		ambient.autoplay = true
		ambient.bus = "Music"
		add_child(ambient)


func _exit_tree() -> void:
	_shutdown_audio()


func _shutdown_audio() -> void:
	if ambient != null:
		ambient.stop()
		ambient.stream = null


func _quit(code: int = 0) -> void:
	_shutdown_audio()
	get_tree().quit(code)


func _play(name: String, db: float = -6.0, pitch: float = 1.0) -> void:
	var path := "res://assets/audio/%s.wav" % name
	if not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	p.pitch_scale = pitch
	p.bus = "SFX"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


# ---------- flow ----------

func _start_map(id: String) -> void:
	map_id = id
	state = Game.start_battle(id)
	Game.set_map(id)
	state.auto_enemy = false
	if state == null:
		return
	paused = false
	editor_mode = false
	if editor != null:
		editor.visible = false
	ui.hide_all()
	ui.hide_pause()
	world.visible = true
	hud.visible = true
	world.build(state)
	hud.setup(state)
	hud.add_log("Область: %s" % id)
	_connect_state()
	_focus_camera()
	_replay_reset()
	_on_turn_changed(state.current_unit().get("id", ""))


func _to_menu() -> void:
	world.visible = false
	hud.visible = false
	if editor != null:
		editor.visible = false
	paused = true
	ui.show_menu()


func _resume() -> void:
	paused = false
	ui.hide_pause()


func _save_game() -> void:
	if state == null:
		return
	if Saves.save_battle(map_id, state):
		hud.add_log("Игра сохранена")
	ui.hide_pause()
	paused = false


func _load_saved() -> void:
	var data: Dictionary = Saves.load_save()
	if data.is_empty():
		return
	_start_map(str(data.get("map_id", "station_01")))
	Saves.apply_to(state, data)
	world.build(state)
	hud.setup(state)
	hud.add_log("Игра загружена")
	_replay_reset()
	_replay_begin_round()
	_focus_camera()
	_refresh_highlights()
	paused = false
	ui.hide_pause()


func _connect_state() -> void:
	if not state.logged.is_connected(_on_log):
		state.logged.connect(_on_log)
	if not state.turn_changed.is_connected(_on_turn_changed):
		state.turn_changed.connect(_on_turn_changed)
	if not state.unit_moved.is_connected(_on_unit_moved):
		state.unit_moved.connect(_on_unit_moved)
	if not state.attacked.is_connected(_on_attacked):
		state.attacked.connect(_on_attacked)
	if not state.unit_spawned.is_connected(_on_unit_spawned):
		state.unit_spawned.connect(_on_unit_spawned)
	if not state.unit_died.is_connected(_on_unit_died):
		state.unit_died.connect(_on_unit_died)
	if not state.battle_over.is_connected(_on_battle_over):
		state.battle_over.connect(_on_battle_over)


func _on_log(text: String) -> void:
	hud.add_log(text)


func _focus_camera() -> void:
	camera_focus = Vector3((state.grid.width - 1) * 0.5, 0, (state.grid.height - 1) * 0.5)
	var diag := sqrt(float(state.grid.width * state.grid.width + state.grid.height * state.grid.height))
	camera.size = maxf(13.0, diag * 1.05)
	_update_camera()


func _update_camera() -> void:
	var pitch := deg_to_rad(camera_pitch)
	var yaw := deg_to_rad(camera_yaw)
	var offset := Vector3(cos(pitch) * cos(yaw), sin(pitch), cos(pitch) * sin(yaw)) * camera_dist
	camera.position = camera_focus + offset
	camera.look_at(camera_focus, Vector3.UP)


# ---------- battle events ----------

func _on_turn_changed(unit_id: String) -> void:
	if replay_round < 0:
		_replay_begin_round()
	elif state.turn_count != replay_round:
		_replay_finish_round()
		_replay_begin_round()
	world.set_selected(unit_id)
	hud.refresh()
	_sync_replay_button()
	pending = ""
	_refresh_highlights()


func _on_unit_moved(unit_id: String, path: Array) -> void:
	if path.is_empty():
		return
	last_path[unit_id] = path
	if not replaying and not replay_start.is_empty():
		replay_events.append({"type": "move", "id": unit_id, "path": path.duplicate()})
	_play("step", -20.0, randf_range(0.95, 1.05))


func _on_attacked(attacker_id: String, target_id: String, result: Dictionary) -> void:
	if not replaying and not replay_start.is_empty():
		replay_events.append({
			"type": "attack", "a": attacker_id, "t": target_id,
			"dmg": int(result.get("damage", 0)), "heal": bool(result.get("heal", false)),
		})
	world.play_unit_anim(attacker_id, "attack")
	if result.get("heal", false):
		_play("heal", -8.0)
		_float_text(target_id, "+%d" % (int(result.get("damage", 0)) * -1), Color("6fbf8f"))
	else:
		var a: Dictionary = state.units.get(attacker_id, {})
		var w := state.weapon_of(a, "primary")
		if str(w.get("id", "")) == "shotgun":
			_play("shot_shotgun", -6.0, randf_range(0.95, 1.02))
		else:
			_play("shot_rifle", -8.0, randf_range(0.94, 1.06))
		_play("hit", -10.0, randf_range(0.9, 1.1))
		_float_text(target_id, "-%d" % int(result.get("damage", 0)), Color("d64533"))
	hud.refresh()


func _on_unit_spawned(unit_id: String) -> void:
	if state.units.has(unit_id):
		if not replaying and not replay_start.is_empty():
			replay_events.append({"type": "spawn", "id": unit_id, "cell": state.units[unit_id].cell})
		world.add_unit_view(unit_id, state.units[unit_id])


func _on_unit_died(unit_id: String) -> void:
	if not replaying and not replay_start.is_empty():
		replay_events.append({"type": "death", "id": unit_id})
	world.set_dying(unit_id, true)
	_play("death", -7.0)


func _on_battle_over(won: bool) -> void:
	var enemies := state.alive_units("enemy").size()
	var alive := state.alive_units("player").size()
	var has_next := won and Game.next_map_id() != ""
	hud.show_result(won, "Врагов осталось: %d · бойцов в строю: %d\nРаундов: %d" % [enemies, alive, state.turn_count], has_next)


# ---------- повтор раунда ----------

func _replay_reset() -> void:
	replay_round = -1
	replay_start.clear()
	replay_events.clear()
	last_replay.clear()
	replaying = false
	replay_done = true
	if hud != null:
		hud.set_replay_available(false)
		hud.set_replay_active(false)


func _replay_begin_round() -> void:
	replay_round = state.turn_count
	replay_start = _snapshot_units()
	replay_events.clear()


func _snapshot_units() -> Dictionary:
	var out := {}
	for id in state.units:
		var u: Dictionary = state.units[id]
		out[id] = {
			"cell": u.cell,
			"dying": bool(u.get("dying", false)),
			"crouched": bool(u.get("crouched", false)),
			"active": bool(u.get("active", true)),
		}
	return out


func _replay_finish_round() -> void:
	if replay_start.is_empty():
		return
	if replay_events.is_empty():
		last_replay = {}
		hud.set_replay_available(false)
		return
	last_replay = {
		"round": replay_round,
		"start": replay_start.duplicate(true),
		"events": replay_events.duplicate(true),
	}
	hud.set_replay_available(true)


func _sync_replay_button() -> void:
	if hud == null or state == null:
		return
	var can: bool = not last_replay.is_empty() and not busy and not replaying \
		and state.phase == "combat" and state.current_unit().get("team", "") == "player"
	hud.set_replay_available(can)


func _play_last_round(step_time: float = 0.11) -> void:
	if replaying or busy or last_replay.is_empty():
		return
	if state == null or state.current_unit().get("team", "") != "player":
		return
	replaying = true
	replay_done = false
	hud.set_replay_active(true)
	var rec: Dictionary = last_replay
	var start: Dictionary = rec.get("start", {})
	var events: Array = rec.get("events", [])
	hud.visible = false
	replay_label.text = "ПОВТОР РАУНДА %d" % int(rec.get("round", 1))
	replay_ui.visible = true
	world.clear_path()
	world.clear_highlights()
	world.set_selected("")

	for id in state.units:
		var node := world.unit_node(id)
		if node == null:
			continue
		if start.has(id):
			var st: Dictionary = start[id]
			node.visible = true
			world.place_unit(id, st.cell)
			world.set_crouch(id, st.crouched)
			world.set_dying(id, st.dying)
			world.set_unit_active(id, st.active)
		else:
			node.visible = false

	for ev in events:
		if not replaying:
			break
		match str(ev.get("type", "")):
			"move":
				await world.animate_path(str(ev.get("id", "")), ev.get("path", []), step_time)
			"attack":
				var a := str(ev.get("a", ""))
				var t := str(ev.get("t", ""))
				var dmg := int(ev.get("dmg", 0))
				if bool(ev.get("heal", false)):
					world.play_unit_anim(a, "attack")
					_play("heal", -8.0)
					_float_text(t, "+%d" % absi(dmg), Color("6fbf8f"))
					world.set_dying(t, false)
				else:
					world.play_unit_anim(a, "attack")
					_play("hit", -10.0, randf_range(0.9, 1.1))
					_float_text(t, "-%d" % dmg, Color("d64533"))
				await get_tree().create_timer(step_time * 3.0).timeout
			"death":
				world.set_dying(str(ev.get("id", "")), true)
				_play("death", -7.0)
				await get_tree().create_timer(step_time * 4.0).timeout
			"spawn":
				var sid := str(ev.get("id", ""))
				var snode := world.unit_node(sid)
				if snode == null and state.units.has(sid):
					world.add_unit_view(sid, state.units[sid])
					snode = world.unit_node(sid)
				if snode != null:
					snode.visible = true
					world.place_unit(sid, ev.get("cell", Vector2i.ZERO))
					world.set_unit_active(sid, true)
				await get_tree().create_timer(step_time * 3.0).timeout
		await get_tree().create_timer(step_time).timeout

	world.build(state)
	last_path.clear()
	hud.visible = true
	replay_ui.visible = false
	hud.set_replay_active(false)
	replaying = false
	hud.refresh()
	_sync_replay_button()
	_refresh_highlights()
	world.set_selected(state.current_unit().get("id", ""))
	replay_done = true


func _stop_replay() -> void:
	replaying = false


func _build_replay_ui() -> void:
	replay_ui = CanvasLayer.new()
	replay_ui.layer = 30
	add_child(replay_ui)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -170
	panel.offset_right = 170
	panel.offset_top = 18
	panel.offset_bottom = 66
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.08, 0.96)
	sb.border_color = Color("8fb3c7")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	replay_ui.add_child(panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	panel.add_child(h)
	replay_label = Label.new()
	replay_label.add_theme_font_size_override("font_size", 16)
	replay_label.add_theme_color_override("font_color", Color("d6e4e0"))
	replay_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(replay_label)
	var stop := Button.new()
	stop.text = "Остановить"
	stop.focus_mode = Control.FOCUS_NONE
	stop.add_theme_font_size_override("font_size", 12)
	stop.pressed.connect(_stop_replay)
	h.add_child(stop)
	replay_ui.visible = false


func _refresh_highlights() -> void:
	if state == null or editor_mode or paused:
		return
	world.clear_highlights()
	if state != null:
		world.sync_activity(state)
	hud.set_pending(pending)
	var u := state.current_unit()
	if u.is_empty() or u.team != "player" or state.phase != "combat":
		return
	var cells: Array = []
	for cell in state.grid.cells():
		if state.can_move(u.id, cell):
			cells.append(cell)
	world.highlight(cells)
	if pending == "primary" or pending == "secondary":
		var rng := state.attack_range(u, pending)
		var area: Array = []
		for cell in state.grid.cells():
			if state.unit_at(cell) != "":
				continue
			if Combat.distance(u.cell, cell) <= rng and LineOfSight.visible(state.grid, u.cell, cell):
				area.append(cell)
		world.highlight(area, Color("4e3733"))
		var marks: Array = []
		for id in state.units:
			if state.can_attack(u.id, id, pending):
				marks.append(state.units[id].cell)
		world.highlight(marks, Color("a04434"))


func _on_crouch() -> void:
	if state == null or paused:
		return
	var u := state.current_unit()
	if u.is_empty():
		return
	state.toggle_crouch(u.id)
	world.set_crouch(u.id, u.get("crouched", false))
	state._maybe_end_unit_turn()
	hud.refresh()
	_refresh_highlights()


func _on_end_turn() -> void:
	if state == null or state.phase != "combat" or paused:
		return
	busy = true
	state.finish_active_unit()
	await _run_enemies_if_needed()
	busy = false
	hud.refresh()
	_sync_replay_button()
	_refresh_highlights()


func _run_enemies_if_needed() -> void:
	if state != null and state.phase == "combat" and state.current_unit().get("team", "") == "enemy":
		await _run_enemies()


## Тестовый прогон: игроки идут к ближайшему врагу и стреляют, если достают.
func _walktest_players() -> void:
	for id in state.order:
		if state.phase != "combat":
			return
		var u: Dictionary = state.units.get(id, {})
		if u.get("team", "") != "player" or u.get("dying", false):
			continue
		state.current = state.order.find(id)
		state.begin_turn()
		var target := ""
		var best := 9999
		for eid in state.alive_units("enemy"):
			var e: Dictionary = state.units[eid]
			if e.get("is_hive", false):
				continue
			var d := Combat.distance(u.cell, e.cell)
			if d < best:
				best = d
				target = eid
		if target == "":
			return
		var path := Pathfinder.find_path(state.grid, u.cell, state.units[target].cell)
		if path.size() > 1:
			var steps := mini(path.size() - 1, int(u.move_left))
			while steps > 0 and state.unit_at(path[steps], false) != "":
				steps -= 1
			if steps > 0:
				state.move_unit(id, path[steps])
				world.place_unit(id, state.units[id].cell)
		for eid in state.alive_units("enemy"):
			if state.can_attack(id, eid, "primary"):
				state.attack(id, eid, "primary")
				break


func _run_enemies() -> void:
	var guard := 0
	while state != null and state.phase == "combat" and state.current_unit().get("team", "") == "enemy" and guard < 200:
		guard += 1
		var eid: String = state.current_unit().id
		last_path.erase(eid)
		state.run_enemy_turn(false)
		if last_path.has(eid):
			await world.animate_path(eid, last_path[eid])
			last_path.erase(eid)
		else:
			world.place_unit(eid, state.units[eid].cell)
		world.set_crouch(eid, state.units[eid].get("crouched", false))
		await get_tree().create_timer(0.12).timeout
		if state.phase != "combat":
			break
		state.end_turn()
		hud.refresh()
	if state != null:
		world.sync_activity(state)


# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if replaying:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_stop_replay()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if hud.crate_visible():
				hud.hide_crate()
				return
			if hud.inventory_visible():
				hud.hide_inventory()
				return
			if editor_mode:
				_toggle_editor()
			elif paused:
				_resume()
			elif state != null and state.phase == "combat":
				paused = true
				ui.show_pause()
			return
		if editor_mode:
			match event.keycode:
				KEY_F2:
					_toggle_editor()
				KEY_S:
					if editor != null:
						editor.request_save()
				KEY_R:
					if editor != null:
						editor.rotate_selected()
				KEY_P:
					if editor != null:
						editor.play_or_save()
			return
		if paused:
			return
		match event.keycode:
			KEY_I:
				if hud.inventory_visible():
					hud.hide_inventory()
				else:
					hud.show_inventory()
			KEY_F2:
				_toggle_editor()
			KEY_SPACE:
				_on_end_turn()
			KEY_1:
				pending = "primary" if pending != "primary" else ""
				_refresh_highlights()
			KEY_2:
				pending = "secondary" if pending != "secondary" else ""
				_refresh_highlights()
			KEY_C:
				_on_crouch()
			KEY_R:
				_start_map(map_id)
			KEY_Q:
				camera_yaw -= 45.0
				_update_camera()
			KEY_E:
				camera_yaw += 45.0
				_update_camera()
		return

	if paused:
		return

	if event is InputEventMouseMotion and editor_mode and editor != null and (paint_drag or erase_drag):
		var cell5 := _cell_under_mouse(event.position)
		if cell5 != Vector2i(-1, -1):
			editor.paint(cell5, erase_drag)
		return

	if event is InputEventMouseMotion and panning:
		var d: Vector2 = event.position - pan_last
		pan_last = event.position
		_pan_by_pixels(d)
		return

	if event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = false
		if event.button_index == MOUSE_BUTTON_LEFT:
			paint_drag = false
		if event.button_index == MOUSE_BUTTON_RIGHT:
			erase_drag = false
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			if editor_mode and get_viewport().get_mouse_position().x < 340:
				return
			_zoom_at(event.position, 0.88)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if editor_mode and get_viewport().get_mouse_position().x < 340:
				return
			_zoom_at(event.position, 1.12)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = true
			pan_last = event.position
		elif event.button_index == MOUSE_BUTTON_LEFT and state != null and state.grid:
			var cell := _cell_under_mouse(event.position)
			if cell == Vector2i(-1, -1):
				return
			if editor_mode and editor != null:
				paint_drag = true
				editor.paint(cell)
			else:
				_handle_click(cell)
		elif event.button_index == MOUSE_BUTTON_RIGHT and editor_mode and editor != null:
			var cell4 := _cell_under_mouse(event.position)
			if cell4 != Vector2i(-1, -1):
				erase_drag = true
				editor.paint(cell4, true)
		elif event.button_index == MOUSE_BUTTON_RIGHT and pending != "" and not editor_mode:
			pending = ""
			hud.set_hint("ЛКМ — идти · клик по врагу — атака · клик по союзнику — выбрать · Esc — пауза")
			_refresh_highlights()


func _world_point_under_mouse(screen: Vector2) -> Vector3:
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return camera_focus
	var t := -origin.y / dir.y
	return origin + dir * t


func _zoom_at(screen: Vector2, factor: float) -> void:
	var before := _world_point_under_mouse(screen)
	camera.size = clampf(camera.size * factor, 6.0, 60.0)
	_update_camera()
	var after := _world_point_under_mouse(screen)
	camera_focus += before - after
	_clamp_focus()
	_update_camera()


func _pan_by_pixels(d: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	var units_per_px := camera.size / maxf(1.0, vp.y)
	var basis := camera.global_transform.basis
	var right := Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	var down := Vector3(-basis.y.x, 0.0, -basis.y.z).normalized()
	camera_focus -= (right * d.x + down * d.y) * units_per_px
	_clamp_focus()
	_update_camera()


func _clamp_focus() -> void:
	if state == null:
		return
	var margin := 6.0
	camera_focus.x = clampf(camera_focus.x, -margin, state.grid.width - 1 + margin)
	camera_focus.z = clampf(camera_focus.z, -margin, state.grid.height - 1 + margin)


func _process(delta: float) -> void:
	if camera == null or paused:
		return
	if state != null and state.phase == "combat" and not busy and not editor_mode:
		var cu := state.current_unit()
		if cu.get("team", "") == "player" and not state.has_actions(cu):
			_settle_turn()
			return
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.z -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.z += 1
	var mp := get_viewport().get_mouse_position()
	if mp != last_mouse:
		last_mouse = mp
		_update_hover(mp)
	if move != Vector3.ZERO and not editor_mode:
		var yaw := deg_to_rad(camera_yaw)
		var dir := Vector3(move.x * cos(yaw) - move.z * sin(yaw), 0, move.x * sin(yaw) + move.z * cos(yaw))
		camera_focus += dir.normalized() * 8.0 * delta * (camera.size / 16.0)
		_update_camera()


func _update_hover(mp: Vector2) -> void:
	if state == null:
		return
	var cell := _cell_under_mouse(mp)
	if editor_mode:
		if editor != null:
			editor.hover(cell)
		return
	if cell == Vector2i(-1, -1):
		world.set_hover(Vector2i(-1, -1), Color.WHITE)
		if pinned_id == "":
			hud.hide_card()
		return
	var uid := state.unit_at(cell)
	var u := state.current_unit()
	var color := Color("8c8578")
	if uid != "":
		color = Color("d64533") if state.units[uid].team == "enemy" else Color("5fa8d3")
		hover_id = uid
	elif not u.is_empty() and u.team == "player" and state.can_move(u.id, cell):
		color = Color("59c08a")
		hover_id = ""
	else:
		hover_id = ""
	world.set_hover(cell, color)
	if uid != "" and (pinned_id == "" or pinned_id == uid):
		var preview := _preview_for(uid)
		print("DBG card uid=", uid, " preview=", preview)
		hud.show_card(state.units[uid], state, preview)
	elif pinned_id == "":
		hud.hide_card()
func _preview_for(target_id: String) -> Dictionary:
	var u := state.current_unit()
	if u.is_empty() or u.team != "player" or pending == "":
		return {}
	if not state.can_attack(u.id, target_id, pending):
		return {}
	var t: Dictionary = state.units[target_id]
	var w := state.weapon_of(u, pending)
	var expr := str(w.get("damage", "1d4"))
	if expr == "" or expr == "null":
		return {}
	var props: Array = w.get("properties", [])
	var dist := Combat.distance(u.cell, t.cell)
	var mode := Combat.advantage_mode(u, t, props)
	return Combat.preview(expr, int(t.armor), dist, props, mode)
func _open_crate(cell: Vector2i) -> void:
	if state == null or state.phase != "combat":
		return
	var u := state.current_unit()
	if u.get("team", "") != "player":
		return
	if not state.can_open_crate(u.id, cell):
		hud.add_log("Подойди к ящику вплотную")
		return
	crate_cell = cell
	hud.show_crate(cell, state.crate_items(cell), u.get("items", []))


func _capture_carry() -> Dictionary:
	var carry := {}
	if state == null:
		return carry
	for id in state.units:
		var u: Dictionary = state.units[id]
		if u.get("team", "") != "player":
			continue
		carry[id] = {"hp": int(u.hp), "items": u.get("items", []).duplicate(true),
			"armor_id": u.get("armor_id", "light_armor"), "armor": int(u.armor),
			"primary": u.get("primary", ""), "secondary": u.get("secondary", "")}
	return carry


func _next_mission() -> void:
	var nid := Game.next_map_id()
	if nid == "":
		return
	var carry := _capture_carry()
	hud.hide_result()
	_start_map(nid)
	for id in carry:
		if not state.units.has(id):
			continue
		var dst: Dictionary = state.units[id]
		var src: Dictionary = carry[id]
		dst.hp = mini(int(dst.max_hp), int(src.hp))
		dst.items = src.items
		dst.armor_id = src.armor_id
		dst.armor = src.armor
		dst.primary = src.primary
		dst.secondary = src.secondary
	world.build(state)
	hud.setup(state)
	hud.add_log("Кампания: %s" % nid)
	_focus_camera()
	_refresh_highlights()


func _settle_turn() -> void:
	if state == null or state.phase != "combat":
		return
	var u := state.current_unit()
	if u.get("team", "") == "player" and not state.has_actions(u):
		state.end_active_turn()
	if state.current_unit().get("team", "") == "enemy" and not busy:
		busy = true
		await _run_enemies()
		busy = false
	hud.refresh()
	_refresh_highlights()


func _handle_click(cell: Vector2i) -> void:
	if replaying:
		return
	if state == null or state.phase != "combat":
		return
	var u := state.current_unit()
	if u.is_empty() or u.team != "player":
		return
	var target := state.unit_at(cell)
	if target != "" and state.units[target].get("dying", false):
		if pending == "" or state.units[target].get("team", "") == "enemy":
			target = ""

	if state.grid.props.has(cell) and str(state.grid.props[cell]).begins_with("loot_"):
		_open_crate(cell)
		return

	if target != "" and state.units[target].team == "player" and target != u.id:
		if state.select_unit(target):
			hud.refresh()
			_refresh_highlights()
			return
	if target != "":
		pinned_id = target
	else:
		pinned_id = ""
	if target == "" and pinned_id == "":
		hud.hide_card()

	if pending == "again" and target != "":
		if not state.shoot_again(u.id, target).is_empty():
			pending = ""
			_settle_turn()
			hud.refresh()
			_refresh_highlights()
		return

	if pending == "grenade":
		if state.throw_grenade(u.id, cell):
			pending = ""
			_settle_turn()
			hud.refresh()
			_refresh_highlights()
		return
	if pending == "medkit" and target != "":
		if state.use_medkit(u.id, target):
			pending = ""
			_settle_turn()
			hud.refresh()
			_refresh_highlights()
		return
	if pending == "transfer" and target != "":
		if state.transfer_item(u.id, target):
			pending = ""
			hud.refresh()
		return

	if target != "" and target != u.id:
		if pending == "secondary":
			if state.can_attack(u.id, target, "secondary"):
				state.attack(u.id, target, "secondary")
				pending = ""
				_settle_turn()
				hud.refresh()
				_refresh_highlights()
			else:
				hud.add_log("Цель вне зоны или действие недоступно")
			return
		if pending == "primary":
			if state.can_attack(u.id, target, "primary"):
				state.attack(u.id, target, "primary")
				pending = ""
				_settle_turn()
				hud.refresh()
				_refresh_highlights()
			elif state.can_shoot_again(u.id) and not state.shoot_again(u.id, target).is_empty():
				pending = ""
				_settle_turn()
				hud.refresh()
				_refresh_highlights()
			else:
				hud.add_log("Цель вне зоны или действие недоступно")
			return
		if not state.can_attack(u.id, target, "primary") and state.can_shoot_again(u.id):
			if not state.shoot_again(u.id, target).is_empty():
				_settle_turn()
				hud.refresh()
				_refresh_highlights()
				return
		if state.can_attack(u.id, target, "primary"):
			state.attack(u.id, target, "primary")
			pending = ""
			_settle_turn()
			hud.refresh()
			_refresh_highlights()
			return
		if state.can_attack(u.id, target, "secondary"):
			state.attack(u.id, target, "secondary")
			pending = ""
			_settle_turn()
			hud.refresh()
			_refresh_highlights()
			return
		hud.add_log("Цель вне зоны или действие недоступно")
		return

	if state.move_unit(u.id, cell):
		if fast_selftest:
			world.place_unit(u.id, state.units[u.id].cell)
		else:
			busy = true
			if last_path.has(u.id):
				await world.animate_path(u.id, last_path[u.id])
				last_path.erase(u.id)
			else:
				world.place_unit(u.id, state.units[u.id].cell)
			busy = false
		_settle_turn()
		hud.refresh()
		_refresh_highlights()


# ---------- editor ----------

func _toggle_editor() -> void:
	editor_mode = not editor_mode
	if editor_mode:
		if editor == null:
			editor = LevelEditor.new()
			add_child(editor)
			editor.play_requested.connect(_on_editor_play)
			editor.menu_requested.connect(func():
				editor_mode = false
				editor.visible = false
				world.set_units_visible(true)
				_to_menu())
		editor.setup(state.grid, world, ContentDB.map_def(map_id), map_id)
		editor.visible = true
		hud.visible = false
		world.clear_highlights()
		world.set_selected("")
		world.set_units_visible(false)
		paused = false
		ui.hide_pause()
	else:
		if editor != null:
			editor.visible = false
		world.set_units_visible(true)
		hud.visible = true
		_refresh_highlights()


func _on_editor_play(id: String) -> void:
	editor_mode = false
	if editor != null:
		editor.visible = false
	hud.visible = true
	world.set_units_visible(true)
	world.clear()
	_start_map(id)


# ---------- helpers ----------

func _float_text(unit_id: String, text: String, color: Color) -> void:
	var node := world.unit_node(unit_id)
	if node == null:
		return
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.modulate = color
	label.outline_size = 16
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position = node.position + Vector3(0, 1.6, 0)
	add_child(label)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(label, "position:y", label.position.y + 1.2, 0.9)
	tw.tween_property(label, "modulate:a", 0.0, 0.9)
	tw.chain().tween_callback(label.queue_free)


func _cell_under_mouse(screen_pos: Vector2) -> Vector2i:
	if state == null:
		return Vector2i(-1, -1)
	var vp := get_viewport().get_visible_rect().size
	var px_per_unit := vp.y / maxf(1.0, camera.size)
	var limit := (px_per_unit * 0.75) * (px_per_unit * 0.75)
	var best := Vector2i(-1, -1)
	var best_d := 1e20
	for cell in state.grid.cells():
		var p := camera.unproject_position(Vector3(cell.x, 0.0, cell.y))
		var d := p.distance_squared_to(screen_pos)
		if d < best_d:
			best_d = d
			best = cell
	if best_d > limit:
		return Vector2i(-1, -1)
	return best


func _maybe_screenshot() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ui-shot="):
			var spec := a.substr(10).split(":", true, 1)
			var screen_name := spec[0]
			var path3 := spec[1]
			match screen_name:
				"menu": ui.show_menu()
				"settings": ui.show_settings()
				"mechanics": ui.show_mechanics()
				"levels": ui.show_levels()
			await get_tree().process_frame
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(path3)
			print("shot -> ", path3)
			_quit()
		elif a.begins_with("--shot="):
			var path := a.substr(7)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(path)
			print("shot -> ", path)
			_quit()
		elif a.begins_with("--editor-shot="):
			var path2 := a.substr(14)
			_toggle_editor()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(path2)
			print("shot -> ", path2)
			_quit()
		elif a == "--selftest":
			await _selftest()
		elif a.begins_with("--inv-shot="):
			var ip := a.substr(11)
			for i in 5:
				await get_tree().process_frame
			hud.show_inventory()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ip)
			print("shot -> ", ip)
			_quit()
		elif a.begins_with("--attack-shot="):
			var ap := a.substr(14)
			for i in 6:
				await get_tree().process_frame
			var enemy := state.alive_units("enemy")
			if not enemy.is_empty():
				var eid: String = enemy[0]
				var ecell: Vector2i = state.units[eid].cell
				var u := state.current_unit()
				for n in state.grid.neighbors(ecell):
					if state.unit_at(n) == "":
						u.cell = n
						state.units[u.id].cell = n
						world.place_unit(u.id, n)
						break
				pending = "primary"
				_refresh_highlights()
				_update_hover(camera.unproject_position(Vector3(ecell.x, 0.0, ecell.y)))
				last_mouse = get_viewport().get_mouse_position()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(ap)
			print("shot -> ", ap)
			_quit()
		elif a.begins_with("--crate-shot="):
			var cp := a.substr(13)
			for i in 6:
				await get_tree().process_frame
			var u := state.current_unit()
			for cell in state.crates:
				var spot := Vector2i(-1, -1)
				for n in state.grid.neighbors(cell):
					if state.unit_at(n) == "":
						spot = n
						break
				if spot != Vector2i(-1, -1):
					u.cell = spot
					state.units[u.id].cell = spot
					world.place_unit(u.id, spot)
					_open_crate(cell)
					break
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(cp)
			print("shot -> ", cp)
			_quit()
		elif a == "--turntest" or a.begins_with("--turntest="):
			var test_map := ""
			if a.begins_with("--turntest="):
				test_map = a.substr(11)
			var walk := test_map.ends_with(":walk")
			if walk:
				test_map = test_map.trim_suffix(":walk")
			if test_map != "" and ContentDB.maps.has(test_map):
				_start_map(test_map)
			for i in 5:
				await get_tree().process_frame
			var moved := {}
			var attacks := {}
			var attack_cb := func(aid, _tid, _res): attacks[aid] = int(attacks.get(aid, 0)) + 1
			state.attacked.connect(attack_cb)
			var moved_total := 0
			for round_i in 6:
				var before := {}
				for id in state.units:
					if state.units[id].team == "enemy":
						before[id] = state.units[id].cell
				if walk:
					_walktest_players()
				for id in state.units:
					if state.units[id].team == "player":
						state.units[id].move_left = 0
						state.units[id].primary_used = true
						state.units[id].secondary_used = true
				if state.phase != "combat":
					break
				await _on_end_turn()
				for id in before:
					if state.units.has(id) and state.units[id].cell != before[id]:
						moved[id] = int(moved.get(id, 0)) + 1
						moved_total += 1
			var idle := 0
			for id in state.units:
				var u: Dictionary = state.units[id]
				if u.team != "enemy" or u.get("is_hive", false):
					continue
				print("TURNTEST %s %s moved=%d attacks=%d active=%s" % [
					id, u.class_id, int(moved.get(id, 0)), int(attacks.get(id, 0)),
					str(u.get("active", true))])
				if int(moved.get(id, 0)) == 0 and int(attacks.get(id, 0)) == 0:
					idle += 1
			print("TURNTEST map=%s moved=%d idle=%d current=%s" % [
				map_id, moved_total, idle, state.current_unit().get("team", "-")])
			if walk:
				for id in state.units:
					var wu: Dictionary = state.units[id]
					if wu.team != "enemy" or wu.get("is_hive", false):
						continue
					var near_d := 9999
					var near_los := false
					for pid in state.alive_units("player"):
						var pl: Dictionary = state.units[pid]
						var d := Combat.distance(wu.cell, pl.cell)
						if d < near_d:
							near_d = d
						if d <= 10 and LineOfSight.visible(state.grid, wu.cell, pl.cell):
							near_los = true
					print("WALK %s %s cell=%s active=%s dist=%d los=%s" % [
						id, wu.class_id, str(wu.cell), str(wu.get("active", true)),
						near_d, str(near_los)])
			if state.attacked.is_connected(attack_cb):
				state.attacked.disconnect(attack_cb)
			_quit(0 if state.phase == "combat" else 2)
		elif a == "--replaytest" or a.begins_with("--replaytest="):
			var test_map := ""
			if a.begins_with("--replaytest="):
				test_map = a.substr(13)
			if test_map != "" and ContentDB.maps.has(test_map):
				_start_map(test_map)
			for i in 5:
				await get_tree().process_frame
			_walktest_players()
			for id in state.units:
				if state.units[id].team == "player":
					state.units[id].move_left = 0
					state.units[id].primary_used = true
					state.units[id].secondary_used = true
			await _on_end_turn()
			var btn_ok: bool = hud.replay_available and not hud.btn_replay.disabled
			var shot := ""
			var live_shot := ""
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--replay-shot="):
					shot = arg.trim_prefix("--replay-shot=")
				elif arg.begins_with("--replay-live-shot="):
					live_shot = arg.trim_prefix("--replay-live-shot=")
			if shot != "":
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(shot)
				print("replay shot -> ", shot)
			var ev_count: int = int(last_replay.get("events", []).size())
			if ev_count > 0 and live_shot != "":
				_play_last_round(0.12)
				await get_tree().create_timer(0.8).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(live_shot)
				print("replay live shot -> ", live_shot)
				_stop_replay()
				var guard := 0
				while not replay_done and guard < 200:
					await get_tree().create_timer(0.03).timeout
					guard += 1
			elif ev_count > 0:
				await _play_last_round(0.01)
			var ok := btn_ok and hud.replay_available and not hud.btn_replay.disabled
			for id in state.units:
				var node := world.unit_node(id)
				var want := world.cell_pos(state.units[id].cell)
				if node != null and Vector2(node.position.x, node.position.z).distance_to(Vector2(want.x, want.z)) > 0.01:
					print("DBG pos ", id, " at ", node.position, " want ", want)
					ok = false
			print("REPLAYTEST map=%s ok=%s events=%d round=%s" % [
				map_id, str(ok), ev_count, str(last_replay.get("round", -1))])
			_quit(0 if ok and ev_count > 0 else 2)
		elif a == "--cameratest":
			await _cameratest()
		elif a.begins_with("--hover-shot="):
			var hp := a.substr(13)
			for i in 6:
				await get_tree().process_frame
			_focus_camera()
			_update_camera()
			await get_tree().process_frame
			var enemy := state.alive_units("enemy")
			if not enemy.is_empty():
				var eu: Dictionary = state.units[enemy[0]]
				var sp := camera.unproject_position(Vector3(eu.cell.x, 0.0, eu.cell.y))
				_update_hover(sp)
			await get_tree().process_frame
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(hp)
			print("shot -> ", hp)
			_quit()


func _selftest() -> void:
	fast_selftest = true
	for i in 8:
		await get_tree().process_frame
	_focus_camera()
	_update_camera()
	await get_tree().process_frame
	var u := state.current_unit()
	var start: Vector2i = u.cell
	var target := Vector2i(-1, -1)
	for cell in state.grid.cells():
		if state.can_move(u.id, cell):
			target = cell
			break
	if target == Vector2i(-1, -1):
		print("SELFTEST fail: нет достижимой клетки")
		_quit(1)
		return

	busy = false
	var screen := camera.unproject_position(Vector3(target.x, 0.0, target.y))
	_click(screen)
	for i in 3:
		await get_tree().process_frame
	var moved: bool = state.units[u.id].cell == target
	print("SELFTEST move=%s from=%s to=%s" % ["ok" if moved else "fail", str(start), str(target)])

	var enemy := state.alive_units("enemy")
	var logs: Array[String] = []
	state.logged.connect(func(t): logs.append(t))
	var attack_ok := false
	if not enemy.is_empty():
		var eid: String = enemy[0]
		var ecell: Vector2i = state.units[eid].cell
		var spot := ecell
		for n in state.grid.neighbors(ecell):
			if state.unit_at(n) == "":
				spot = n
				break
		u = state.current_unit()
		u.cell = spot
		state.units[u.id].cell = spot
		u.primary_used = false
		world.place_unit(u.id, spot)
		var before: int = int(state.units[eid].hp)
		busy = false
		_click(camera.unproject_position(Vector3(ecell.x, 0.0, ecell.y)))
		await get_tree().process_frame
		await get_tree().process_frame
		var after: int = int(state.units[eid].hp)
		attack_ok = after < before
		print("SELFTEST attack=%s hp %d -> %d" % ["ok" if attack_ok else "fail", before, after])
		var dice_ok := false
		for line in logs:
			if line.contains("броня"):
				dice_ok = true
		print("SELFTEST dice_log=%s" % ["ok" if dice_ok else "fail"])

	var again_ok := true
	var alive2 := state.alive_units("enemy")
	if not alive2.is_empty():
		var medic: Dictionary = state.units["medic"]
		state.current = state.order.find("medic")
		state.begin_turn()
		medic.primary_used = true
		medic.secondary_used = false
		medic.move_left = 0
		var eid2: String = alive2[0]
		var ecell2: Vector2i = state.units[eid2].cell
		var spot2 := ecell2
		for n in state.grid.neighbors(ecell2):
			if state.unit_at(n, false) == "":
				spot2 = n
				break
		medic.cell = spot2
		world.place_unit("medic", spot2)
		pending = "primary"
		_handle_click(ecell2)
		again_ok = bool(medic.secondary_used)
		pending = ""
	print("SELFTEST second_shot=%s" % ["ok" if again_ok else "fail"])

	var save_ok := _selftest_save()
	print("SELFTEST save=%s" % ["ok" if save_ok else "fail"])

	var editor_ok := await _selftest_editor()
	print("SELFTEST editor=%s" % ["ok" if editor_ok else "fail"])

	var u0 := state.current_unit()
	var assign_ok := state.assign_item(u0.id, "secondary", "grenade")
	print("SELFTEST assign=%s" % ["ok" if assign_ok else "fail"])
	var result_ok := await _selftest_result()
	print("SELFTEST result=%s" % ["ok" if result_ok else "fail"])

	_quit(0 if moved and attack_ok and again_ok and save_ok and editor_ok and result_ok and assign_ok else 2)


func _selftest_editor() -> bool:
	_toggle_editor()
	if editor == null:
		return false
	var direct_before: bool = editor.would_play_directly()
	editor.brush = "wall_panel"
	var cell := Vector2i(-1, -1)
	for c in state.grid.cells():
		if state.grid.is_walkable(c):
			cell = c
			break
	if cell == Vector2i(-1, -1):
		return false
	busy = false
	_click(camera.unproject_position(Vector3(cell.x, 0.0, cell.y)))
	await get_tree().process_frame
	await get_tree().process_frame
	var added: bool = state.grid.blocked.has(cell)
	var dirty_after: bool = not editor.is_clean()
	var direct_after: bool = editor.would_play_directly()
	_toggle_editor()
	return added and direct_before and dirty_after and not direct_after


func _selftest_result() -> bool:
	for id in state.units:
		if state.units[id].team == "enemy":
			state.units[id].hp = 0
			state.units[id].dying = true
	state._check_end()
	await get_tree().process_frame
	var shown: bool = hud.result_visible()
	var btn := _find_button(hud, "Сыграть ещё раз")
	if btn == null:
		return false
	var center := btn.global_position + btn.size * 0.5
	_click(center)
	await get_tree().process_frame
	await get_tree().process_frame
	var hidden: bool = not hud.result_visible()
	return shown and hidden


func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for c in node.get_children():
		var r := _find_button(c, text)
		if r:
			return r
	return null


func _selftest_save() -> bool:
	var hp_before: int = int(state.units["officer"].hp)
	Saves.save_battle(map_id, state)
	state.units["officer"].hp = 1
	var data: Dictionary = Saves.load_save()
	if data.is_empty():
		return false
	Saves.apply_to(state, data)
	return int(state.units["officer"].hp) == hp_before


func _click(screen: Vector2) -> void:
	var vp := get_viewport().get_visible_rect().size
	var ws := Vector2(DisplayServer.window_get_size())
	var win := Vector2(screen.x / vp.x * ws.x, screen.y / vp.y * ws.y)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = win
	ev.global_position = screen
	Input.parse_input_event(ev)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = win
	up.global_position = screen
	Input.parse_input_event(up)


func _cameratest() -> void:
	for i in 4:
		await get_tree().process_frame
	_focus_camera()
	_update_camera()
	var vp := get_viewport().get_visible_rect().size
	var probe := vp * Vector2(0.72, 0.35)
	var before := _world_point_under_mouse(probe)
	_zoom_at(probe, 0.7)
	var after := _world_point_under_mouse(probe)
	var drift := (before - after).length()
	print("CAMERA zoom_drift=%.4f size=%.2f" % [drift, camera.size])
	var focus_before := camera_focus
	_pan_by_pixels(Vector2(120, 60))
	print("CAMERA pan_delta=%.2f" % (camera_focus - focus_before).length())
	_quit(0 if drift < 0.35 else 2)