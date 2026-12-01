extends CharacterBody3D
## 街机手感：地面开车 + 按住空格喷气悬浮飞行。

const CAR_SCENE := preload("res://assets/car.glb")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")

# --- 地面 ---
const STEP_HEIGHT := 1.35  # 能自动蹬上去的最大台阶高度（够上世贸广场 1.2m 的基座）
var debug_step := false
@export var max_speed := 38.0
@export var reverse_speed := 14.0
@export var accel := 24.0
@export var brake_power := 34.0
@export var coast_drag := 9.0
@export var turn_rate := 100.0
@export var pivot_rate := 70.0   # 原地掉头角速度（度/秒）
# --- 飞行 ---
@export var boost_speed := 62.0
@export var air_accel := 22.0
@export var climb_rate := 14.5
@export var lift_accel := 42.0
@export var hover_fall := 13.0
@export var max_altitude := 470.0
@export var energy_max := 100.0
@export var energy_drain := 15.0
@export var energy_regen := 34.0
@export var energy_regen_air := 16.0
# --- 悬停模式（F）---
@export var energy_drain_hover := 0.6   # 悬停每秒耗能（喷气是 15/s，悬停约 1/25，满能可悬停约 2.8 分钟）
@export var hover_hold_gain := 2.4      # 高度保持的收敛力度
@export var hover_hold_max := 9.0       # 高度修正的最大垂直速度
@export var hover_speed := 20.0         # 悬停时的水平速度上限（慢慢飘）
# --- 额外加速 ---
@export var boost_mult := 1.65
@export var boost_air_mult := 1.45
@export var boost_accel_mult := 1.8
@export var boost_drain := 11.0
# --- 通用 ---
@export var gravity := 32.0

var speed := 0.0
var flying := false
var hovering := false
var hover_alt := 0.0
var energy := 100.0
var takeoff_grace := 0.0
var started := false

# 触屏输入（由 HUD 写入）
var virtual_throttle := 0.0
var virtual_steer := 0.0
var virtual_jet := false
var virtual_boost := false
var boosting := false
var touch_reset := false

var model: Node3D
var wheels: Array[Node3D] = []
var jets: Array[Node3D] = []
var flames: Array[Node3D] = []
var bank := 0.0
var pitch := 0.0

var engine_snd: AudioStreamPlayer
var jet_snd: AudioStreamPlayer
var wind_snd: AudioStreamPlayer
var sfx: AudioStreamPlayer
var jet_gain := 0.0
var aud_tick := 0
const TAKE_SND := preload("res://assets/audio/takeoff.wav")
const LAND_SND := preload("res://assets/audio/land.wav")

var control_frozen := false
var body_mat: StandardMaterial3D
var variant := 0
const BODY_COLORS: Array[Color] = [
	Color(0.44, 0.72, 0.92),
	Color(0.93, 0.36, 0.28),
	Color(0.95, 0.93, 0.88),
	Color(0.22, 0.62, 0.48),
]
const VARIANT_NAMES: PackedStringArray = ["天蓝", "珊瑚", "珍珠白", "薄荷"]
var headlights: Array[SpotLight3D] = []
var jet_fx: Array[GPUParticles3D] = []
var dust_fx: Array[GPUParticles3D] = []
var spark_fx: GPUParticles3D
var trail: MeshInstance3D
var trail_mesh: ImmediateMesh
var trail_pts: Array[Vector3] = []
var underglow: OmniLight3D


func _ready() -> void:
	energy = energy_max
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.6
	up_direction = Vector3.UP

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.86, 1.5, 4.1)
	col.shape = shape
	col.position = Vector3(0, 0.8, 0)
	add_child(col)

	add_to_group("player_car")
	model = CAR_SCENE.instantiate()
	add_child(model)
	_upgrade_materials()
	_add_body_detail()
	_add_outline(model)
	_setup_audio()

	_make_flames()
	for n in model.find_children("*", "", true, false):
		var nm := String(n.name)
		if nm.begins_with("wheel_"):
			wheels.append(n)
		elif nm.begins_with("jet_core_"):
			jets.append(n)
	_make_fx()


func _setup_audio() -> void:
	engine_snd = _loop_player("res://assets/audio/engine.wav", -40.0)
	jet_snd = _loop_player("res://assets/audio/jet.wav", -60.0)
	wind_snd = _loop_player("res://assets/audio/wind.wav", -60.0)
	sfx = AudioStreamPlayer.new()
	sfx.volume_db = -5.0
	add_child(sfx)



