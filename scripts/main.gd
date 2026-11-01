extends Node3D
## 组装整个游戏：天空、太阳、城市、车、镜头、UI。

var car: CharacterBody3D
var cam_rig: Node3D
var hud: CanvasLayer
var city: Node3D


func _ready() -> void:
	# --seed=N 固定城市随机种子（截图/回归测试用，保证每次生成同一个城）
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed(int(a.substr(7)))
	_setup_environment()
	_setup_sun()
	if "--models" in OS.get_cmdline_user_args():
		_models_stage()
	else:
		_build_city()
	_spawn_car()
	_setup_camera()
	_setup_hud()
	# --clean：隐藏车模型和 HUD，用来拍干净的宣传图
	if "--clean" in OS.get_cmdline_user_args():
		if car.model != null:
			car.model.visible = false
		if hud != null:
			hud.visible = false
	await _warmup()
	if "--autotest" in OS.get_cmdline_user_args():
		await _autotest()
	if "--cathedral-info" in OS.get_cmdline_user_args():
		await _cathedral_info()
	if "--test-pivot" in OS.get_cmdline_user_args():
		await _test_pivot()
	if "--test-wall" in OS.get_cmdline_user_args():
		await _test_wall()
	if "--test-tower" in OS.get_cmdline_user_args():
		await _test_tower()
	if "--hover" in OS.get_cmdline_user_args():
		await _hover_test()
	if "--gate" in OS.get_cmdline_user_args():
		await _gate_test()
	if "--bench" in OS.get_cmdline_user_args():
		await _bench()
	if "--bench-long" in OS.get_cmdline_user_args():
		await _bench_long()
	if "--smooth" in OS.get_cmdline_user_args():
		_smooth()
	elif "--probe" in OS.get_cmdline_user_args():
		_probe()
	elif "--cloud" in OS.get_cmdline_user_args():
		_cloud_test()
	elif "--airjet" in OS.get_cmdline_user_args():
		_airjet_test()
	elif "--look" in OS.get_cmdline_user_args():
		_look_test()
	elif "--plaza" in OS.get_cmdline_user_args():
		_plaza_test()
	elif "--step" in OS.get_cmdline_user_args():
		_step_test()
	elif "--entry" in OS.get_cmdline_user_args():
		_entry_test()
	elif "--ramp" in OS.get_cmdline_user_args():
		_ramp_test()
	elif "--vibe" in OS.get_cmdline_user_args():
		_vibe()
	elif "--jitter-cycle" in OS.get_cmdline_user_args():
		_jitter_cycle()
	elif "--jitter" in OS.get_cmdline_user_args():
		await _jitter()
	if "--demo-drive" in OS.get_cmdline_user_args():
		await _demo_drive()
	_maybe_screenshot()


func _setup_environment() -> void:
	if "--taaoff" in OS.get_cmdline_user_args():
		get_viewport().use_taa = false
		get_viewport().msaa_3d = Viewport.MSAA_2X
	elif "--msaa4" in OS.get_cmdline_user_args():
		get_viewport().use_taa = false
		get_viewport().msaa_3d = Viewport.MSAA_4X
	if "--mailbox" in OS.get_cmdline_user_args():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
		print("VSYNC mailbox")
	if "--noshadow" in OS.get_cmdline_user_args():
		for l in find_children("*", "DirectionalLight3D", true, false):
			(l as DirectionalLight3D).shadow_enabled = false
		print("SHADOW off")
	if "--notaa" in OS.get_cmdline_user_args():
		get_viewport().use_taa = false
		get_viewport().msaa_3d = Viewport.MSAA_2X
	elif "--lowq" in OS.get_cmdline_user_args():
		get_viewport().use_taa = false
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	else:
		# 用 MSAA 4x 而不是 TAA：TAA 有历史重投影，高速移动时细杆/楼边会爬行闪烁
		get_viewport().use_taa = false
		get_viewport().msaa_3d = Viewport.MSAA_4X
		get_viewport().scaling_3d_scale = 1.0
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("62b8ea")
	sm.sky_horizon_color = Color("dcf1fb")
	sm.ground_bottom_color = Color("e6eef0")
	sm.ground_horizon_color = Color("dcf1fb")
	sm.sun_angle_max = 25.0
	sm.sun_curve = 0.14
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.58
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false
	env.ssao_enabled = false
	# 远处空气透视：城市边缘化进天色，飞高时更有纵深
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 520.0
	env.fog_depth_end = 2400.0
	env.fog_depth_curve = 1.5
	env.fog_light_color = Color("dcf1fb")
	env.fog_light_energy = 1.0
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _setup_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -42, 0)
	sun.light_energy = 0.62
	sun.light_color = Color("fff4dc")
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 170.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)


func _warmup() -> void:
	# 把车抬到高空俯视全城，预热着色器与阴影，避免开局前十秒一顿一顿
	var spawn := car.global_position
	var spawn_yaw := car.rotation.y
	var label := Label.new()
	label.text = "预热中…"
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	label.position = Vector2(520, 330)
	label.size = Vector2(240, 50)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_child(label)

	car.flying = true
	car.global_position = Vector3(0.0, 340.0, 120.0)
	car.velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	label.text = "预热中… 仰视建筑"
	await get_tree().create_timer(0.7).timeout
	car.global_position = Vector3(0.0, 330.0, -300.0)
	car.rotate_y(deg_to_rad(180.0))
	car.reset_physics_interpolation()
	label.text = "预热中… 俯视全城"
	await get_tree().create_timer(0.7).timeout

	car.global_position = spawn
	car.rotation.y = spawn_yaw
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	car.flying = false
	car.reset_physics_interpolation()
	label.queue_free()
	await get_tree().process_frame


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				get_tree().quit()
			KEY_F11:
				var w := get_window()
				w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			KEY_R:
				car._respawn()
			KEY_F:
				car.toggle_hover()
			KEY_F3:
				hud.toggle_stats()
			KEY_F4:
				toggle_quality()
			KEY_F5:
				get_viewport().use_taa = not get_viewport().use_taa


