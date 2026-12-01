extends CanvasLayer
## 标题、暂停和设置。设置里可以改画质、音量和转向灵敏度。

var polish: Node
var font: Font
var screen := "hidden"
var settings_from := "title"
var dim: ColorRect
var title_box: VBoxContainer
var pause_box: VBoxContainer
var settings_box: VBoxContainer
var preset_buttons: Array[Button] = []
var master_slider: HSlider
var music_slider: HSlider
var sfx_slider: HSlider
var sens_slider: HSlider
var sens_label: Label
var mute_button: Button


func _ready() -> void:
	layer = 30
	visible = false
	font = _font()
	_build()


func _font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray([
		"WenQuanYi Micro Hei", "Noto Sans CJK SC", "Source Han Sans SC",
		"PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "SimHei",
		"Droid Sans Fallback"])
	f.allow_system_fallback = true
	return f


func show_title() -> void:
	_show("title")
	get_tree().paused = true


func show_pause() -> void:
	_show("paused")
	get_tree().paused = true


func show_settings(from: String) -> void:
	settings_from = from
	sync_controls()
	_show("settings")
	get_tree().paused = true


func on_escape() -> void:
	match screen:
		"title":
			get_tree().quit()
		"settings":
			if settings_from == "title":
				show_title()
			else:
				show_pause()
		"paused":
			_resume()
		_:
			show_pause()


func sync_controls() -> void:
	if polish == null or master_slider == null:
		return
	master_slider.set_value_no_signal(polish.master_v)
	music_slider.set_value_no_signal(polish.music_v)
	sfx_slider.set_value_no_signal(polish.sfx_v)
	sens_slider.set_value_no_signal(polish.sensitivity)
	_refresh_sens()
	_refresh_mute()
	_highlight_preset()


func debug_text() -> String:
	var bits: PackedStringArray = []
	_collect_text(self, bits)
	return " ".join(bits)


func _show(which: String) -> void:
	screen = which
	visible = true
	title_box.visible = which == "title"
	pause_box.visible = which == "paused"
	settings_box.visible = which == "settings"
	dim.color = Color(0.015, 0.03, 0.06, 0.72 if which == "title" else 0.5)


func _resume() -> void:
	screen = "playing"
	visible = false
	get_tree().paused = false


func _click() -> void:
	if polish and polish.audio and polish.audio.has_method("play_click"):
		polish.audio.play_click()


func _build() -> void:
	dim = ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.03, 0.06, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.13, 0.94)
	style.set_corner_radius_all(22)
	style.set_border_width_all(2)
	style.border_color = Color(0.5, 0.8, 1.0, 0.4)
	style.content_margin_left = 32
	style.content_margin_right = 32
	style.content_margin_top = 26
	style.content_margin_bottom = 26
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 18
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 0)
	panel.add_child(stack)
	title_box = _column()
	pause_box = _column()
	settings_box = _column()
	stack.add_child(title_box)
	stack.add_child(pause_box)
	stack.add_child(settings_box)
	_build_title()
	_build_pause()
	_build_settings()
	pause_box.visible = false
	settings_box.visible = false


func _column() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	return box


func _build_title() -> void:
	title_box.add_child(_label("喷气小汽车", 46, Color.WHITE))
	title_box.add_child(_label("在城里开车、起飞、穿梭", 18, Color(0.75, 0.86, 0.96)))
	title_box.add_child(_button("开始驾驶", true, _play))
	title_box.add_child(_button("计时赛", false, _trial))
	title_box.add_child(_button("设置", false, func(): show_settings("title")))
	title_box.add_child(_label("N 静音    Esc 退出", 15, Color(0.7, 0.8, 0.9)))


func _build_pause() -> void:
	pause_box.add_child(_label("已暂停", 40, Color.WHITE))
	pause_box.add_child(_button("继续驾驶", true, _resume))
	pause_box.add_child(_button("设置", false, func(): show_settings("paused")))
	pause_box.add_child(_button("开始计时赛", false, _trial))
	pause_box.add_child(_button("回到标题", false, _to_title))
	pause_box.add_child(_button("退出游戏", false, func(): get_tree().quit()))