func _loop_player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s = load(path)
	if s is AudioStreamWAV and s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		# 导入器没设循环时兜底（PCM 下才可靠）
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		var bytes_per_frame: int = 2 if s.format == AudioStreamWAV.FORMAT_16_BITS else 4
		if s.stereo:
			bytes_per_frame *= 2
		s.loop_end = int(s.data.size() / bytes_per_frame)
	p.stream = s
	p.volume_db = db
	add_child(p)
	p.play()
	return p


func _make_flames() -> void:
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color("ffc46b")
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color.a = 0.85
	for sx in [-0.62, 0.62]:
		for sz in [-1.28, 1.28]:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.09
			cm.bottom_radius = 0.26
			cm.height = 0.8
			cm.radial_segments = 10
			mi.mesh = cm
			mi.material_override = fmat
			mi.position = Vector3(sx, -0.26, sz)
			mi.rotation.x = deg_to_rad(180.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			model.add_child(mi)
			flames.append(mi)


func _outline_material_name(mi: MeshInstance3D) -> String:
	var mat: Material = mi.get_active_material(0)
	if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mat = mi.mesh.surface_get_material(0)
	return String(mat.resource_name).to_lower() if mat != null else ""


func _add_outline(root: Node) -> void:
	# 细一点的描边。玻璃和灯条不套壳，否则座舱和灯带会被黑边糊成一块。
	var om := ShaderMaterial.new()
	om.shader = OUTLINE_SHADER
	om.set_shader_parameter("outline_width", 0.01)
	om.set_shader_parameter("outline_color", Color(0.04, 0.05, 0.08, 1.0))
	var targets: Array[MeshInstance3D] = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		targets.append(n)
	for mi in targets:
		var nm := _outline_material_name(mi)
		if nm.contains("glass") or nm.contains("light") or nm.contains("tail") or nm.contains("flame") or nm.contains("amber") or nm.contains("underglow"):
			continue
		var dup := MeshInstance3D.new()
		dup.mesh = mi.mesh
		dup.material_override = om
		dup.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(dup)


## 按住 Q 调视角时，WASD 归相机用，不再驱动车
var input_locked := false


func _input_fwd() -> float:
	if control_frozen:
		return 0.0
	if input_locked:
		return clampf(virtual_throttle, -1.0, 1.0)
	var v := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v -= 1.0
	return clampf(v + virtual_throttle, -1.0, 1.0)


func _input_steer() -> float:
	if control_frozen:
		return 0.0
	if input_locked:
		return clampf(virtual_steer, -1.0, 1.0)
	var v := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v += 1.0
	return clampf(v + virtual_steer, -1.0, 1.0)


func _input_jet() -> bool:
	if control_frozen:
		return false
	return Input.is_physical_key_pressed(KEY_SPACE) or virtual_jet


## 按 F 切换悬停：锁定当前高度、垂直速度归零、耗电极低，仍可用 WASD 慢慢飘
func toggle_hover() -> void:
	if hovering:
		hovering = false
		return
	if is_on_floor() or energy < 5.0:
		return
	hovering = true
	flying = true
	hover_alt = global_position.y
	velocity.y = maxf(velocity.y, 0.0)
	takeoff_grace = 0.45
	if sfx:
		sfx.stream = TAKE_SND
		sfx.play()


func _input_boost() -> bool:
	if control_frozen:
		return false
	return (Input.is_physical_key_pressed(KEY_SHIFT)
		or Input.is_physical_key_pressed(KEY_ALT)
		or virtual_boost)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_V:
			cycle_color()
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	var fwd := _input_fwd()
	var steer := _input_steer()
	var jet := _input_jet()
	var grounded := is_on_floor()
	takeoff_grace = maxf(0.0, takeoff_grace - delta)

	if touch_reset:
		touch_reset = false
		_respawn()

	# 掉进水里
	if global_position.y < -3.0:
		_respawn()
		return

	# 起飞 / 降落：空中也允许点火（从楼上掉下来、跳桥时可以直接拉起来）
	if not flying and jet and energy > 6.0:
		flying = true
		velocity.y = 9.0
		takeoff_grace = 0.45
		sfx.stream = TAKE_SND
		sfx.play()
	if hovering and jet:
		hovering = false      # 按住空格即退出悬停、转为正常喷气
	if flying and grounded and takeoff_grace <= 0.0 and not jet:
		flying = false
		hovering = false
		velocity.y = 0.0
		sfx.stream = LAND_SND
		sfx.play()

	boosting = _input_boost() and energy > 0.5

	if hovering:
		_hover_step(delta, fwd, steer)
	elif flying:
		_air_step(delta, fwd, steer, jet)
	else:
		_ground_step(delta, fwd, steer, grounded)

	_animate(delta, steer, jet)

	var pre_vel := velocity
	move_and_slide()

	# 自动上台阶：矮于 STEP_HEIGHT 的坎直接蹬上去，不用撞墙停下
	# 用移动前的速度判断方向——撞墙后 velocity 会被滑移削成 0，拿它判断永远进不来
	if not flying and grounded:
		_try_step(delta, pre_vel)

	# 用实际速度反推 speed：撞墙被挡住时速度立刻归零，不会凭空上涨
	var fwd_axis := -global_transform.basis.z
	var real_speed := velocity.dot(fwd_axis)
	if absf(real_speed) < absf(speed):
		speed = real_speed

	# 回能：地面快，空中滑翔时也能慢慢回（喷气时不回）
	if not flying and not boosting:
		energy = minf(energy_max, energy + energy_regen * delta)
	elif flying and not jet and not boosting and not hovering:
		energy = minf(energy_max, energy + energy_regen_air * delta)


## 矮台阶自动登高：先确认正前方地面上方是空的（不是墙），
## 再在上方找台阶面；落在 STEP_HEIGHT 以内就抬上去。
func _try_step(delta: float, pre_vel: Vector3) -> void:
	var horiz := Vector3(pre_vel.x, 0.0, pre_vel.z)
	if horiz.length() < 1.2:
		return
	var dir := horiz.normalized()
	var space := get_world_3d().direct_space_state
	var feet := global_position
	# 探测点放在车头前方（车长约 4 米，原点在中间）
	var front := feet + dir * 2.2
	# 车头前方 STEP_HEIGHT 高度处若被挡住 → 是墙，不是能跨的坎
	var probe_a := front + Vector3.UP * (STEP_HEIGHT + 0.1)
	var qa := PhysicsRayQueryParameters3D.create(probe_a, probe_a + dir * 0.8)
	qa.exclude = [get_rid()]
	if not space.intersect_ray(qa).is_empty():
		return
	# 从上方往下找台阶面
	var probe_b := front + dir * 0.8 + Vector3.UP * (STEP_HEIGHT + 0.1)
	var qb := PhysicsRayQueryParameters3D.create(probe_b, probe_b - Vector3.UP * (STEP_HEIGHT + 0.35))
	qb.exclude = [get_rid()]
	var hit := space.intersect_ray(qb)
	if hit.is_empty():
		return
	if (hit.normal as Vector3).y < 0.7:
		return
	var top: float = (hit.position as Vector3).y
	var rise := top - feet.y
	if debug_step:
		print("STEPDBG 候选 rise=%.2f top=%.2f feet=%.2f" % [rise, top, feet.y])
	# 0.12 以下算平地起伏（车体原点本身比地面低 0.05），超过 STEP_HEIGHT 是墙
	if rise <= 0.12 or rise > STEP_HEIGHT:
		return
	global_position.y = top + 0.02
	velocity.y = maxf(velocity.y, 0.0)
	reset_physics_interpolation()


func _ground_step(delta: float, fwd: float, steer: float, grounded: bool) -> void:
	var top_speed := max_speed
	var acc := accel
	if boosting and fwd > 0.05:
		top_speed = max_speed * boost_mult
		acc = accel * boost_accel_mult
		energy = maxf(0.0, energy - boost_drain * delta)

	if fwd > 0.05:
		speed = move_toward(speed, top_speed, acc * fwd * delta)
	elif fwd < -0.05:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, brake_power * delta)
		else:
			speed = move_toward(speed, -reverse_speed, accel * 0.7 * delta)
	else:
		speed = move_toward(speed, 0.0, coast_drag * delta)

	if absf(speed) > 1.0:
		# 行驶中：转向随速度更顺，倒车时反向
		var grip := clampf(absf(speed) / 12.0, 0.45, 1.0)
		rotate_y(-steer * deg_to_rad(turn_rate) * delta * grip * signf(speed))
	elif absf(steer) > 0.05:
		# 几乎静止：原地掉头
		rotate_y(-steer * deg_to_rad(pivot_rate) * delta)

	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed

	if grounded and velocity.y <= 0.0:
		velocity.y = -2.0
	else:
		velocity.y -= gravity * delta