var low_quality := false
var auto_lock := false

# ---- 自适应画质：游戏要发给别人，不能只按我这台机器调 ----
# 每 2 秒统计一次帧率：低于 50 就降渲染分辨率，再低就关阴影；稳定 57 以上再逐步升回去
var auto_scale := 1.0
var auto_shadows := true
var fps_t := 0.0
var fps_n := 0
var good_windows := 0


func _process(delta: float) -> void:
	if auto_lock:
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bench") or a.begins_with("--jitter") or a.begins_with("--shot"):
			auto_lock = true
			return
	fps_t += delta
	fps_n += 1
	if fps_t < 2.0:
		return
	var fps := fps_n / fps_t
	fps_t = 0.0
	fps_n = 0
	if fps < 50.0:
		good_windows = 0
		if auto_scale > 0.66:
			auto_scale = maxf(0.66, auto_scale - 0.12)
			_apply_auto()
		elif auto_shadows:
			auto_shadows = false
			_apply_auto()
	elif fps > 57.5:
		good_windows += 1
		if good_windows >= 4:
			good_windows = 0
			if not auto_shadows:
				auto_shadows = true
				_apply_auto()
			elif auto_scale < 1.0:
				auto_scale = minf(1.0, auto_scale + 0.06)
				_apply_auto()


func _apply_auto() -> void:
	get_viewport().scaling_3d_scale = auto_scale
	for l in find_children("*", "DirectionalLight3D", true, false):
		(l as DirectionalLight3D).shadow_enabled = auto_shadows
		(l as DirectionalLight3D).directional_shadow_max_distance = 170.0 if auto_shadows else 90.0
	hud.set_quality_hint(not auto_shadows, "画质自动降低（显卡吃力）· F4 手动切换")
	print("AUTOQ scale=%.2f shadows=%s" % [auto_scale, str(auto_shadows)])


func toggle_quality() -> void:
	auto_lock = true
	low_quality = not low_quality
	# 抗锯齿永不关闭：关掉后移动时细杆和建筑边缘会闪，玩家会当成"画面抖"
	get_viewport().use_taa = true
	get_viewport().msaa_3d = Viewport.MSAA_2X
	for l in find_children("*", "DirectionalLight3D", true, false):
		(l as DirectionalLight3D).directional_shadow_max_distance = 90.0 if low_quality else 170.0
		(l as DirectionalLight3D).shadow_enabled = not low_quality
	hud.set_quality_hint(low_quality, "低画质（阴影已关）· F4 恢复")
	print("QUALITY low=%s" % str(low_quality))


func _build_city() -> void:
	city = Node3D.new()
	city.name = "City"
	city.set_script(load("res://scripts/city.gd"))
	add_child(city)
	city.build()


## 素材检视台：一排模型按 0/90/180/270 摆开，看哪一面是正立面（门窗在哪侧）
## 用法：-- --models --shot=/tmp/m.png
func _models_stage() -> void:
	var stage := Node3D.new()
	stage.name = "ModelStage"
	add_child(stage)
	var ground := StaticBody3D.new()
	ground.position = Vector3(0, -0.5, 0)
	var gcs := CollisionShape3D.new()
	var gsh := BoxShape3D.new()
	gsh.size = Vector3(400, 1, 400)
	gcs.shape = gsh
	ground.add_child(gcs)
	stage.add_child(ground)
	var gmi := MeshInstance3D.new()
	var gbm := BoxMesh.new()
	gbm.size = Vector3(400, 1, 400)
	gmi.mesh = gbm
	stage.add_child(gmi)

	var toon := load("res://shaders/toon_tex.gdshader")
	var mat := ShaderMaterial.new()
	mat.shader = toon
	mat.set_shader_parameter("albedo_tex",
		load("res://assets/kenney/suburban/Textures/colormap.png"))
	var path := "res://assets/kenney/suburban/building-type-c.glb"
	var ps: PackedScene = load(path)
	for i in 4:
		var root: Node3D = ps.instantiate()
		root.position = Vector3(-30.0 + i * 20.0, 0, 0)
		root.rotation.y = deg_to_rad(90.0 * i)
		root.scale = Vector3(10, 10, 10)
		stage.add_child(root)
		for mi in _all_mi(root):
			mi.material_override = mat
		var lb := Label3D.new()
		lb.text = "rot %d" % (90 * i)
		lb.font_size = 64
		lb.pixel_size = 0.01
		lb.position = Vector3(-30.0 + i * 20.0, 0.4, 9.0)
		stage.add_child(lb)


func _all_mi(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_all_mi(c))
	return out


func _spawn_car() -> void:
	car = CharacterBody3D.new()
	car.name = "Car"
	car.set_script(load("res://scripts/car.gd"))
	car.position = Vector3(0, 1.2, 162)
	add_child(car)


func _setup_camera() -> void:
	cam_rig = Node3D.new()
	cam_rig.name = "CameraRig"
	cam_rig.set_script(load("res://scripts/camera_rig.gd"))
	cam_rig.car = car
	add_child(cam_rig)


