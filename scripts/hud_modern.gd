extends CanvasLayer
## 时速表、能量、高度、计时分段、光环方向和小地图。文字都是中文。

var polish: Node
var font: Font
var board: Control
var panel_style: StyleBoxFlat
var bar_bg: StyleBoxFlat
var bar_fill: StyleBoxFlat
var splits: Array = []
var seen_i := 0
var demo := false


func _ready() -> void:
	layer = 5
	font = _font()
	panel_style = _box(Color(0.04, 0.07, 0.12, 0.62), 16, Color(1, 1, 1, 0.16))
	bar_bg = _box(Color(1, 1, 1, 0.12), 8, Color(1, 1, 1, 0.0))
	bar_fill = _box(Color(0.42, 0.84, 1.0), 8, Color(1, 1, 1, 0.0))
	board = Board.new()
	board.set_anchors_preset(Control.PRESET_FULL_RECT)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	_retire_legacy()
	if "--clean" in OS.get_cmdline_user_args() or "--closecam" in OS.get_cmdline_user_args():
		visible = false


func _font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"WenQuanYi Micro Hei", "Noto Sans CJK SC", "Source Han Sans SC",
		"PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "SimHei",
		"Droid Sans Fallback"])
	f.allow_system_fallback = true
	return f


func _box(color: Color, radius: int, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_border_width_all(1 if border.a > 0.0 else 0)
	s.border_color = border
	return s


func _retire_legacy() -> void:
	var hud := get_parent().get_parent().get_node_or_null("HUD")
	if hud == null:
		return
	for c in hud.get_children():
		if c == hud.get("stats") or c == hud.get("quality_label"):
			continue
		if c.get_script() != null:
			continue
		c.visible = false
	var trial := get_node_or_null("/root/Main/TimeTrial")
	if trial and trial.get("title_l"):
		trial.title_l.visible = false
		trial.time_l.visible = false


func refresh_mute() -> void:
	if board:
		board.queue_redraw()


func seed_demo() -> void:
	demo = true
	seen_i = 3
	splits = [
		{"name": "凯旋门", "t": 6.21, "dt": 6.21},
		{"name": "市中心", "t": 14.82, "dt": 8.61},
		{"name": "高架", "t": 27.40, "dt": 12.58},
	]


func _process(_delta: float) -> void:
	if "--clean" in OS.get_cmdline_user_args() or "--closecam" in OS.get_cmdline_user_args():
		visible = false
		return
	var menu := polish.get_node_or_null("GameMenu") if polish else null
	var menu_up := false
	if menu and menu.visible:
		var screen := str(menu.get("screen"))
		menu_up = screen != "playing" and screen != "hidden"
	visible = not menu_up
	if not visible:
		return
	if not demo:
		_poll_splits()
	board.queue_redraw()


func _poll_splits() -> void:
	var trial := get_node_or_null("/root/Main/TimeTrial")
	if trial == null:
		return
	var phase := int(trial.phase)
	if phase == 0 or phase == 1:
		if seen_i != 0 or not splits.is_empty():
			splits.clear()
			seen_i = 0
		return
	if phase != 2:
		return
	var nxt := int(trial.next_i)
	while seen_i < nxt and seen_i < trial.course.size():
		var spec: Dictionary = trial.course[seen_i]
		var t := float(trial.elapsed)
		var prev := 0.0 if splits.is_empty() else float(splits[-1]["t"])
		splits.append({"name": str(spec["name"]), "t": t, "dt": maxf(0.0, t - prev)})
		seen_i += 1


func paint(c: Control) -> void:
	var car := get_tree().get_first_node_in_group("player_car")
	if car == null:
		return
	_paint_energy(c, car)
	_paint_trial(c, car)
	_paint_dial(c, car)
	_paint_map(c, car)
	_paint_hint(c)
	if polish and polish.muted:
		_text(c, Vector2(c.size.x * 0.5 - 70, 18), "已静音", HORIZONTAL_ALIGNMENT_CENTER, 140, 18, Color(1, 0.82, 0.45))


func _paint_energy(c: Control, car: Node) -> void:
	var rect := Rect2(24, 20, 360, 108)
	panel_style.draw(c.get_canvas_item(), rect)
	_text(c, Vector2(40, 32), "喷气能量", HORIZONTAL_ALIGNMENT_LEFT, 180, 18, Color(0.86, 0.94, 1))
	var ratio := clampf(float(car.energy) / maxf(float(car.energy_max), 1.0), 0.0, 1.0)
	_text(c, Vector2(230, 32), "%d%%" % int(ratio * 100.0), HORIZONTAL_ALIGNMENT_RIGHT, 130, 18, Color(0.7, 0.88, 1))
	var bar := Rect2(40, 64, 312, 16)
	bar_bg.draw(c.get_canvas_item(), bar)
	bar_fill.bg_color = Color(0.42, 0.84, 1.0) if ratio > 0.25 else Color(1.0, 0.48, 0.28)
	if ratio > 0.01:
		bar_fill.draw(c.get_canvas_item(), Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)))
	var alt := "贴地行驶"
	if car.hovering:
		alt = "悬停  %d 米" % int(car.global_position.y)
	elif car.flying:
		alt = "高度  %d 米" % int(car.global_position.y)
	_text(c, Vector2(40, 88), alt, HORIZONTAL_ALIGNMENT_LEFT, 320, 18, Color(0.95, 0.97, 1))


