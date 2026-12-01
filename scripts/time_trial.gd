extends Node
## 空中计时赛：按顺序穿过城市和地标之间的光环，本地保存最佳成绩。
## 自由驾驶不受影响；按 M 从凯旋门南侧发车。

const SAVE_PATH := "user://time_trial.cfg"
const START := Vector3(0, 1.5, 188)

enum Phase { IDLE, COUNTDOWN, RUN, FINISHED }

var car: Node3D
var phase := Phase.IDLE
var next_i := 0
var elapsed := 0.0
var countdown := 0.0
var best := -1.0
var course: Array = []
var rings: Array[Node3D] = []
var mats := {}
var beacon: MeshInstance3D
var hud_root: Control
var title_l: Label
var time_l: Label
var big_l: Label
var font: Font


func _ready() -> void:
	add_to_group("time_trial")
	best = _load_best()
	_build_course()
	_build_rings()
	_build_hud()


func attach_car(c: Node3D) -> void:
	car = c


func _build_course() -> void:
	# pos, 飞行方向, 环半径。顺序就是比赛顺序。
	course = [
		{"name": "凯旋门", "pos": Vector3(0, 10, 112), "dir": Vector3(0, 0, -1), "r": 8.0},
		{"name": "市中心", "pos": Vector3(0, 26, -10), "dir": Vector3(0, 0, -1), "r": 8.0},
		{"name": "高架", "pos": Vector3(-180, 24, 20), "dir": Vector3(0, 0, -1), "r": 7.0},
		{"name": "螺旋", "pos": Vector3(0, 78, -330), "dir": Vector3(0, 0.15, -1).normalized(), "r": 9.0},
		{"name": "观景台", "pos": Vector3(0, 162, -380), "dir": Vector3(1, 0, 0), "r": 12.0},
		{"name": "双塔之间", "pos": Vector3(-200, 170, 260), "dir": Vector3(0, 0, 1), "r": 10.0},
		{"name": "明珠", "pos": Vector3(100, 72, 285), "dir": Vector3(0, 0, 1), "r": 8.0},
		{"name": "圣母院", "pos": Vector3(200, 30, 155), "dir": Vector3(0, 0, 1), "r": 9.0},
		{"name": "出海", "pos": Vector3(40, 18, 430), "dir": Vector3(0, 0, 1), "r": 10.0},
		{"name": "外海回环", "pos": Vector3(240, 48, 560), "dir": Vector3(-1, 0, 0), "r": 11.0},
		{"name": "返航", "pos": Vector3(0, 80, 280), "dir": Vector3(0, 0, -1), "r": 10.0},
		{"name": "终点", "pos": Vector3(0, 16, 40), "dir": Vector3(0, 0, -1), "r": 8.0},
	]