func _setup_hud() -> void:
	hud = CanvasLayer.new()
	hud.name = "HUD"
	hud.set_script(load("res://scripts/hud.gd"))
	hud.car = car
	add_child(hud)


func _autotest() -> void:
	await get_tree().create_timer(0.8).timeout
	var p0: Vector3 = car.global_position
	car.virtual_throttle = 1.0
	await get_tree().create_timer(2.0).timeout
	print("TEST1 加速 dist=%.1f speed=%.0fkm/h y=%.2f 在地面=%s" % [
		p0.distance_to(car.global_position), car.speed_kmh(),
		car.global_position.y, str(car.is_on_floor())])

	car.virtual_boost = true
	await get_tree().create_timer(1.6).timeout
	print("TEST1b Shift加速 speed=%.0fkm/h 能量=%.0f" % [car.speed_kmh(), car.energy])
	car.virtual_boost = false

	car.virtual_throttle = 0.0
	car.speed = 0.0
	car.global_position = Vector3(0, 1.2, 250)
	car.velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.4).timeout

	car.virtual_throttle = 1.0
	car.virtual_steer = 0.35
	car.virtual_jet = true
	await get_tree().create_timer(2.5).timeout
	print("TEST2 起飞 flying=%s y=%.1f 能量=%.0f 速度=%.0f" % [
		str(car.flying), car.global_position.y, car.energy, car.speed_kmh()])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/08_autofly.png")

	car.virtual_jet = false
	car.virtual_throttle = 0.0
	car.virtual_steer = 0.0
	await get_tree().create_timer(6.0).timeout
	print("TEST3 降落 flying=%s y=%.1f 能量=%.0f" % [
		str(car.flying), car.global_position.y, car.energy])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/09_autoland.png")

	# TEST4：原地按空格起飞，水平位移应接近 0
	car.speed = 0.0
	car.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	var p0h: Vector3 = car.global_position
	car.virtual_jet = true
	await get_tree().create_timer(2.0).timeout
	var dh := Vector2(car.global_position.x - p0h.x, car.global_position.z - p0h.z).length()
	print("TEST4 原地起飞 水平位移=%.2fm 高度=%.1f 速度=%.1fkm/h" % [
		dh, car.global_position.y, car.speed_kmh()])

	# TEST5：空中只转弯，不该获得前进速度
	car.virtual_steer = 0.6
	await get_tree().create_timer(1.5).timeout
	print("TEST5 空中转弯 速度=%.1fkm/h" % car.speed_kmh())
	car.virtual_steer = 0.0
	car.virtual_jet = false
	get_tree().quit()


func _demo_drive() -> void:
	await get_tree().create_timer(0.4).timeout
	car.virtual_throttle = 1.0
	await get_tree().create_timer(1.6).timeout
	print("AUDIO 引擎 playing=%s db=%.1f pitch=%.2f | 风 db=%.1f | 喷气 db=%.1f | 速度%.0f" % [
		str(car.engine_snd.playing), car.engine_snd.volume_db, car.engine_snd.pitch_scale,
		car.wind_snd.volume_db, car.jet_snd.volume_db, car.speed_kmh()])
	car.virtual_steer = 0.25
	await get_tree().create_timer(1.2).timeout
	print("AUDIO 引擎 db=%.1f pitch=%.2f | 喷气 db=%.1f | 速度%.0f" % [
		car.engine_snd.volume_db, car.engine_snd.pitch_scale, car.jet_snd.volume_db, car.speed_kmh()])
	car.virtual_steer = 0.0
	await get_tree().create_timer(1.2).timeout
	get_tree().quit()


func _pct(a: Array, f: float) -> float:
	if a.is_empty():
		return 0.0
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(s.size() * f), 0, s.size() - 1)]


func _jitter() -> void:
	await get_tree().create_timer(0.6).timeout
	car.virtual_throttle = 1.0
	if "--steer" in OS.get_cmdline_user_args():
		car.virtual_steer = 0.5
	await get_tree().create_timer(1.0).timeout
	var prev_p: Vector3 = cam_rig.cam.global_position
	var last_car: Vector3 = car.get_global_transform_interpolated().origin
	var car_v: Array = []
	var cam_v: Array = []
	var gap: Array = []
	var slow := 0
	var n := 0
	for i in 180:
		await get_tree().process_frame
		var dt := maxf(get_process_delta_time(), 0.0001)
		var p: Vector3 = cam_rig.cam.global_position
		var cp: Vector3 = car.get_global_transform_interpolated().origin
		car_v.append(cp.distance_to(last_car) / dt)
		cam_v.append(p.distance_to(prev_p) / dt)
		gap.append(p.distance_to(cp))
		last_car = cp
		prev_p = p
		if dt > 0.02:
			slow += 1
		n += 1
	print("CARSTEP 车速 p5=%.1f p50=%.1f p95=%.1f 最慢/中位=%.2f" % [
		_pct(car_v, 0.05), _pct(car_v, 0.5), _pct(car_v, 0.95),
		_pct(car_v, 0.05) / maxf(_pct(car_v, 0.5), 0.001)])
	print("CAMSTEP 相机速 p5=%.1f p50=%.1f p95=%.1f 最慢/中位=%.2f" % [
		_pct(cam_v, 0.05), _pct(cam_v, 0.5), _pct(cam_v, 0.95),
		_pct(cam_v, 0.05) / maxf(_pct(cam_v, 0.5), 0.001)])
	print("GAP 车距 p5=%.3f p50=%.3f p95=%.3f 幅度=%.3f" % [
		_pct(gap, 0.05), _pct(gap, 0.5), _pct(gap, 0.95),
		_pct(gap, 0.95) - _pct(gap, 0.05)])
	print("FRAME 慢帧=%d/%d 速度=%.0f" % [slow, n, car.speed_kmh()])
	var it: Transform3D = car.get_global_transform_interpolated()
	print("INTERP 插值=%s 原始-插值差=%.4fm 插值模式=%d" % [
		str(car.is_physics_interpolation_enabled()),
		(car.global_position - it.origin).length(),
		get_tree().root.physics_interpolation_mode])
	get_tree().quit()