func _paint_trial(c: Control, car: Node) -> void:
	var trial := get_node_or_null("/root/Main/TimeTrial")
	if trial == null:
		return
	var phase := int(trial.phase)
	var y := 140.0
	var title := "空中计时赛"
	var sub := "按 M 开始"
	if phase == 0:
		sub = "最佳  %s" % _fmt(float(trial.best))
	elif phase == 1:
		title = "准备出发"
		sub = "穿过金色光环"
	elif phase == 2 and int(trial.next_i) < trial.course.size():
		var spec: Dictionary = trial.course[int(trial.next_i)]
		title = "光环 %d / %d  %s" % [int(trial.next_i) + 1, trial.course.size(), spec["name"]]
		sub = "%s    最佳 %s" % [_fmt(float(trial.elapsed)), _fmt(float(trial.best))]
	elif phase == 3:
		title = "完成"
		sub = "%s    最佳 %s" % [_fmt(float(trial.elapsed)), _fmt(float(trial.best))]
	else:
		sub = "%s    最佳 %s" % [_fmt(float(trial.elapsed)), _fmt(float(trial.best))]
	_text(c, Vector2(28, y), title, HORIZONTAL_ALIGNMENT_LEFT, 520, 22, Color(1, 0.95, 0.82))
	_text(c, Vector2(28, y + 28), sub, HORIZONTAL_ALIGNMENT_LEFT, 520, 20, Color(0.9, 0.95, 1))
	if phase == 1 or phase == 2:
		_paint_arrow(c, car, trial, y)
	var row_y := y + 64.0
	var show := splits.slice(maxi(splits.size() - 4, 0), splits.size())
	for item in show:
		var line := "%s   %s   +%s" % [item["name"], _fmt(float(item["t"])), _fmt_delta(float(item["dt"]))]
		_text(c, Vector2(28, row_y), line, HORIZONTAL_ALIGNMENT_LEFT, 460, 16, Color(0.78, 0.9, 0.84))
		row_y += 22.0


func _paint_arrow(c: Control, car: Node, trial: Node, y: float) -> void:
	if int(trial.next_i) >= trial.course.size():
		return
	var spec: Dictionary = trial.course[int(trial.next_i)]
	var target: Vector3 = spec["pos"]
	var dist: float = car.global_position.distance_to(target)
	var cam := _camera()
	var ang := 0.0
	if cam:
		var flat := Vector2(target.x - car.global_position.x, target.z - car.global_position.z)
		var right := Vector2(cam.global_transform.basis.x.x, cam.global_transform.basis.x.z)
		var fwd := Vector2(-cam.global_transform.basis.z.x, -cam.global_transform.basis.z.z)
		ang = atan2(flat.dot(right), flat.dot(fwd))
	var center := Vector2(430, y + 36)
	c.draw_arc(center, 22, 0, TAU, 32, Color(1, 1, 1, 0.35), 2.0)
	var dir := Vector2(sin(ang), -cos(ang))
	_tri(c, center, dir, 16.0, 7.0, Color(1.0, 0.84, 0.4))
	_text(c, Vector2(458, y + 24), "%d 米" % int(dist), HORIZONTAL_ALIGNMENT_LEFT, 120, 16, Color(1, 0.9, 0.7))


