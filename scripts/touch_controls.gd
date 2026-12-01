extends Control
## iPhone / iPad 触屏：左半屏虚拟摇杆，右下喷气与视角按钮。

const MAX_DRAG := 78.0

var car: Node3D
var cam_rig: Node3D

var move_touch := -1
var jet_touch := -1
var boost_touch := -1
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO
var jet_glow := 0.0


func _ready() -> void:
	set_process(true)


func _jet_rect() -> Rect2:
	return Rect2(size.x - 190, size.y - 200, 150, 150)


func _view_rect() -> Rect2:
	return Rect2(size.x - 330, size.y - 130, 110, 110)


func _boost_rect() -> Rect2:
	return Rect2(size.x - 360, size.y - 260, 120, 120)


func _trial_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 70, 18, 140, 52)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if _jet_rect().has_point(p) and jet_touch == -1:
				jet_touch = event.index
				if car:
					car.virtual_jet = true
			elif _boost_rect().has_point(p) and boost_touch == -1:
				boost_touch = event.index
				if car:
					car.virtual_boost = true
			elif _view_rect().has_point(p):
				if cam_rig:
					cam_rig.toggle_view()
			elif _trial_rect().has_point(p):
				get_tree().call_group("time_trial", "request_start")
			elif p.x < size.x * 0.5 and move_touch == -1:
				move_touch = event.index
				joy_origin = p
				joy_vec = Vector2.ZERO
		else:
			if event.index == jet_touch:
				jet_touch = -1
				if car:
					car.virtual_jet = false
			if event.index == boost_touch:
				boost_touch = -1
				if car:
					car.virtual_boost = false
			if event.index == move_touch:
				move_touch = -1
				joy_vec = Vector2.ZERO
				if car:
					car.virtual_throttle = 0.0
					car.virtual_steer = 0.0
		queue_redraw()
	elif event is InputEventScreenDrag:
		if event.index == move_touch:
			joy_vec = (event.position - joy_origin).limit_length(MAX_DRAG)
			if car:
				car.virtual_steer = joy_vec.x / MAX_DRAG
				car.virtual_throttle = -joy_vec.y / MAX_DRAG
			queue_redraw()


func _process(delta: float) -> void:
	var target := 1.0 if jet_touch != -1 else 0.0
	if absf(jet_glow - target) > 0.01:
		jet_glow = lerpf(jet_glow, target, clampf(delta * 10.0, 0.0, 1.0))
		queue_redraw()


func _draw() -> void:
	# 喷气按钮
	var jr := _jet_rect()
	var jc := jr.position + jr.size * 0.5
	draw_circle(jc, jr.size.x * 0.5, Color(1.0, 0.55, 0.2, 0.35 + 0.35 * jet_glow))
	draw_arc(jc, jr.size.x * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 3.0)
	draw_string(get_theme_default_font(), jc + Vector2(-30, 10), "喷气",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1, 0.95))

	# 加速按钮
	var br := _boost_rect()
	var bc := br.position + br.size * 0.5
	draw_circle(bc, br.size.x * 0.5, Color(1.0, 0.35, 0.25, 0.42))
	draw_arc(bc, br.size.x * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 3.0)
	draw_string(get_theme_default_font(), bc + Vector2(-32, 10), "加速",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, 0.95))

	# 视角按钮
	var vr := _view_rect()
	var vc := vr.position + vr.size * 0.5
	draw_circle(vc, vr.size.x * 0.5, Color(0.15, 0.25, 0.35, 0.4))
	draw_arc(vc, vr.size.x * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.75), 3.0)
	draw_string(get_theme_default_font(), vc + Vector2(-30, 10), "视角",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, 0.95))

	var tr := _trial_rect()
	draw_rect(tr, Color(0.1, 0.16, 0.24, 0.45))
	draw_rect(tr, Color(1, 1, 1, 0.7), false, 2.0)
	draw_string(get_theme_default_font(), tr.position + Vector2(28, 34), "计时赛",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.95))

	# 摇杆
	if move_touch != -1:
		draw_circle(joy_origin, MAX_DRAG, Color(1, 1, 1, 0.12))
		draw_arc(joy_origin, MAX_DRAG, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 2.0)
		draw_circle(joy_origin + joy_vec, 34.0, Color(1, 1, 1, 0.55))