func _jitter_cycle() -> void:
	await get_tree().create_timer(0.5).timeout
	var phases := [
		{"n": "起步直行", "t": 1.8, "thr": 1.0, "st": 0.0, "jet": false},
		{"n": "加速转弯", "t": 1.8, "thr": 1.0, "st": 0.45, "jet": false},
		{"n": "喷气起飞", "t": 1.6, "thr": 1.0, "st": 0.0, "jet": true},
		{"n": "空中转弯", "t": 1.6, "thr": 1.0, "st": 0.4, "jet": true},
		{"n": "空中直飞", "t": 1.2, "thr": 1.0, "st": 0.0, "jet": true},
		{"n": "下落落地", "t": 1.6, "thr": 0.0, "st": 0.0, "jet": false},
	]
	var raw_vs: Array = []
	var interp_vs: Array = []
	var last_raw: Vector3 = car.global_position
	for ph in phases:
		car.virtual_throttle = ph["thr"]
		car.virtual_steer = ph["st"]
		car.virtual_jet = ph["jet"]
		var gaps: Array = []
		var vs: Array = []
		var jumps: Array = []
		var last_car: Vector3 = car.get_global_transform_interpolated().origin
		var last_gap := 0.0
		var first := true
		var t := 0.0
		while t < float(ph["t"]):
			await get_tree().process_frame
			var dt := maxf(get_process_delta_time(), 0.0001)
			t += dt
			var cp: Vector3 = car.get_global_transform_interpolated().origin
			var g: float = cam_rig.cam.global_position.distance_to(cp)
			vs.append(cp.distance_to(last_car) / dt)
			var rp: Vector3 = car.global_position
			raw_vs.append(rp.distance_to(last_raw) / dt)
			last_raw = rp
			interp_vs.append(cp.distance_to(last_car) / dt)
			gaps.append(g)
			if not first:
				jumps.append(absf(g - last_gap))
			first = false
			last_gap = g
			last_car = cp
		car.virtual_steer = 0.0
		print("PHASE %-8s 车速p5=%.1f p50=%.1f | 车距p50=%.2f | 单帧跳变 max=%.3f p90=%.3f" % [
			ph["n"], _pct(vs, 0.05), _pct(vs, 0.5), _pct(gaps, 0.5),
			_pct(jumps, 1.0), _pct(jumps, 0.9)])
	car.virtual_throttle = 0.0
	car.virtual_jet = false
	car.virtual_steer = 0.0
	var maxdiff := 0.0
	var raw_prev: Vector3 = car.global_position
	var interp_steps: Array = []
	var raw_steps: Array = []
	for i in 60:
		await get_tree().process_frame
		var dt := maxf(get_process_delta_time(), 0.0001)
		var raw: Vector3 = car.global_position
		var it: Vector3 = car.get_global_transform_interpolated().origin
		maxdiff = maxf(maxdiff, (raw - it).length())
		raw_steps.append(raw.distance_to(raw_prev) / dt)
		raw_prev = raw
	print("INTERP 启用=%s | 原始坐标车速p5/p50=%.2f | 插值坐标车速p5/p50=%.2f" % [
		str(car.is_physics_interpolation_enabled()),
		_pct(raw_vs, 0.05) / maxf(_pct(raw_vs, 0.5), 0.001),
		_pct(interp_vs, 0.05) / maxf(_pct(interp_vs, 0.5), 0.001)])
	print("CYCLE 结束")
	get_tree().quit()


func _vibe() -> void:
	await get_tree().create_timer(0.5).timeout
	car.virtual_throttle = 1.0
	await get_tree().create_timer(1.5).timeout
	var ys: Array = []
	var xs: Array = []
	var yaws: Array = []
	var rots: Array = []
	var pos: Array = []
	for i in 120:
		await get_tree().process_frame
		var it: Transform3D = car.get_global_transform_interpolated()
		ys.append(it.origin.y)
		xs.append(it.origin.x)
		yaws.append(it.basis.get_euler().y)
		rots.append(car.get_node("Model").rotation if car.has_node("Model") else Vector3.ZERO)
		pos.append(it.origin)
	var ymin := 9e9
	var ymax := -9e9
	for v in ys:
		ymin = minf(ymin, v)
		ymax = maxf(ymax, v)
	var flips := 0
	var xsteps: Array = []
	for i in range(1, ys.size()):
		if i + 1 < ys.size():
			var d1: float = ys[i] - ys[i - 1]
			var d2: float = ys[i + 1] - ys[i]
			if d1 * d2 < 0.0:
				flips += 1
	for i in range(1, xs.size()):
		xsteps.append(absf(xs[i] - xs[i - 1]))
	var sss := 0.0
	for v in xsteps:
		sss += v
	var moves: Array = []
	for i in range(1, pos.size()):
		moves.append((pos[i] as Vector3).distance_to(pos[i - 1]))
	var dyaw: Array = []
	for i in range(1, yaws.size()):
		dyaw.append(absf(float(yaws[i]) - float(yaws[i - 1])))
	var drot: Array = []
	for i in range(1, rots.size()):
		drot.append(((rots[i] as Vector3) - (rots[i - 1] as Vector3)).length())
	print("VIBE 车高峰峰=%.4fm | 每帧位移 p5=%.3f p50=%.3f p95=%.3f | 每帧偏航角 max=%.3f° p50=%.3f° | 模型局部旋转每帧变化 max=%.4f" % [
		ymax - ymin, _pct(moves, 0.05), _pct(moves, 0.5), _pct(moves, 0.95),
		rad_to_deg(_pct(dyaw, 1.0)), rad_to_deg(_pct(dyaw, 0.5)), _pct(drot, 1.0)])
	car.virtual_throttle = 0.0
	get_tree().quit()


