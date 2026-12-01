extends CanvasLayer
## 界面：喷气能量、时速、高度、操作提示、触屏控制。

var car: Node3D
var cam_rig: Node3D

var energy_bar: ProgressBar
var energy_label: Label
var speed_label: Label
var alt_label: Label
var hint: Label
var touch: Control
var font: Font
var stats: Label
var show_stats := false


func _ready() -> void:
	font = _make_font()
	_build()

	if OS.has_feature("mobile"):
		var t := Control.new()
		t.set_script(load("res://scripts/touch_controls.gd"))
		t.car = car
		t.cam_rig = cam_rig
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		touch = t
		hint.text = "左半屏拖动转向 · 右下按钮喷气"


func _make_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["PingFang SC", "Hiragino Sans GB", "Heiti SC",
		"Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "Source Han Sans SC"])
	f.allow_system_fallback = true
	return f


func _label(text: String, size_px: int, pos: Vector2, w: float, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.add_theme_constant_override("outline_size", 6)
	l.position = pos
	l.size = Vector2(w, size_px * 1.6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build() -> void:
	var title := _label("喷气小汽车", 26, Vector2(28, 20), 400)
	add_child(title)

	energy_label = _label("喷气能量", 18, Vector2(30, 56), 200, Color("eaf6ff"))
	add_child(energy_label)

	energy_bar = ProgressBar.new()
	energy_bar.position = Vector2(30, 84)
	energy_bar.size = Vector2(300, 22)
	energy_bar.min_value = 0
	energy_bar.max_value = 100
	energy_bar.value = 100
	energy_bar.show_percentage = false
	energy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.09, 0.15, 0.45)
	bg.set_corner_radius_all(11)
	bg.set_border_width_all(2)
	bg.border_color = Color(1, 1, 1, 0.55)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("6fd3ff")
	fill.set_corner_radius_all(9)
	energy_bar.add_theme_stylebox_override("background", bg)
	energy_bar.add_theme_stylebox_override("fill", fill)
	add_child(energy_bar)

	speed_label = _label("0", 64, Vector2(0, 0), 300)
	speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.offset_left = -320
	speed_label.offset_top = -136
	speed_label.offset_right = -32
	speed_label.offset_bottom = -72
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(speed_label)

	alt_label = _label("km/h", 20, Vector2(0, 0), 300)
	alt_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	alt_label.offset_left = -320
	alt_label.offset_top = -70
	alt_label.offset_right = -32
	alt_label.offset_bottom = -40
	alt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	alt_label.text = "km/h"
	add_child(alt_label)

	stats = _label("", 20, Vector2(0, 0), 260, Color("b6f5c8"))
	stats.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	stats.offset_left = -280
	stats.offset_top = 20
	stats.offset_right = -20
	stats.offset_bottom = 50
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stats.visible = false
	add_child(stats)

	quality_label = _label("", 18, Vector2(0, 0), 320, Color("ffd9a0"))
	quality_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	quality_label.offset_left = -340
	quality_label.offset_top = 56
	quality_label.offset_right = -20
	quality_label.offset_bottom = 82
	quality_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quality_label.visible = false
	add_child(quality_label)

	hint = _label("WASD 开车 · 空格喷气 · F 悬停 · Shift 加速 · C 视角 · M 计时赛 · V 车色 · T 天色 · F4 画质", 16, Vector2(28, 0), 1200)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 28
	hint.offset_top = -46
	hint.offset_right = 760
	hint.offset_bottom = -18
	add_child(hint)


var quality_label: Label


func set_quality_hint(low: bool, text := "低画质（阴影已关）· F4 恢复") -> void:
	if quality_label == null:
		return
	quality_label.visible = low
	quality_label.text = text


func toggle_stats() -> void:
	show_stats = not show_stats
	if stats == null:
		return
	stats.visible = show_stats


func _process(_delta: float) -> void:
	if show_stats and stats:
		stats.text = "%d FPS  %.1f ms" % [
			Engine.get_frames_per_second(), get_process_delta_time() * 1000.0]
	if car == null:
		return
	var e: float = car.energy
	energy_bar.value = e / car.energy_max * 100.0
	var f := energy_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if f:
		f.bg_color = Color("6fd3ff") if e > 25.0 else Color("ff8a5c")

	speed_label.text = "%d" % int(car.speed_kmh())
	if car.hovering:
		alt_label.text = "km/h   ·   悬停 %d m   F 解除" % int(car.global_position.y)
	elif car.flying:
		alt_label.text = "km/h   ·   高度 %d m" % int(car.global_position.y)
	else:
		alt_label.text = "km/h"