func _paint_dial(c: Control, car: Node) -> void:
	var mobile := OS.has_feature("mobile")
	var center := Vector2(c.size.x - 168, c.size.y - 156)
	if mobile:
		center = Vector2(c.size.x * 0.5, c.size.y - 150)
	var radius := 112.0
	c.draw_circle(center, radius + 8.0, Color(0.03, 0.05, 0.09, 0.62))
	c.draw_arc(center, radius, deg_to_rad(140), deg_to_rad(400), 48, Color(1, 1, 1, 0.28), 8.0)
	var kmh: float = car.speed_kmh()
	var hot := clampf((kmh - 240.0) / 120.0, 0.0, 1.0)
	if hot > 0.0:
		var hot_from := deg_to_rad(140.0 + 260.0 * 240.0 / 360.0)
		c.draw_arc(center, radius, hot_from, deg_to_rad(400), 24, Color(1.0, 0.45, 0.32, 0.9), 8.0)
	var shown := clampf(kmh / 360.0, 0.0, 1.0)
	c.draw_arc(center, radius, deg_to_rad(140), deg_to_rad(140.0 + 260.0 * shown), 40,
		Color(0.45, 0.86, 1.0), 8.0)
	for step in 7:
		var t := float(step) / 6.0
		var ang := deg_to_rad(140.0 + 260.0 * t)
		var dir := Vector2(cos(ang), sin(ang))
		c.draw_line(center + dir * (radius - 16.0), center + dir * (radius - 4.0), Color(1, 1, 1, 0.75), 2.0)
		var label := str(step * 60)
		var lp := center + dir * (radius - 34.0)
		_text(c, lp + Vector2(-18, -8), label, HORIZONTAL_ALIGNMENT_CENTER, 36, 13, Color(0.8, 0.9, 1))
	var needle_ang := deg_to_rad(140.0 + 260.0 * shown)
	var ndir := Vector2(cos(needle_ang), sin(needle_ang))
	c.draw_line(center - ndir * 16.0, center + ndir * (radius - 22.0), Color(1, 0.95, 0.9), 4.0)
	c.draw_circle(center, 8.0, Color(0.55, 0.88, 1))
	_text(c, center + Vector2(-70, -18), "%d" % int(kmh), HORIZONTAL_ALIGNMENT_CENTER, 140, 42, Color.WHITE)
	_text(c, center + Vector2(-70, 26), "千米/时", HORIZONTAL_ALIGNMENT_CENTER, 140, 16, Color(0.75, 0.88, 1))


func _paint_map(c: Control, car: Node) -> void:
	var origin := Vector2(c.size.x - 196, 22)
	var rect := Rect2(origin, Vector2(172, 172))
	panel_style.draw(c.get_canvas_item(), rect)
	var trial := get_node_or_null("/root/Main/TimeTrial")
	if trial == null:
		return
	var phase := int(trial.phase)
	for i in trial.course.size():
		var spec: Dictionary = trial.course[i]
		var p := _map_point(spec["pos"], rect)
		if p.distance_to(rect.get_center()) > 74.0:
			continue
		var col := Color(0.45, 0.75, 0.9, 0.7)
		if phase != 0 and i < int(trial.next_i):
			col = Color(0.45, 0.95, 0.62, 0.9)
		elif phase != 0 and i == int(trial.next_i):
			col = Color(1.0, 0.82, 0.35, 1.0)
		c.draw_circle(p, 4.5 if i == int(trial.next_i) else 3.0, col)
	var cp := _map_point(car.global_position, rect)
	cp = rect.get_center() + (cp - rect.get_center()).limit_length(74.0)
	c.draw_circle(cp, 5.0, Color.WHITE)
	if phase == 1 or phase == 2:
		if int(trial.next_i) < trial.course.size():
			var spec: Dictionary = trial.course[int(trial.next_i)]
			var aim := _map_point(spec["pos"], rect) - cp
			if aim.length() > 2.0:
				_tri(c, cp, aim.normalized(), 14.0, 5.0, Color(1, 0.86, 0.45, 0.95))
	_text(c, origin + Vector2(8, 148), "地图", HORIZONTAL_ALIGNMENT_LEFT, 80, 14, Color(0.8, 0.9, 1, 0.8))


func _paint_hint(c: Control) -> void:
	_text(c, Vector2(24, c.size.y - 36),
		"WASD 开车 · 空格喷气 · Shift 加速 · F 悬停 · C 视角 · M 计时赛 · N 静音 · Esc 暂停",
		HORIZONTAL_ALIGNMENT_LEFT, 1100, 16, Color(1, 1, 1, 0.82))


func _map_point(world: Vector3, rect: Rect2) -> Vector2:
	var nx := (world.x - 20.0) / 1200.0
	var nz := (world.z - 90.0) / 1200.0
	return rect.get_center() + Vector2(nx, -nz) * rect.size * 0.92


func _camera() -> Camera3D:
	var rig := get_node_or_null("/root/Main/CameraRig")
	if rig == null:
		return null
	return rig.get("cam")


func _tri(c: Control, center: Vector2, dir: Vector2, length: float, width: float, color: Color) -> void:
	var n := Vector2(-dir.y, dir.x)
	var tip := center + dir * length
	var a := center - dir * length * 0.45 + n * width
	var b := center - dir * length * 0.45 - n * width
	c.draw_colored_polygon(PackedVector2Array([tip, a, b]), color)


func _text(c: Control, pos: Vector2, text: String, align: HorizontalAlignment, width: float, size: int, color: Color) -> void:
	var shadow := Color(0, 0, 0, 0.65)
	for o in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
		c.draw_string(font, pos + o, text, align, width, size, shadow)
	c.draw_string(font, pos, text, align, width, size, color)


func _fmt_delta(t: float) -> String:
	if t < 60.0:
		return "%05.2f" % t
	return _fmt(t)


func _fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.--"
	var m := int(t / 60.0)
	var s := t - float(m) * 60.0
	return "%02d:%05.2f" % [m, s]


class Board extends Control:
	func _draw() -> void:
		var hud = get_parent()
		if hud and hud.has_method("paint"):
			hud.paint(self)