func _plaza_test() -> void:
	car.global_position = Vector3(-200, 1.2, 352)
	car.rotation.y = 0.0
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.5).timeout
	car.virtual_throttle = 0.5
	for i in 6:
		await get_tree().create_timer(0.5).timeout
		print("PLAZA t=%.1f 位置=(%.1f, %.2f, %.1f) 速度=%.0f" % [
			(i + 1) * 0.5, car.global_position.x, car.global_position.y, car.global_position.z, car.speed_kmh()])
	car.virtual_throttle = 0.0
	get_tree().quit()


func _cloud_test() -> void:
	var idx := 0
	var c0: float = city.cloud_xf[idx].origin.x
	await get_tree().create_timer(2.0).timeout
	var c1: float = city.cloud_xf[idx].origin.x
	print("CLOUD 2秒后 x: %.2f → %.2f 位移=%.2f 米（云朵数量=%d）" % [c0, c1, c1 - c0, city.cloud_xf.size()])
	get_tree().quit()


func _airjet_test() -> void:
	car.global_position = Vector3(0, 90, 300)
	car.velocity = Vector3.ZERO
	car.flying = false
	car.reset_physics_interpolation()
	for i in 3:
		await get_tree().create_timer(0.6).timeout
		print("AIRJET 下落中 t=%.1f 高度=%.1f flying=%s" % [(i + 1) * 0.6, car.global_position.y, str(car.flying)])
	car.virtual_jet = true
	for i in 3:
		await get_tree().create_timer(0.6).timeout
		print("AIRJET 点火后 t=%.1f 高度=%.1f flying=%s 速度=%.0f" % [
			(i + 1) * 0.6, car.global_position.y, str(car.flying), car.speed_kmh()])
	car.virtual_jet = false
	get_tree().quit()


func _look_test() -> void:
	await get_tree().create_timer(0.5).timeout
	car.virtual_throttle = 0.0
	var q := InputEventKey.new()
	q.physical_keycode = KEY_Q
	q.keycode = KEY_Q
	q.pressed = true
	Input.parse_input_event(q)
	var d := InputEventKey.new()
	d.physical_keycode = KEY_D
	d.keycode = KEY_D
	d.pressed = true
	Input.parse_input_event(d)
	await get_tree().create_timer(1.0).timeout
	var cam_pos0: Vector3 = cam_rig.cam.global_position
	print("LOOK 按住Q+D 1秒：转头=%.1f° 俯仰=%.1f° 车输入锁=%s" % [
		rad_to_deg(cam_rig.look_yaw), rad_to_deg(cam_rig.look_pitch), str(car.input_locked)])
	var d2 := InputEventKey.new()
	d2.physical_keycode = KEY_D
	d2.keycode = KEY_D
	d2.pressed = false
	Input.parse_input_event(d2)
	var q2 := InputEventKey.new()
	q2.physical_keycode = KEY_Q
	q2.keycode = KEY_Q
	q2.pressed = false
	Input.parse_input_event(q2)
	await get_tree().create_timer(0.2).timeout
	print("LOOK 松手后：转头=%.1f°（应保持）车输入锁=%s 相机位移=%.3fm" % [
		rad_to_deg(cam_rig.look_yaw), str(car.input_locked), cam_pos0.distance_to(cam_rig.cam.global_position)])
	var z := InputEventKey.new()
	z.physical_keycode = KEY_Z
	z.keycode = KEY_Z
	z.pressed = true
	Input.parse_input_event(z)
	await get_tree().create_timer(0.3).timeout
	print("LOOK 按Z后：转头=%.1f° 俯仰=%.1f°" % [
		rad_to_deg(cam_rig.look_yaw), rad_to_deg(cam_rig.look_pitch)])
	get_tree().quit()


func _step_test() -> void:
	# 空地上放两级台阶：0.35m（应能上）和 0.9m（应被挡）
	for spec in [[Vector3(8, 0.35, 3), Vector3(0, 0.175, -700)], [Vector3(8, 0.9, 3), Vector3(0, 0.45, -712)]]:
		var sb := StaticBody3D.new()
		sb.position = spec[1]
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = spec[0]
		cs.shape = sh
		sb.add_child(cs)
		add_child(sb)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = spec[0]
		mi.mesh = bm
		mi.position = spec[1]
		add_child(mi)
	car.global_position = Vector3(0, 1.2, -660)
	car.rotation.y = 0.0
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.5).timeout
	car.debug_step = true
	car.virtual_throttle = 0.6
	for i in 7:
		await get_tree().create_timer(0.5).timeout
		print("STEP t=%.1f y=%.2f z=%.1f 速度=%.0f" % [
			(i + 1) * 0.5, car.global_position.y, car.global_position.z, car.speed_kmh()])
	car.virtual_throttle = 0.0
	get_tree().quit()