func _build_rings() -> void:
	mats["idle"] = _ring_mat(Color(0.35, 0.85, 1.0), 1.6, 0.55)
	mats["next"] = _ring_mat(Color(1.0, 0.82, 0.35), 4.5, 0.95)
	mats["done"] = _ring_mat(Color(0.45, 0.95, 0.55), 1.8, 0.4)
	for i in course.size():
		var spec: Dictionary = course[i]
		var root := Node3D.new()
		root.name = "Ring%d" % (i + 1)
		root.position = spec["pos"]
		var mesh := TorusMesh.new()
		var hole: float = spec["r"]
		mesh.inner_radius = hole - 0.32
		mesh.outer_radius = hole + 0.32
		mesh.rings = 28
		mesh.ring_segments = 8
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mats["idle"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.basis = _align_y(spec["dir"])
		root.add_child(mi)
		var tag := Label3D.new()
		tag.text = "%d  %s" % [i + 1, spec["name"]]
		tag.font = _font()
		tag.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		tag.font_size = 48
		tag.pixel_size = 0.012
		tag.position = Vector3(0, hole + 1.4, 0)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = Color(1, 1, 1, 0.92)
		tag.outline_size = 8
		root.add_child(tag)
		add_child(root)
		rings.append(root)
	var beam := CylinderMesh.new()
	beam.top_radius = 0.18
	beam.bottom_radius = 0.35
	beam.height = 70.0
	beacon = MeshInstance3D.new()
	beacon.mesh = beam
	beacon.material_override = _ring_mat(Color(1.0, 0.86, 0.4), 2.2, 0.35)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.visible = false
	add_child(beacon)
	_refresh_rings()


func _ring_mat(color: Color, energy: float, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	return m


func _align_y(dir: Vector3) -> Basis:
	# TorusMesh 的孔沿本地 Y。把 Y 轴转到飞行方向。
	var y := dir.normalized()
	var up := Vector3.UP
	if absf(y.dot(up)) > 0.92:
		up = Vector3.FORWARD
	var x := up.cross(y).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


func _build_hud() -> void:
	font = _font()
	var layer := CanvasLayer.new()
	layer.name = "TrialHUD"
	layer.layer = 2
	add_child(layer)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud_root)

	# 放在能量条下面，避免挡住凯旋门题字
	title_l = _label(16, Color(0.9, 0.96, 1.0))
	title_l.position = Vector2(30, 118)
	title_l.size = Vector2(520, 28)
	hud_root.add_child(title_l)

	time_l = _label(22, Color(1, 0.95, 0.75))
	time_l.position = Vector2(30, 144)
	time_l.size = Vector2(520, 32)
	hud_root.add_child(time_l)

	big_l = _label(64, Color(1, 1, 1))
	big_l.set_anchors_preset(Control.PRESET_CENTER)
	big_l.offset_left = -360
	big_l.offset_top = -50
	big_l.offset_right = 360
	big_l.offset_bottom = 50
	big_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_l.visible = false
	hud_root.add_child(big_l)
	if "--clean" in OS.get_cmdline_user_args():
		hud_root.visible = false
	_refresh_hud()


func _label(size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "Heiti SC",
		"Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Source Han Sans SC"])
	f.allow_system_fallback = true
	return f


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_M:
			request_start()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_BACKSPACE and phase != Phase.IDLE:
			abort()
			get_viewport().set_input_as_handled()


func request_start() -> void:
	# 触屏按钮和 M 都走这里。比赛中再按一次等于重开。
	_begin()


func consume_reset() -> bool:
	# 比赛进行中 R 回到发车点重开，自由驾驶时仍是原来的回起点。
	if phase == Phase.IDLE:
		return false
	_begin()
	return true


func abort() -> void:
	phase = Phase.IDLE
	next_i = 0
	elapsed = 0.0
	if car:
		car.control_frozen = false
	_refresh_rings()
	_refresh_hud()


func _begin() -> void:
	if car == null:
		return
	phase = Phase.COUNTDOWN
	next_i = 0
	elapsed = 0.0
	countdown = 3.0
	car.control_frozen = true
	car.global_position = START
	car.rotation = Vector3.ZERO
	car.velocity = Vector3.ZERO
	car.speed = 0.0
	car.flying = false
	car.hovering = false
	car.reset_physics_interpolation()
	_refresh_rings()
	_refresh_hud()


func _process(delta: float) -> void:
	if phase == Phase.COUNTDOWN:
		countdown -= delta
		if car:
			car.global_position = START
			car.velocity = Vector3.ZERO
			car.speed = 0.0
		var n := int(ceil(countdown))
		big_l.visible = true
		big_l.text = "出发" if n <= 0 else str(n)
		if countdown <= 0.0:
			phase = Phase.RUN
			elapsed = 0.0
			if car:
				car.control_frozen = false
			big_l.text = "出发"
			countdown = -0.6
		_refresh_hud()
		return
	if phase == Phase.RUN:
		elapsed += delta
		if countdown > -1.0:
			countdown -= delta
			big_l.visible = countdown > -0.8
		else:
			big_l.visible = false
		_try_pass()
		_refresh_hud()
	elif phase == Phase.FINISHED:
		countdown -= delta
		if countdown < -2.5:
			big_l.visible = false
	_pulse(delta)