## 悬停：垂直方向锁高度，水平方向照常可以慢慢飘；耗电极低
func _hover_step(delta: float, fwd: float, steer: float) -> void:
	energy = maxf(0.0, energy - energy_drain_hover * delta)
	if energy <= 0.0:
		hovering = false
		return
	var err := hover_alt - global_position.y
	var target_v := clampf(err * hover_hold_gain, -hover_hold_max, hover_hold_max)
	velocity.y = move_toward(velocity.y, target_v, lift_accel * 0.9 * delta)
	_air_horiz(delta, fwd, steer, hover_speed, air_accel * 0.65)


func _air_step(delta: float, fwd: float, steer: float, jet: bool) -> void:
	var target_v := 0.0
	if jet and energy > 0.0:
		energy = maxf(0.0, energy - energy_drain * delta)
		target_v = climb_rate
	else:
		target_v = -hover_fall
	if global_position.y > max_altitude:
		target_v = -8.0
	velocity.y = move_toward(velocity.y, target_v, lift_accel * delta)

	_air_horiz(delta, fwd, steer, boost_speed, air_accel)


## 空中的水平运动（飞行和悬停共用）
func _air_horiz(delta: float, fwd: float, steer: float, base_top: float,
		base_acc: float) -> void:
	var air_top := base_top
	var air_acc := base_acc
	if boosting and fwd > 0.05:
		air_top = base_top * boost_air_mult
		air_acc = base_acc * boost_accel_mult
		energy = maxf(0.0, energy - boost_drain * 0.75 * delta)

	if fwd > 0.05:
		speed = move_toward(speed, air_top, air_acc * delta)
	elif fwd < -0.05:
		speed = move_toward(speed, 0.0, brake_power * 0.6 * delta)
	else:
		# 没踩油门就保持惯性，只受极轻微空气阻力（不会自己往前窜）
		speed = move_toward(speed, 0.0, 1.5 * delta)

	if absf(speed) > 1.0:
		rotate_y(-steer * deg_to_rad(turn_rate * 0.8) * delta)
	elif absf(steer) > 0.05:
		rotate_y(-steer * deg_to_rad(pivot_rate * 0.8) * delta)

	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed


func _animate(delta: float, steer: float, jet: bool) -> void:
	var wheel_radius := 0.44
	for w in wheels:
		w.rotate_x(speed / wheel_radius * delta)

	var target_bank := -steer * 0.22 * clampf(absf(speed) / 25.0, 0.0, 1.0)
	if flying:
		target_bank = -steer * 0.28
	bank = lerpf(bank, target_bank, clampf(delta * 6.0, 0.0, 1.0))

	var target_pitch := deg_to_rad(-4.0) if flying and jet else 0.0
	if hovering:
		target_pitch = 0.0
	elif flying and not jet:
		target_pitch = deg_to_rad(3.0)
	pitch = lerpf(pitch, target_pitch, clampf(delta * 5.0, 0.0, 1.0))

	if model:
		model.rotation.z = bank
		model.rotation.x = pitch

	# 喷口辉光
	var want := 1.0
	if flying and jet:
		want = 1.0 + sin(Time.get_ticks_msec() * 0.03) * 0.25
	elif hovering:
		want = 0.5 + sin(Time.get_ticks_msec() * 0.012) * 0.06
	else:
		want = 0.05
	for j in jets:
		j.scale = j.scale.lerp(Vector3(want, want, want), clampf(delta * 12.0, 0.0, 1.0))

	var burn := (flying and jet and energy > 0.0) or hovering
	for p in jet_fx:
		p.emitting = burn
	var dusty := (not flying) and absf(speed) > 8.0
	for p in dust_fx:
		p.emitting = dusty
	if spark_fx:
		spark_fx.emitting = boosting and absf(speed) > 12.0
	if underglow:
		underglow.light_energy = 1.8 if burn else 0.0
	_update_trail(burn or absf(speed) > 18.0)
	for fl in flames:
		fl.visible = burn
		if burn:
			var ln := 0.75 + randf() * 0.35
			var wide := 0.15
			if hovering and not jet:
				ln = 0.3 + randf() * 0.12     # 悬停：只留一小簇托举火苗
				wide = 0.06
			elif boosting:
				ln *= 1.8
				wide = 0.45
			fl.scale = Vector3(1.0 + wide, ln, 1.0 + wide)

	# 声音：每 4 帧更新一次，音高量化，避免每帧改参造成"卡拉"声
	var jet_target := 0.0
	if flying and jet and energy > 0.0:
		jet_target = 1.0
	elif hovering:
		jet_target = 0.45
	jet_gain = move_toward(jet_gain, jet_target, delta * 6.0)
	aud_tick += 1
	if aud_tick % 4 == 0:
		var ratio := clampf(absf(speed) / 62.0, 0.0, 1.0)
		if engine_snd:
			var e_db := lerpf(-20.0, -6.0, ratio) - (4.0 if flying else 0.0)
			if absf(e_db - engine_snd.volume_db) > 0.4:
				engine_snd.volume_db = e_db
			var e_p := snappedf(0.78 + ratio * 0.75, 0.02)
			if absf(e_p - engine_snd.pitch_scale) > 0.019:
				engine_snd.pitch_scale = e_p
		if wind_snd:
			var w_db := lerpf(-50.0, -20.0, ratio)
			if absf(w_db - wind_snd.volume_db) > 0.4:
				wind_snd.volume_db = w_db
		if jet_snd:
			var j_db := linear_to_db(maxf(jet_gain, 0.0005)) - 19.0
			if absf(j_db - jet_snd.volume_db) > 0.6:
				jet_snd.volume_db = j_db
			var j_p := 0.96 + jet_gain * 0.08 + (0.14 if boosting else 0.0)
			if absf(j_p - jet_snd.pitch_scale) > 0.02:
				jet_snd.pitch_scale = j_p