func _entry_test() -> void:
	car.global_position = Vector3(-110, 18, -440)
	car.rotation.y = deg_to_rad(270.0)  # 朝东
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.5).timeout
	car.virtual_throttle = 0.55
	for i in 8:
		await get_tree().create_timer(0.6).timeout
		print("ENTRYDRIVE t=%.1fs 位置=(%.1f, %.2f, %.1f) 速度=%.0f" % [
			(i + 1) * 0.6, car.global_position.x, car.global_position.y, car.global_position.z, car.speed_kmh()])
	car.virtual_throttle = 0.0
	get_tree().quit()


func _ramp_test() -> void:
	car.global_position = Vector3(-180, 1.6, 152)
	car.rotation.y = 0.0
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.4).timeout
	car.virtual_throttle = 1.0
	for i in 5:
		await get_tree().create_timer(1.0).timeout
		print("RAMP t=%ds 位置=(%.1f, %.2f, %.1f) 高度=%.2f 速度=%.0f" % [
			i + 1, car.global_position.x, car.global_position.y, car.global_position.z,
			car.global_position.y, car.speed_kmh()])
	car.virtual_throttle = 0.0
	get_tree().quit()


func _probe() -> void:
	var space := get_world_3d().direct_space_state
	# 螺旋坡道：沿 r=60 每 1/8 圈向下打射线，高度应逐段上升
	for i in 9:
		var a: float = PI * 1.5 + TAU * float(i) / 8.0
		var px: float = cos(a) * 60.0
		var pz: float = -380.0 + sin(a) * 60.0
		var q := PhysicsRayQueryParameters3D.create(Vector3(px, 200.0, pz), Vector3(px, -2.0, pz))
		var hit := space.intersect_ray(q)
		print("HELIX %d/8 角度=%.0f° 高度=%s" % [i, rad_to_deg(a),
			("%.2f" % hit.position.y) if not hit.is_empty() else "无"])
	# 圆弧转弯：沿弧线取样，高度应恒为 16.8
	for i in 5:
		var th: float = PI + PI * 0.5 * float(i) / 4.0
		var ax: float = -140.0 + cos(th) * 40.0
		var az: float = -400.0 + sin(th) * 40.0
		var q3 := PhysicsRayQueryParameters3D.create(Vector3(ax, 40, az), Vector3(ax, 2, az))
		var h3 := space.intersect_ray(q3)
		print("ARC %d/4 (%.1f, %.1f) 高度=%s" % [i, ax, az,
			("%.2f" % h3.position.y) if not h3.is_empty() else "无"])
	# 支撑柱位置：沿坡道内侧打射线，命中的应是坡道面而不是柱顶
	for k in [0.2, 0.36, 0.52, 0.68, 0.84]:
		var a: float = PI * 1.5 + TAU * float(k)
		var px2: float = cos(a) * 54.0
		var pz2: float = -380.0 + sin(a) * 54.0
		var q5 := PhysicsRayQueryParameters3D.create(Vector3(px2, 200, pz2), Vector3(px2, 2, pz2))
		var h5 := space.intersect_ray(q5)
		print("COL k=%.2f 命中高度=%s" % [k, ("%.2f" % h5.position.y) if not h5.is_empty() else "无"])
	# 入口衔接：平桥末端 → 螺旋起点（x=0, z=-440），高度应连续
	for x in [-20.0, -8.0, -2.0, 0.0, 2.0, 6.0, 12.0, 20.0]:
		var q4 := PhysicsRayQueryParameters3D.create(Vector3(x, 40, -440), Vector3(x, 2, -440))
		var h4 := space.intersect_ray(q4)
		print("ENTRY x=%.0f 高度=%s" % [x, ("%.2f" % h4.position.y) if not h4.is_empty() else "无"])
	# 台面中心与边缘（台面高度应处处一致，不能有柱子冒出来）
	for pt in [Vector3(0, 200, -380), Vector3(40, 200, -380), Vector3(0, 200, -330),
			Vector3(24, 200, -380), Vector3(-24, 200, -380), Vector3(0, 200, -404)]:
		var q2 := PhysicsRayQueryParameters3D.create(pt, Vector3(pt.x, -2, pt.z))
		var h2 := space.intersect_ray(q2)
		print("PLATFORM (%d,%d) 高度=%s" % [int(pt.x), int(pt.z),
			("%.2f" % h2.position.y) if not h2.is_empty() else "无"])
	for z in [160.0, 150.0, 140.0, 130.0, 120.0, 100.0, 80.0, 72.0, 60.0, 0.0]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(-180, 40, z), Vector3(-180, -2, z))
		var hit := space.intersect_ray(q)
		print("PROBE z=%6.1f 命中=%s 高度=%s" % [z, str(not hit.is_empty()),
			("%.2f" % hit.position.y) if not hit.is_empty() else "无"])
	get_tree().quit()


func _smooth() -> void:
	var space := get_world_3d().direct_space_state
	var prev := -999.0
	var jumps := 0
	var z := 170.0
	while z > -400.0:
		var q := PhysicsRayQueryParameters3D.create(Vector3(-180, 60, z), Vector3(-180, -3, z))
		var hit := space.intersect_ray(q)
		var h: float = hit.position.y if not hit.is_empty() else -99.0
		if prev > -900.0 and absf(h - prev) > 0.12:
			print("STEP z=%.0f 高度 %.2f → %.2f 差 %.2f" % [z, prev, h, h - prev])
			jumps += 1
		prev = h
		z -= 2.0
	print("SMOOTH 桥梁中线 突变数=%d" % jumps)
	get_tree().quit()


