extends Node
## 音效、界面和手感的总入口。设置写在 user://polish_settings.cfg。
## 测试开关（--trial-test / --lane-test / --autotest 等）不改手感、不弹菜单。

const SETTINGS_PATH := "user://polish_settings.cfg"

var master_v := 0.82
var music_v := 0.42
var sfx_v := 0.9
var muted := false
var sensitivity := 1.0
var saved_preset := -1
var base_turn := 100.0
var base_pivot := 70.0
var _mode := ""

var audio: Node
var feel: Node
var hud: Node
var menu: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	_capture_rates()
	_ensure_buses()
	apply_volumes()
	if boot_mode() == "shot":
		var g := get_parent().get_node_or_null("Graphics")
		if g:
			g.preset = 3
			g.auto_lock = true
			g.tier = 0
			g.apply()
		var win := get_window()
		win.mode = Window.MODE_WINDOWED
		win.size = Vector2i(1440, 900)
	audio = _spawn("AudioDirector", "res://scripts/audio_director.gd")
	feel = _spawn("GameFeel", "res://scripts/game_feel.gd")
	hud = _spawn("HudModern", "res://scripts/hud_modern.gd")
	menu = _spawn("GameMenu", "res://scripts/game_menu.gd")


func _spawn(node_name: String, path: String) -> Node:
	var node: Node = load(path).new()
	node.name = node_name
	node.set("polish", self)
	add_child(node)
	return node


func boot_mode() -> String:
	if _mode != "":
		return _mode
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--polish-shot"):
			_mode = "shot"
			return _mode
		if a == "--polish-check":
			_mode = "check"
			return _mode
	for a in args:
		if a.begins_with("--"):
			_mode = "auto"
			return _mode
	_mode = "play"
	return _mode


func wants_feel() -> bool:
	var mode := boot_mode()
	return mode == "play" or mode == "shot"


func on_escape() -> void:
	if menu and menu.has_method("on_escape"):
		menu.on_escape()
	else:
		get_tree().quit()


func on_boot_ready() -> void:
	match boot_mode():
		"auto":
			return
		"check":
			_self_check()
		"shot":
			await _shot()
		_:
			_apply_sensitivity()
			_apply_saved_preset()
			if menu:
				menu.show_title()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_N:
			set_muted(not muted)
			get_viewport().set_input_as_handled()


func set_muted(v: bool) -> void:
	muted = v
	apply_volumes()
	save_settings()
	if hud and hud.has_method("refresh_mute"):
		hud.refresh_mute()
	if menu and menu.has_method("sync_controls"):
		menu.sync_controls()


func set_master(v: float) -> void:
	master_v = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_settings()


func set_music(v: float) -> void:
	music_v = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_settings()


func set_sfx(v: float) -> void:
	sfx_v = clampf(v, 0.0, 1.0)
	apply_volumes()
	save_settings()


func set_sensitivity(v: float) -> void:
	sensitivity = clampf(v, 0.55, 1.7)
	_apply_sensitivity()
	save_settings()


func set_preset(i: int) -> void:
	saved_preset = i
	var g := get_parent().get_node_or_null("Graphics")
	if g:
		g.preset = i
		g.auto_lock = true
		g.tier = 0
		g.apply()
		if g.has_method("_toast"):
			g._toast("画质 · %s" % g.PRESET_NAME[i])
	save_settings()


func apply_volumes() -> void:
	var master := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(master, muted)
	AudioServer.set_bus_volume_db(master, linear_to_db(maxf(master_v, 0.0001)))
	var music := AudioServer.get_bus_index("Music")
	if music >= 0:
		AudioServer.set_bus_volume_db(music, linear_to_db(maxf(music_v, 0.0001)))
	var sfx := AudioServer.get_bus_index("SFX")
	if sfx >= 0:
		AudioServer.set_bus_volume_db(sfx, linear_to_db(maxf(sfx_v, 0.0001)))


func _ensure_buses() -> void:
	if AudioServer.get_bus_index("Music") < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "Music")
		AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_index("SFX") < 0:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, "SFX")
		AudioServer.set_bus_send(j, "Master")


func _capture_rates() -> void:
	var car := get_tree().get_first_node_in_group("player_car")
	if car == null:
		return
	base_turn = float(car.turn_rate)
	base_pivot = float(car.pivot_rate)