func _respawn() -> void:
	global_position = Vector3(0, 1.5, 300)
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	speed = 0.0
	flying = false
	hovering = false
	energy = energy_max
	trail_pts.clear()
	control_frozen = false


func speed_kmh() -> float:
	return absf(speed) * 3.6


func set_light_style(tod_id: int, shadows: bool) -> void:
	var energy_l: float = [0.55, 2.4, 7.5][clampi(tod_id, 0, 2)]
	var fog_e: float = [0.2, 1.6, 2.4][clampi(tod_id, 0, 2)]
	for i in headlights.size():
		var L := headlights[i]
		L.light_energy = energy_l
		L.light_volumetric_fog_energy = fog_e
		# 只给一盏灯开阴影，夜晚最高画质才值得这笔开销
		L.shadow_enabled = shadows and i == 0


func cycle_color() -> void:
	variant = (variant + 1) % BODY_COLORS.size()
	if body_mat:
		body_mat.albedo_color = BODY_COLORS[variant]
	print("CAR color=%s" % VARIANT_NAMES[variant])


func _is_outline(mi: MeshInstance3D) -> bool:
	var ov := mi.material_override
	return ov is ShaderMaterial and (ov as ShaderMaterial).shader == OUTLINE_SHADER


func _upgrade_materials() -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		if _is_outline(mi) or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src = mi.get_surface_override_material(s)
			if src == null:
				src = mi.mesh.surface_get_material(s)
			if not (src is StandardMaterial3D):
				continue
			var sm := src as StandardMaterial3D
			var nm := String(sm.resource_name).to_lower()
			var dup := sm.duplicate() as StandardMaterial3D
			var role := ""
			if sm.emission_enabled or nm.contains("light") or nm.contains("tail") or nm.contains("flame"):
				role = "emit"
			elif nm.contains("glass") or nm.contains("win") or (sm.roughness < 0.2 and sm.albedo_color.b > 0.55):
				role = "glass"
			elif nm.contains("jet") or sm.metallic > 0.45:
				role = "metal"
			elif nm.contains("body") or _looks_like_body(sm):
				role = "body"
			if role == "":
				continue
			if role == "body":
				# 所有车身零件共用一份材质，V 才能把整辆车一起换色
				if body_mat == null:
					dup.albedo_color = BODY_COLORS[variant]
					dup.metallic = 0.72
					dup.roughness = 0.28
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.85
					dup.clearcoat_roughness = 0.08
					body_mat = dup
				dup = body_mat
			elif role == "glass":
				dup.roughness = 0.04
				dup.metallic = 0.12
			elif role == "metal":
				dup.metallic = 0.92
				dup.roughness = 0.2
			else:
				dup.emission_enabled = true
				dup.emission_energy_multiplier = maxf(dup.emission_energy_multiplier, 1.0) * 3.5
			mi.set_surface_override_material(s, dup)