func _pulse(_delta: float) -> void:
	if next_i < 0 or next_i >= rings.size():
		beacon.visible = false
		return
	var ring := rings[next_i]
	var s := 1.0 + sin(Time.get_ticks_msec() * 0.006) * 0.06
	ring.scale = Vector3(s, s, s)
	var hole: float = course[next_i]["r"]
	beacon.visible = phase == Phase.RUN or phase == Phase.COUNTDOWN
	beacon.global_position = ring.global_position + Vector3(0, 36.0 + hole * 0.1, 0)


func _try_pass() -> void:
	if car == null or next_i >= course.size():
		return
	var spec: Dictionary = course[next_i]
	var dir: Vector3 = spec["dir"]
	var rel: Vector3 = car.global_position - spec["pos"]
	var along := rel.dot(dir)
	var lateral := (rel - dir * along).length()
	if absf(along) < 4.0 and lateral < float(spec["r"]) * 0.92:
		next_i += 1
		_ping()
		if next_i >= course.size():
			_finish()
		else:
			_refresh_rings()


func _finish() -> void:
	phase = Phase.FINISHED
	countdown = 0.0
	if car:
		car.control_frozen = false
	var is_best := best < 0.0 or elapsed < best
	if is_best:
		best = elapsed
		_save_best(best)
	big_l.visible = true
	big_l.text = "新纪录  %s" % _fmt(elapsed) if is_best else "完成  %s" % _fmt(elapsed)
	_refresh_rings()
	_refresh_hud()
	print("TRIAL finish=%.3f best=%.3f" % [elapsed, best])


func _ping() -> void:
	if car == null or not ("sfx" in car):
		return
	var p = car.sfx
	if p == null:
		return
	p.stream = load("res://assets/audio/takeoff.wav")
	p.pitch_scale = 1.35
	p.volume_db = -10.0
	p.play()


func _refresh_rings() -> void:
	for i in rings.size():
		var mi := rings[i].get_child(0) as MeshInstance3D
		if i < next_i:
			mi.material_override = mats["done"]
		elif i == next_i and phase != Phase.IDLE:
			mi.material_override = mats["next"]
		else:
			mi.material_override = mats["idle"]
		if i != next_i:
			rings[i].scale = Vector3.ONE


func _refresh_hud() -> void:
	if title_l == null:
		return
	var total := course.size()
	if phase == Phase.IDLE:
		title_l.text = "空中计时赛  ·  M 开始  ·  12 个光环"
		time_l.text = "最佳  %s" % _fmt(best)
	elif phase == Phase.COUNTDOWN:
		title_l.text = "准备  ·  穿过金色光环"
		time_l.text = "最佳  %s" % _fmt(best)
	elif phase == Phase.RUN:
		var name: String = course[next_i]["name"] if next_i < total else ""
		title_l.text = "光环 %d / %d   %s" % [mini(next_i + 1, total), total, name]
		time_l.text = "%s    最佳 %s" % [_fmt(elapsed), _fmt(best)]
	else:
		title_l.text = "完成  ·  M 再来一局  ·  Backspace 退出"
		time_l.text = "%s    最佳 %s" % [_fmt(elapsed), _fmt(best)]


func _fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.--"
	var m := int(t / 60.0)
	var s := t - float(m) * 60.0
	return "%02d:%05.2f" % [m, s]


func _load_best() -> float:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return -1.0
	return float(cf.get_value("skyline", "best", -1.0))


func _save_best(t: float) -> void:
	var cf := ConfigFile.new()
	cf.load(SAVE_PATH)
	cf.set_value("skyline", "best", t)
	cf.save(SAVE_PATH)


func self_test() -> void:
	if car == null:
		print("TRIAL FAIL no car")
		return
	phase = Phase.RUN
	next_i = 0
	elapsed = 12.34
	car.control_frozen = false
	for i in course.size():
		car.global_position = course[i]["pos"]
		_try_pass()
		if next_i != i + 1:
			print("TRIAL FAIL ring %d next=%d" % [i + 1, next_i])
			return
	var ok := phase == Phase.FINISHED and best > 0.0 and FileAccess.file_exists(SAVE_PATH)
	print("TRIAL PASS rings=%d best=%.3f saved=%s" % [course.size(), best, str(ok)])
	# 自检用的成绩不要留在玩家存档里
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