func _apply_sensitivity() -> void:
	if boot_mode() == "auto" or boot_mode() == "check":
		return
	var car := get_tree().get_first_node_in_group("player_car")
	if car == null:
		return
	car.turn_rate = base_turn * sensitivity
	car.pivot_rate = base_pivot * sensitivity


func _apply_saved_preset() -> void:
	if saved_preset < 0:
		return
	var g := get_parent().get_node_or_null("Graphics")
	if g == null:
		return
	g.preset = saved_preset
	g.auto_lock = true
	g.tier = 0
	g.apply()


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) != OK:
		return
	master_v = float(cf.get_value("audio", "master", master_v))
	music_v = float(cf.get_value("audio", "music", music_v))
	sfx_v = float(cf.get_value("audio", "sfx", sfx_v))
	muted = bool(cf.get_value("audio", "muted", muted))
	sensitivity = float(cf.get_value("feel", "sensitivity", sensitivity))
	saved_preset = int(cf.get_value("gfx", "preset", saved_preset))


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("audio", "master", master_v)
	cf.set_value("audio", "music", music_v)
	cf.set_value("audio", "sfx", sfx_v)
	cf.set_value("audio", "muted", muted)
	cf.set_value("feel", "sensitivity", sensitivity)
	cf.set_value("gfx", "preset", saved_preset)
	cf.save(SETTINGS_PATH)


func _self_check() -> void:
	var ok := true
	if AudioServer.get_bus_index("Music") < 0 or AudioServer.get_bus_index("SFX") < 0:
		print("POLISH FAIL buses")
		ok = false
	if audio == null or not audio.has_method("stream_ok"):
		print("POLISH FAIL audio")
		ok = false
	elif not audio.stream_ok():
		ok = false
	if hud == null or menu == null or feel == null:
		print("POLISH FAIL nodes")
		ok = false
	var needed := ["开始驾驶", "计时赛", "设置", "继续驾驶", "退出游戏", "画质", "主音量", "静音"]
	var blob := ""
	if menu and menu.has_method("debug_text"):
		blob = menu.debug_text()
	for word in needed:
		if not blob.contains(word):
			print("POLISH FAIL text ", word)
			ok = false
	master_v = 0.5
	save_settings()
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) != OK or not is_equal_approx(float(cf.get_value("audio", "master", 0.0)), 0.5):
		print("POLISH FAIL settings")
		ok = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	print("POLISH PASS" if ok else "POLISH FAIL")
	get_tree().quit(0 if ok else 1)


func _shot() -> void:
	var g := get_parent().get_node_or_null("Graphics")
	if g:
		g.preset = 3
		g.auto_lock = true
		g.tier = 0
		g.apply()
	var win := get_window()
	win.mode = Window.MODE_WINDOWED
	win.size = Vector2i(1440, 900)
	var car := get_tree().get_first_node_in_group("player_car")
	if car:
		car.global_position = Vector3(-40, 80, 180)
		car.rotation = Vector3.ZERO
		car.flying = true
		car.velocity = Vector3(0, 6, -18)
		car.speed = 28.0
		car.virtual_throttle = 1.0
		car.virtual_jet = true
		car.reset_physics_interpolation()
	await get_tree().create_timer(1.5).timeout
	if car:
		car.virtual_throttle = 0.4
		car.virtual_jet = false
		car.virtual_boost = false
		car.hovering = true
		car.flying = true
		car.hover_alt = car.global_position.y
		car.velocity = Vector3.ZERO
		car.energy = 64.0
	get_tree().paused = true
	var trial := get_parent().get_node_or_null("TimeTrial")
	if trial:
		trial.phase = 2
		trial.elapsed = 48.36
		trial.next_i = 3
		trial.best = 96.2
	if hud and hud.has_method("seed_demo"):
		hud.seed_demo()
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_shot("hud-play.png")
	if menu:
		menu.show_pause()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_shot("menu-pause.png")
	if menu:
		menu.show_settings("paused")
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_shot("menu-settings.png")
	if menu:
		menu.show_title()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save_shot("menu-title.png")
	print("POLISH SHOT done speed=%.0f" % (car.speed_kmh() if car else -1.0))
	get_tree().quit()


func _save_shot(filename: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := "/opt/cursor/artifacts/" + filename
	DirAccess.make_dir_recursive_absolute("/opt/cursor/artifacts")
	var err := img.save_png(path)
	print("POLISH SHOT %s err=%d size=%dx%d" % [path, err, img.get_width(), img.get_height()])