func _looks_like_body(sm: StandardMaterial3D) -> bool:
	if sm.emission_enabled or sm.metallic > 0.4 or sm.roughness < 0.2:
		return false
	var c := sm.albedo_color
	return c.b > c.r + 0.12 and c.g > 0.5 and c.r > 0.2 and c.r < 0.75


func _paint() -> Material:
	if body_mat:
		return body_mat
	var m := StandardMaterial3D.new()
	m.albedo_color = BODY_COLORS[variant]
	m.metallic = 0.42
	m.roughness = 0.28
	m.clearcoat_enabled = true
	m.clearcoat = 0.8
	m.clearcoat_roughness = 0.1
	body_mat = m
	return m


func _add_body_detail() -> void:
	# 导入后节点名可能带后缀（spoiler_Mesh）
	if model.find_child("spoiler*", true, false) != null:
		return
	var paint := _paint()
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.12, 0.13, 0.14)
	dark.roughness = 0.45
	dark.metallic = 0.3
	# 尾翼：第三人称从车尾最容易看到
	var wing := MeshInstance3D.new()
	wing.name = "spoiler"
	var wm := BoxMesh.new()
	wm.size = Vector3(1.55, 0.055, 0.32)
	wing.mesh = wm
	wing.position = Vector3(0, 1.48, 1.78)
	wing.material_override = paint
	model.add_child(wing)
	for sx in [-0.48, 0.48]:
		var strut := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.06, 0.32, 0.08)
		strut.mesh = sm
		strut.position = Vector3(sx, 1.30, 1.78)
		strut.material_override = dark
		model.add_child(strut)
	for sx in [-0.98, 0.98]:
		var mirror := MeshInstance3D.new()
		var mm := BoxMesh.new()
		mm.size = Vector3(0.16, 0.1, 0.22)
		mirror.mesh = mm
		mirror.position = Vector3(sx, 1.12, -0.35)
		mirror.material_override = dark
		model.add_child(mirror)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.75, 0.76, 0.8)
	metal.metallic = 0.9
	metal.roughness = 0.18
	for sx in [-0.62, 0.62]:
		for sz in [-1.28, 1.28]:
			var nozzle := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.2
			cm.bottom_radius = 0.3
			cm.height = 0.16
			cm.radial_segments = 12
			nozzle.mesh = cm
			nozzle.position = Vector3(sx, 0.16, sz)
			nozzle.material_override = metal
			model.add_child(nozzle)


func _make_fx() -> void:
	for sx in [-0.62, 0.62]:
		var spot := SpotLight3D.new()
		spot.position = Vector3(sx, 0.92, -1.95)
		spot.rotation_degrees = Vector3(-8, 0, 0)
		spot.light_color = Color(1.0, 0.95, 0.82)
		spot.light_energy = 0.6
		spot.spot_range = 42.0
		spot.spot_angle = 26.0
		spot.spot_attenuation = 0.7
		spot.shadow_enabled = false
		spot.light_volumetric_fog_energy = 0.3
		model.add_child(spot)
		headlights.append(spot)
	underglow = OmniLight3D.new()
	underglow.position = Vector3(0, 0.15, 0)
	underglow.light_color = Color(1.0, 0.55, 0.2)
	underglow.light_energy = 0.0
	underglow.omni_range = 6.0
	underglow.shadow_enabled = false
	underglow.light_volumetric_fog_energy = 1.2
	model.add_child(underglow)
	for sx in [-0.62, 0.62]:
		for sz in [-1.28, 1.28]:
			var gp := _particles(28, 0.28, Color(1.0, 0.62, 0.22), Vector3(0, -1, 0), 8.0, 0.12)
			gp.position = Vector3(sx, 0.02, sz)
			gp.emitting = false
			model.add_child(gp)
			jet_fx.append(gp)
	for w in wheels:
		var nm := String(w.name).to_upper()
		if not ("BL" in nm or "BR" in nm):
			continue
		var dust := _particles(18, 0.45, Color(0.78, 0.72, 0.62, 0.45), Vector3(0, 0.35, 1), 3.5, 0.35)
		dust.position = Vector3(0, -0.15, 0.2)
		dust.emitting = false
		w.add_child(dust)
		dust_fx.append(dust)
	if dust_fx.is_empty():
		for sx in [-0.7, 0.7]:
			var dust := _particles(18, 0.45, Color(0.78, 0.72, 0.62, 0.45), Vector3(0, 0.35, 1), 3.5, 0.35)
			dust.position = Vector3(sx, 0.15, 1.35)
			dust.emitting = false
			model.add_child(dust)
			dust_fx.append(dust)
	spark_fx = _particles(22, 0.18, Color(1.0, 0.9, 0.55), Vector3(0, 0.2, 1), 9.0, 0.05)
	spark_fx.position = Vector3(0, 0.4, 1.6)
	spark_fx.emitting = false
	model.add_child(spark_fx)
	trail = MeshInstance3D.new()
	trail.top_level = true
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail_mesh = ImmediateMesh.new()
	trail.mesh = trail_mesh
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.vertex_color_use_as_albedo = true
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	tm.emission_enabled = true
	tm.emission = Color(0.55, 0.85, 1.0)
	tm.emission_energy_multiplier = 2.2
	trail.material_override = tm
	add_child(trail)


