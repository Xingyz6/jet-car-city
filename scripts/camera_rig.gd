extends Node3D
## 第三人称追尾 / 第一人称车内，按 C 或手机按钮切换。

const FP_OFFSET := Vector3(0, 1.58, -1.30)  # 挡风玻璃外、引擎盖上方

var car: Node3D
var cam: Camera3D
var first_person := false

# 相机自己的环绕角与拉近距离，都单独平滑：
# 直接用车头朝向做机位，转向瞬间机位会绕到车侧，相机追不上，观感就是"车往前窜"
var cam_yaw := 0.0
var clip := 99.0
var inited := false

# 自由视角：按住 Q，用 WASD 让相机在原地转头（位置不动，只改朝向）；Z 回正
var look_yaw := 0.0
var look_pitch := 0.0
var free_look := false


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.06
	cam.far = 2400.0
	add_child(cam)


func toggle_view() -> void:
	first_person = not first_person


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_C:
			toggle_view()
		elif event.physical_keycode == KEY_Z:
			reset_view()


func reset_view() -> void:
	look_yaw = 0.0
	look_pitch = 0.0


func _process(delta: float) -> void:
	if car == null or cam == null:
		return

	var sp: float = car.speed
	var ratio := clampf(absf(sp) / 62.0, 0.0, 1.0)
	# 必须用插值后的变换：车身按渲染插值平滑绘制，相机若读原始物理坐标
	# （60Hz 跳变）就会和车身错拍，车一动画面就相对振动
	var it: Transform3D = car.get_global_transform_interpolated()
	var car_pos := it.origin
	var car_yaw := it.basis.get_euler().y

	if not inited:
		cam_yaw = car_yaw
		inited = true

	# 自由视角：按住 Q 时 WASD 归相机（同时锁住车的输入），松开后视角保持不变
	free_look = Input.is_physical_key_pressed(KEY_Q)
	car.set("input_locked", free_look)
	if free_look:
		var turn := 0.0
		var tilt := 0.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			turn -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			turn += 1.0
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			tilt += 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			tilt -= 1.0
		# 相机原地转头：D 往右看（负角），W 抬头
		look_yaw = wrapf(look_yaw - turn * deg_to_rad(105.0) * delta, -PI, PI)
		look_pitch = clampf(look_pitch + tilt * deg_to_rad(65.0) * delta, -0.85, 0.85)

	if first_person:
		cam.global_position = car_pos + it.basis * FP_OFFSET
		var e := it.basis.get_euler()
		cam.global_rotation = Vector3(e.x, e.y, e.z)
		cam.fov = lerpf(cam.fov, 74.0 + ratio * 10.0, clampf(delta * 6.0, 0.0, 1.0))
		return

	# 环绕角平滑跟随车头（相机的机位始终在车尾后方，不再绕车转）
	cam_yaw = lerp_angle(cam_yaw, car_yaw, 1.0 - exp(-7.0 * delta))
	var rot := Basis(Vector3.UP, cam_yaw)

	# --closecam 只给截图用：贴到车身旁边，正常游玩距离不变
	var close := "--closecam" in OS.get_cmdline_user_args()
	var aerial := "--aerial" in OS.get_cmdline_user_args()
	# 后侧 3/4：能看到轮毂、进气口、尾灯和座舱，而不是只看见车顶
	var dist := 9.0 + ratio * 1.1
	var height := 3.7 + ratio * 0.25
	var side := 0.0
	if close:
		dist = 4.6 + ratio * 0.15
		height = 1.55 + ratio * 0.08
		side = 2.5
	elif aerial:
		dist = 26.0
		height = 38.0
		side = 10.0
	var pivot := car_pos + Vector3(0, 0.7 if close else 1.6, 0)
	var want := car_pos + rot * Vector3(side, height, dist)
	want.y = maxf(want.y, 2.2)

	# 防穿墙：先算理想拉近距离，再"拉近快、放开慢"，
	# 避免射线扫过楼边时相机被猛地拽一下
	var target_clip := pivot.distance_to(want)
	if not aerial:
		var space := car.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(pivot, want)
		q.exclude = [car.get_rid()]
		var hit := space.intersect_ray(q)
		if hit:
			target_clip = maxf(pivot.distance_to(hit.position) - 0.45, 2.0)

	if not is_finite(clip) or clip > 50.0:
		clip = target_clip  # 首帧直接就位，避免开局相机从 27m 外飞过来
	var rate := 12.0 if target_clip < clip else 3.0
	clip = move_toward(clip, target_clip, rate * delta)

	var dir := (want - pivot).normalized()
	# 位置锁定（不做二次 lerp）：车与相机刚性绑定，
	# 只让环绕角和拉近距离平滑，这样车永远不会"相对相机往前窜"
	cam.global_position = pivot + dir * clip

	var look := car_pos + Vector3(0, 0.82 if close else 1.5, 0)
	if aerial:
		look = car_pos + rot * Vector3(0, -18.0, -70.0)
	elif not close:
		look += rot * Vector3(0, 0, -6)
	if cam.global_position.distance_to(look) > 0.2:
		cam.look_at(look, Vector3.UP)
	# 在 look_at 之后叠加转头偏移：相机位置不变，只改动朝向
	if absf(look_yaw) > 0.0001:
		cam.rotate_object_local(Vector3.UP, look_yaw)
	if absf(look_pitch) > 0.0001:
		cam.rotate_object_local(Vector3.RIGHT, look_pitch)
	var fov_target := (46.0 if close else 68.0) + ratio * (4.0 if close else 14.0)
	cam.fov = lerpf(cam.fov, fov_target, clampf(delta * 3.0, 0.0, 1.0))
