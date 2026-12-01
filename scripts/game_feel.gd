extends Node
## 镜头手感：垂直方向和朝向的轻平滑、随速度拉开视野、加速/落地的轻微抖动，以及速度线。
## 不改相机的水平跟随，避免车相对画面往前窜。

var polish: Node
var rig: Node3D
var cam: Camera3D
var lines: Control
var smooth_basis: Basis
var smooth_y := 0.0
var fov := 66.0
var have := false
var shake := 0.0
var shake_t := 0.0
var was_flying := false
var was_boost := false
var line_amt := 0.0


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SpeedLines"
	layer.layer = 0
	add_child(layer)
	lines = SpeedLines.new()
	lines.host = self
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lines)
	var main := get_parent().get_parent()
	rig = main.get_node_or_null("CameraRig")
	if rig:
		cam = rig.get("cam")


func _process(delta: float) -> void:
	if cam == null and rig:
		cam = rig.get("cam")
	var enabled: bool = polish != null and bool(polish.call("wants_feel"))
	if not enabled or cam == null or rig == null or rig.car == null:
		if lines:
			lines.visible = false
		return
	lines.visible = true
	var car: Node3D = rig.car
	var ratio := clampf(absf(car.speed) / 62.0, 0.0, 1.0)
	var close := "--closecam" in OS.get_cmdline_user_args()
	var target := 64.0 + ratio * 20.0 + (5.0 if car.boosting else 0.0)
	if rig.first_person:
		target = 72.0 + ratio * 14.0 + (4.0 if car.boosting else 0.0)
	elif close:
		target = 46.0 + ratio * 6.0
	fov = lerpf(fov, target, 1.0 - exp(-3.4 * delta))

	var locked_pos := cam.global_position
	var locked_basis := cam.global_transform.basis
	if not have or not locked_basis.is_finite():
		smooth_basis = locked_basis
		smooth_y = locked_pos.y
		have = true
	var look_k := 1.0 - exp(-10.0 * delta)
	var y_k := 1.0 - exp(-8.0 * delta)
	smooth_basis = smooth_basis.slerp(locked_basis, look_k)
	smooth_y = lerpf(smooth_y, locked_pos.y, y_k)

	var flying: bool = car.flying
	var boosting: bool = car.boosting
	if was_flying and not flying:
		shake = maxf(shake, 0.02)
	if boosting and not was_boost:
		shake = maxf(shake, 0.011)
	was_flying = flying
	was_boost = boosting
	shake = move_toward(shake, 0.0, delta * 0.04)
	shake_t += delta
	var amp := shake
	if boosting and not get_tree().paused:
		amp = maxf(amp, 0.0032)
	var rumble := Basis.from_euler(Vector3(
		cos(shake_t * 37.0) * amp * 0.7,
		0.0,
		sin(shake_t * 43.0) * amp))
	var pos := locked_pos
	pos.y = smooth_y
	cam.global_transform = Transform3D(smooth_basis * rumble, pos)
	cam.fov = fov

	var kmh: float = car.speed_kmh()
	var want := clampf((kmh - 34.0) / 130.0, 0.0, 1.0)
	if boosting:
		want = clampf(want + 0.16, 0.0, 1.0)
	var menu: Node = polish.get_node_or_null("GameMenu") if polish else null
	if menu and bool(menu.get("visible")) and str(menu.get("screen")) != "playing":
		want = 0.0
	line_amt = lerpf(line_amt, want, 1.0 - exp(-4.0 * delta))
	lines.queue_redraw()


class SpeedLines extends Control:
	var host

	func _draw() -> void:
		if host == null:
			return
		var amt: float = host.line_amt
		if amt < 0.03:
			return
		var center := size * 0.5
		var reach := minf(size.x, size.y) * 0.62
		for i in 22:
			var ang: float = float(i) / 22.0 * TAU + float(host.shake_t) * 0.35
			var dir := Vector2(cos(ang), sin(ang))
			var jitter := 0.65 + 0.35 * absf(sin(float(i) * 12.7 + host.shake_t))
			var inner := lerpf(reach * 0.38, reach * 0.22, amt)
			var outer := inner + reach * 0.46 * amt * jitter
			var alpha := 0.08 + 0.34 * amt * jitter
			draw_line(center + dir * inner, center + dir * outer,
				Color(0.08, 0.14, 0.22, alpha * 0.45), 2.4)
			draw_line(center + dir * inner, center + dir * outer,
				Color(0.92, 0.97, 1.0, alpha), lerpf(1.1, 2.0, amt))