func _particles(amount: int, life: float, color: Color, direction: Vector3, speed_m: float, scale_m: float) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.amount = amount
	gp.lifetime = life
	gp.explosiveness = 0.0
	gp.local_coords = true
	gp.visibility_aabb = AABB(Vector3(-6, -6, -6), Vector3(12, 12, 12))
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ppm := ParticleProcessMaterial.new()
	ppm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ppm.emission_sphere_radius = 0.12
	ppm.direction = direction
	ppm.spread = 16.0
	ppm.initial_velocity_min = speed_m * 0.6
	ppm.initial_velocity_max = speed_m
	ppm.gravity = Vector3(0, -1.2, 0)
	ppm.scale_min = scale_m * 0.6
	ppm.scale_max = scale_m
	ppm.color = color
	var grad := Gradient.new()
	grad.set_color(0, color)
	grad.set_color(1, Color(color.r, color.g, color.b, 0.0))
	grad.add_point(0.45, Color(color.r, color.g * 0.7, color.b * 0.4, color.a * 0.6))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	ppm.color_ramp = gt
	gp.process_material = ppm
	var sm := SphereMesh.new()
	sm.radius = 0.18
	sm.height = 0.36
	sm.radial_segments = 6
	sm.rings = 3
	gp.draw_pass_1 = sm
	return gp


func _update_trail(active: bool) -> void:
	if trail_mesh == null:
		return
	var origin := global_position + Vector3(0, 0.45, 0)
	if active:
		if trail_pts.is_empty() or trail_pts[trail_pts.size() - 1].distance_to(origin) > 0.55:
			trail_pts.append(origin)
		if trail_pts.size() > 26:
			trail_pts.remove_at(0)
	elif not trail_pts.is_empty():
		trail_pts.remove_at(0)
	trail.global_transform = Transform3D.IDENTITY
	trail_mesh.clear_surfaces()
	if trail_pts.size() < 2:
		return
	var side := global_transform.basis.x.normalized()
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in trail_pts.size() - 1:
		var t0 := float(i) / float(trail_pts.size() - 1)
		var t1 := float(i + 1) / float(trail_pts.size() - 1)
		var w0 := lerpf(0.05, 0.55, t0)
		var w1 := lerpf(0.05, 0.55, t1)
		var a := trail_pts[i] - side * w0
		var b := trail_pts[i] + side * w0
		var c := trail_pts[i + 1] + side * w1
		var d := trail_pts[i + 1] - side * w1
		var c0 := Color(0.45, 0.85, 1.0, t0 * 0.55)
		var c1 := Color(1.0, 0.7, 0.35, t1 * 0.7)
		trail_mesh.surface_set_color(c0)
		trail_mesh.surface_add_vertex(a)
		trail_mesh.surface_set_color(c0)
		trail_mesh.surface_add_vertex(b)
		trail_mesh.surface_set_color(c1)
		trail_mesh.surface_add_vertex(c)
		trail_mesh.surface_set_color(c0)
		trail_mesh.surface_add_vertex(a)
		trail_mesh.surface_set_color(c1)
		trail_mesh.surface_add_vertex(c)
		trail_mesh.surface_set_color(c1)
		trail_mesh.surface_add_vertex(d)
	trail_mesh.surface_end()