func _build_settings() -> void:
	settings_box.add_child(_label("设置", 36, Color.WHITE))
	settings_box.add_child(_label("画质", 16, Color(0.78, 0.88, 0.96)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var names := PackedStringArray(["最高", "高", "标准", "低"])
	for i in names.size():
		row.add_child(_preset_button(i, names[i]))
	settings_box.add_child(row)
	master_slider = _slider("主音量", 0.0, 1.0, func(v): polish.set_master(v))
	music_slider = _slider("音乐", 0.0, 1.0, func(v): polish.set_music(v))
	sfx_slider = _slider("音效", 0.0, 1.0, func(v): polish.set_sfx(v))
	sens_slider = _slider("转向灵敏度", 0.55, 1.7, func(v):
		polish.set_sensitivity(v)
		_refresh_sens())
	sens_label = _label("1.00 倍", 15, Color(0.8, 0.9, 1))
	settings_box.add_child(sens_label)
	mute_button = _button("静音：关", false, _toggle_mute)
	settings_box.add_child(mute_button)
	settings_box.add_child(_button("返回", true, func():
		if settings_from == "title":
			show_title()
		else:
			show_pause()))


func _slider(title: String, min_v: float, max_v: float, on_change: Callable) -> HSlider:
	settings_box.add_child(_label(title, 16, Color(0.78, 0.88, 0.96)))
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 0.01
	slider.custom_minimum_size = Vector2(400, 28)
	slider.value_changed.connect(on_change)
	settings_box.add_child(slider)
	return slider


func _play() -> void:
	_resume()


func _trial() -> void:
	_resume()
	var trial := get_node_or_null("/root/Main/TimeTrial")
	if trial and trial.has_method("request_start"):
		trial.request_start()


func _to_title() -> void:
	var trial := get_node_or_null("/root/Main/TimeTrial")
	if trial and int(trial.phase) != 0 and trial.has_method("abort"):
		trial.abort()
	show_title()


func _toggle_mute() -> void:
	if polish:
		polish.set_muted(not polish.muted)


func _preset_button(index: int, title: String) -> Button:
	var b := _button(title, false, func(): _pick_preset(index))
	b.custom_minimum_size = Vector2(92, 44)
	b.add_theme_font_size_override("font_size", 18)
	preset_buttons.append(b)
	return b


func _pick_preset(i: int) -> void:
	if polish:
		polish.set_preset(i)
	_highlight_preset()


func _highlight_preset() -> void:
	var current := 0
	var g := get_node_or_null("/root/Main/Graphics")
	if g:
		current = int(g.preset)
	for i in preset_buttons.size():
		preset_buttons[i].modulate = Color(0.65, 0.92, 1.0) if i == current else Color(0.78, 0.82, 0.88)


func _refresh_sens() -> void:
	if sens_label and polish:
		sens_label.text = "%.2f 倍" % polish.sensitivity


func _refresh_mute() -> void:
	if mute_button and polish:
		mute_button.text = "静音：开" if polish.muted else "静音：关"


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, primary: bool, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(400, 50)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", Color(0.95, 0.98, 1))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color(0.9, 0.96, 1))
	var normal := _btn_style(primary, false)
	var hover := _btn_style(primary, true)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.pressed.connect(func():
		_click()
		action.call())
	return b


func _btn_style(primary: bool, hover: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.16, 0.46, 0.72, 0.98) if primary else Color(0.1, 0.15, 0.22, 0.96)
	if hover:
		s.bg_color = s.bg_color.lightened(0.18)
	s.set_corner_radius_all(12)
	s.set_border_width_all(2)
	s.border_color = Color(0.62, 0.86, 1.0, 0.55 if primary else 0.25)
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


func _collect_text(n: Node, bits: PackedStringArray) -> void:
	if n is Label or n is Button:
		bits.append(n.text)
	for child in n.get_children():
		_collect_text(child, bits)