func _bench_long() -> void:
	car.flying = true
	car.virtual_throttle = 1.0
	car.virtual_jet = true
	car.virtual_boost = true
	for block in 12:
		var n := 0
		var maxdt := 0.0
		var sum := 0.0
		var over20 := 0
		var t := 0.0
		while t < 10.0:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			n += 1
			sum += dt
			maxdt = maxf(maxdt, dt)
			if dt > 0.02:
				over20 += 1
		print("LONGBENCH %3ds FPS=%.1f 最长帧=%.1fms 超20ms帧=%d 内存=%.0fMB 节点=%d" % [
			(block + 1) * 10, n / maxf(sum, 0.001), maxdt * 1000.0, over20,
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			get_tree().get_node_count()])
	get_tree().quit()


func _bench() -> void:
	if "--fly" in OS.get_cmdline_user_args():
		car.flying = true
		car.virtual_jet = true
		car.virtual_throttle = 1.0
		car.virtual_boost = true
		car.global_position = Vector3(0, 55, 40)
		car.velocity = Vector3.ZERO
	var n := 0
	var maxdt := 0.0
	var sum := 0.0
	var over16 := 0
	var over20 := 0
	var over25 := 0
	var t := 0.0
	var worst_at := 0.0
	var dts: Array = []
	while t < 8.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		n += 1
		sum += dt
		dts.append(dt)
		if dt > maxdt:
			maxdt = dt
			worst_at = t
		if dt > 0.0168:
			over16 += 1
		if dt > 0.020:
			over20 += 1
		if dt > 0.025:
			over25 += 1
	dts.sort()
	var hist := {"<15": 0, "15-16": 0, "16-17": 0, "17-20": 0, "20-25": 0, "25-33": 0, ">33": 0}
	for d in dts:
		var ms: float = d * 1000.0
		if ms < 15.0: hist["<15"] += 1
		elif ms < 16.0: hist["15-16"] += 1
		elif ms < 17.0: hist["16-17"] += 1
		elif ms < 20.0: hist["17-20"] += 1
		elif ms < 25.0: hist["20-25"] += 1
		elif ms < 33.0: hist["25-33"] += 1
		else: hist[">33"] += 1
	print("HIST %s p50=%.1f p99=%.1f" % [str(hist),
		dts[int(dts.size() * 0.5)] * 1000.0, dts[int(dts.size() * 0.99)] * 1000.0])
	print("BENCH 脚本=%.2fms 物理=%.2fms" % [
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	print("BENCH 视口=%s 窗口=%s 缩放=%.1f" % [
		str(get_viewport().get_visible_rect().size), str(DisplayServer.window_get_size()),
		get_window().content_scale_factor])
	print("BENCH 平均FPS=%.1f 帧数=%d 最长帧=%.1fms@%.1fs 超16.7ms=%d 超20ms=%d 超25ms=%d drawcall=%d" % [
		n / maxf(sum, 0.001), n, maxdt * 1000.0, worst_at, over16, over20, over25,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()


func _cathedral_info() -> void:
	await get_tree().process_frame
	for nm in ["NotreDame", "WTC", "OrientalPearl"]:
		var ln: Node3D = get_node_or_null("City/" + nm)
		if ln == null:
			continue
		var ab := AABB()
		var first2 := true
		for mi in ln.find_children("*", "MeshInstance3D", true, false):
			var bx: AABB = mi.global_transform * mi.get_aabb()
			if first2:
				ab = bx
				first2 = false
			else:
				ab = ab.merge(bx)
		print("AABB %s 尺寸=%.0f x %.0f x %.0f 底部y=%.1f 顶部y=%.1f 中心=(%.0f,%.0f)" % [
			nm, ab.size.x, ab.size.y, ab.size.z, ab.position.y, ab.position.y + ab.size.y,
			ab.position.x + ab.size.x * 0.5, ab.position.z + ab.size.z * 0.5])
	var cd: Node3D = get_node_or_null("City/NotreDame")
	if cd == null:
		print("CATH 没找到节点")
		get_tree().quit()
		return
	var aabb := AABB()
	var first := true
	for mi in cd.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mi.global_transform * mi.get_aabb()
		if first:
			aabb = box
			first = false
		else:
			aabb = aabb.merge(box)
	print("CATH 世界包围盒 位置=%.1f,%.1f,%.1f  尺寸=%.1f x %.1f x %.1f" % [
		aabb.position.x, aabb.position.y, aabb.position.z,
		aabb.size.x, aabb.size.y, aabb.size.z])
	get_tree().quit()


func _test_pivot() -> void:
	car.global_position = Vector3(0, 1.2, 250)
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.4).timeout
	var y0: float = car.global_rotation.y
	var p0: Vector3 = car.global_position
	car.virtual_steer = 1.0
	await get_tree().create_timer(1.0).timeout
	var dy := rad_to_deg(car.global_rotation.y - y0)
	car.virtual_steer = 0.0
	await get_tree().create_timer(0.4).timeout
	print("TEST 原地掉头 1秒转了 %.0f° 位移=%.2fm 速度=%.0fkm/h" % [
		dy, p0.distance_to(car.global_position), car.speed_kmh()])
	get_tree().quit()


func _test_wall() -> void:
	car.global_position = Vector3(0, 1.2, 60)
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.5).timeout
	car.virtual_throttle = 1.0
	var p0: Vector3 = car.global_position
	await get_tree().create_timer(3.0).timeout
	var p1: Vector3 = car.global_position
	await get_tree().create_timer(1.5).timeout
	var p2: Vector3 = car.global_position
	print("TEST 撞墙 前3秒位移=%.1fm 之后1.5秒位移=%.2fm 显示速度=%.0fkm/h 真实速度=%.0fkm/h" % [
		p0.distance_to(p1), p1.distance_to(p2),
		car.speed_kmh(), Vector2(car.velocity.x, car.velocity.z).length() * 3.6])
	car.virtual_throttle = 0.0
	get_tree().quit()


func _test_tower() -> void:
	car.global_position = Vector3(7, 96, 7)
	car.velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	await get_tree().create_timer(4.0).timeout
	print("TEST 塔顶降落 y=%.2f 在地面=%s" % [car.global_position.y, str(car.is_on_floor())])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/16_tower.png")
	get_tree().quit()


## 悬停模式自检：升到 60m 打开悬停，看高度是否锁住、耗能是否极低；再按空格看能否立刻转成喷气上升
func _hover_test() -> void:
	car.global_position = Vector3(0, 60, 40)
	car.velocity = Vector3.ZERO
	car.flying = true
	car.energy = 100.0
	car.reset_physics_interpolation()
	await get_tree().create_timer(0.4).timeout
	var y0 := car.global_position.y
	car.toggle_hover()
	var e0: float = car.energy
	print("HOVER 开启 hovering=%s 高度=%.2f 能量=%.1f" % [str(car.hovering), y0, e0])
	for i in 16:
		await get_tree().create_timer(0.5).timeout
		if i == 3:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/22_hover_on.png")
		print("HOVER t=%.1f y=%.2f 能量=%.1f x=%.2f z=%.2f v=%.0fkm/h" % [
			(i + 1) * 0.5, car.global_position.y, car.energy,
			car.global_position.x, car.global_position.z, car.speed_kmh()])
	print("HOVER 8 秒耗能=%.2f（每秒 %.2f）高度漂移=%.2f" % [
		e0 - car.energy, (e0 - car.energy) / 8.0, car.global_position.y - y0])
	# 按空格应该立刻退出悬停并转为喷气上升
	car.virtual_jet = true
	await get_tree().create_timer(1.2).timeout
	print("HOVER 按空格后 hovering=%s y=%.2f 上升=%s" % [
		str(car.hovering), car.global_position.y, str(car.velocity.y > 0.0)])
	car.virtual_jet = false
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/21_hover.png")
	get_tree().quit()


## 开过「繁华世界」凯旋门：直着踩油门 8 秒，看车有没有被门墩挡下（z 应该一路降到 80 以下）
func _gate_test() -> void:
	# 默认从出生点直着开过去；--from=x,z,deg 可换成任意起点/朝向（测横路上的车流）
	car.global_position = Vector3(0, 1.2, 140)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--from="):
			var v := a.substr(7).split(",")
			if v.size() >= 3:
				car.global_position = Vector3(float(v[0]), 1.2, float(v[1]))
				car.rotation.y = deg_to_rad(float(v[2]))
	car.velocity = Vector3.ZERO
	car.reset_physics_interpolation()
	car.virtual_throttle = 1.0
	for i in 16:
		await get_tree().create_timer(0.5).timeout
		print("DRIVE t=%.1f z=%.1f x=%.2f v=%.0fkm/h" % [
			i * 0.5, car.global_position.z, car.global_position.x, car.speed_kmh()])
	car.virtual_throttle = 0.0
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/20_gate.png")
	get_tree().quit()


func _maybe_screenshot() -> void:
	var shots: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shots.append(a.substr(7))
	if shots.is_empty():
		return
	for a in OS.get_cmdline_user_args():
		if a == "--fly":
			car.flying = true
			car.virtual_jet = true
			car.virtual_boost = true
			car.virtual_throttle = 1.0
			car.global_position = Vector3(0, 55, 40)
			car.velocity.y = 0.0
			car.reset_physics_interpolation()
		if a == "--fp":
			cam_rig.first_person = true
		if a == "--turn":
			car.rotate_y(deg_to_rad(35.0))
		if a.begins_with("--at="):
			var v := a.substr(5).split(",")
			if v.size() >= 2:
				var px := float(v[0])
				var py := 1.5
				var pz := float(v[1])
				if v.size() >= 3:
					py = float(v[1])
					pz = float(v[2])
				car.global_position = Vector3(px, py, pz)
				car.reset_physics_interpolation()
		if a.begins_with("--yaw="):
			car.rotation.y = deg_to_rad(float(a.substr(6)))
	await get_tree().create_timer(1.2).timeout
	print("SHOTPOS 车=(%.2f, %.2f, %.2f)" % [car.global_position.x, car.global_position.y, car.global_position.z])
	if cam_rig != null and cam_rig.cam != null:
		print("CAMFWD=%s CAMPOS=%s" % [str(-cam_rig.cam.global_transform.basis.z), str(cam_rig.cam.global_position)])
	for i in shots.size():
		if i > 0:
			car.global_position += Vector3(0, 0, 0)
			await get_tree().create_timer(0.8).timeout
		await RenderingServer.frame_post_draw
		print("FPS=%d 总节点=%d" % [Engine.get_frames_per_second(), get_tree().get_node_count()])
		var img := get_viewport().get_texture().get_image()
		img.save_png(shots[i])
		print("SHOT_SAVED ", shots[i])
	get_tree().quit()
