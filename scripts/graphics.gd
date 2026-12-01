extends Node
## 画质：最高 / 高 / 标准 / 低。最高档默认开在能扛的显卡上。
## 帧率撑不住时按原有自适应逻辑逐级卸效果，F4 手动循环并锁定。

enum Preset { ULTRA, HIGH, MEDIUM, LOW }

const PRESET_NAME := ["最高", "高", "标准", "低"]
const TOD_NAME := ["白天", "日落", "夜晚"]

var preset := Preset.ULTRA
var tod := 0
var env: Environment
var sky: Sky
var physical_sky: PhysicalSkyMaterial
var simple_sky: ProceduralSkyMaterial
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var cam_attr: CameraAttributesPractical
var blur_mat: ShaderMaterial
var blur_rect: ColorRect

var auto_lock := false
var tier := 0
var fps_t := 0.0
var fps_n := 0
var good_windows := 0
var warmup_left := 3.0
var adapter := ""
var software := false
var shot_mode := false
var force_no_shadow := false
var force_msaa := -1
var force_no_taa := false
var styled := false

var host: Node


func setup(main_node: Node) -> void:
	host = main_node
	var args := OS.get_cmdline_user_args()
	shot_mode = false
	for a in args:
		if a.begins_with("--shot") or a.begins_with("--bench") or a.begins_with("--jitter"):
			auto_lock = true
		if a.begins_with("--shot"):
			shot_mode = true
		if a == "--lowq":
			preset = Preset.LOW
			auto_lock = true
		if a == "--noshadow":
			force_no_shadow = true
		if a == "--taaoff" or a == "--notaa":
			force_no_taa = true
			if force_msaa < 0:
				force_msaa = int(Viewport.MSAA_2X)
		if a == "--msaa4":
			force_no_taa = true
			force_msaa = int(Viewport.MSAA_4X)
		if a == "--mailbox":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)
			print("VSYNC mailbox")
		if a.begins_with("--preset="):
			preset = _parse_preset(a.substr(9))
			auto_lock = true
		if a.begins_with("--tod="):
			tod = _parse_tod(a.substr(6))
	_detect_adapter()
	if not _has_arg_prefix("--preset=") and preset == Preset.ULTRA and software:
		# 软件渲染扛不住 SDFGI。显式 --preset=ultra 仍然照开。
		preset = Preset.HIGH
	_build_environment()
	_build_sun()
	_build_motion()
	apply()
	print("GFX adapter=%s preset=%s tod=%s software=%s" % [
		adapter, PRESET_NAME[preset], TOD_NAME[tod], str(software)])


func _has_arg_prefix(prefix: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return true
	return false


func _parse_preset(s: String) -> int:
	match s.to_lower():
		"ultra", "max", "最高":
			return Preset.ULTRA
		"high", "高":
			return Preset.HIGH
		"medium", "med", "标准":
			return Preset.MEDIUM
		"low", "低":
			return Preset.LOW
	return Preset.ULTRA


func _parse_tod(s: String) -> int:
	match s.to_lower():
		"day", "白天":
			return 0
		"sunset", "dusk", "日落":
			return 1
		"night", "夜晚":
			return 2
	return 0


func _detect_adapter() -> void:
	adapter = RenderingServer.get_video_adapter_name()
	var n := adapter.to_lower()
	# 名字还没出来时不要当成软件渲染，否则独立显卡会错过默认的「最高」
	software = n.contains("llvmpipe") or n.contains("lavapipe") \
		or n.contains("swiftshader") or n.contains("software") or n.contains("basic render")
	var integrated := n.contains("uhd") or n.contains("hd graphics") or n.contains("iris")
	if (software or integrated) and not _has_arg_prefix("--preset=") and preset == Preset.ULTRA:
		# 核显 / 软件渲染默认「高」：SSAO、SSR、体积雾都在，但不默认开 SDFGI
		preset = Preset.HIGH


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky = Sky.new()
	physical_sky = PhysicalSkyMaterial.new()
	physical_sky.use_debanding = true
	simple_sky = ProceduralSkyMaterial.new()
	simple_sky.use_debanding = true
	simple_sky.sky_cover_modulate = Color(1, 1, 1, 0.55)
	sky.sky_material = physical_sky
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	cam_attr = CameraAttributesPractical.new()
	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	world_env.camera_attributes = cam_attr
	host.add_child(world_env)


func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	host.add_child(sun)


func _build_motion() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Motion"
	layer.layer = 0
	blur_mat = ShaderMaterial.new()
	blur_mat.shader = load("res://shaders/motion.gdshader")
	blur_rect = ColorRect.new()
	blur_rect.material = blur_mat
	blur_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	blur_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blur_rect.visible = false
	layer.add_child(blur_rect)
	host.add_child(layer)


func cycle_preset() -> String:
	auto_lock = true
	tier = 0
	preset = (preset + 1) % 4
	apply()
	_toast("画质 · %s（F4 切换，已锁定）" % PRESET_NAME[preset])
	print("QUALITY preset=%s low=%s" % [PRESET_NAME[preset], str(preset == Preset.LOW)])
	return PRESET_NAME[preset]


func cycle_tod() -> String:
	tod = (tod + 1) % 3
	apply()
	_toast("天色 · %s（T 切换）" % TOD_NAME[tod])
	print("TOD %s" % TOD_NAME[tod])
	return TOD_NAME[tod]


func apply() -> void:
	_apply_sky()
	_apply_grade()
	_apply_effects()
	_apply_shadows()
	_apply_aa()
	_apply_exposure()
	_push_accents()
	_push_car_style()


func _apply_sky() -> void:
	var use_physical := preset != Preset.LOW
	if use_physical:
		sky.sky_material = physical_sky
	else:
		sky.sky_material = simple_sky
	# 白天：干净的物理天空。日落：低太阳 + 高浑浊度。夜晚：太阳落到地平线下，路灯接手。
	if tod == 0:
		physical_sky.rayleigh_coefficient = 2.0
		physical_sky.rayleigh_color = Color(0.27, 0.52, 1.0)
		physical_sky.mie_coefficient = 0.0045
		physical_sky.mie_eccentricity = 0.78
		physical_sky.mie_color = Color(0.85, 0.9, 1.0)
		physical_sky.turbidity = 2.0
		physical_sky.sun_disk_scale = 1.6
		physical_sky.ground_color = Color(0.45, 0.55, 0.52)
		physical_sky.energy_multiplier = 1.45
		sun.rotation_degrees = Vector3(-46, -38, 0)
		sun.light_energy = 1.5
		sun.light_color = Color("fff6e8")
		sun.light_angular_distance = 0.35
		simple_sky.sky_top_color = Color("62b8ea")
		simple_sky.sky_horizon_color = Color("d8eef8")
		simple_sky.ground_bottom_color = Color("c5d4c8")
		simple_sky.ground_horizon_color = Color("d8eef8")
		env.fog_light_color = Color("d4ecf8")
		env.volumetric_fog_albedo = Color(0.72, 0.82, 0.92)
		env.ambient_light_energy = 0.82
	elif tod == 1:
		physical_sky.rayleigh_coefficient = 1.35
		physical_sky.rayleigh_color = Color(0.45, 0.48, 0.85)
		physical_sky.mie_coefficient = 0.045
		physical_sky.mie_eccentricity = 0.82
		physical_sky.mie_color = Color(1.0, 0.48, 0.22)
		physical_sky.turbidity = 9.5
		physical_sky.sun_disk_scale = 8.0
		physical_sky.ground_color = Color(0.32, 0.18, 0.12)
		physical_sky.energy_multiplier = 0.95
		sun.rotation_degrees = Vector3(-14, -58, 0)
		sun.light_energy = 1.7
		sun.light_color = Color(1.0, 0.58, 0.28)
		sun.light_angular_distance = 0.7
		simple_sky.sky_top_color = Color("24365c")
		simple_sky.sky_horizon_color = Color("ffb07a")
		simple_sky.ground_bottom_color = Color("6a4030")
		simple_sky.ground_horizon_color = Color("ffb07a")
		env.fog_light_color = Color("ffc4a0")
		env.volumetric_fog_albedo = Color(0.95, 0.72, 0.52)
		env.ambient_light_energy = 0.48
	else:
		physical_sky.rayleigh_coefficient = 0.35
		physical_sky.rayleigh_color = Color(0.15, 0.2, 0.45)
		physical_sky.mie_coefficient = 0.002
		physical_sky.mie_eccentricity = 0.7
		physical_sky.mie_color = Color(0.55, 0.65, 0.95)
		physical_sky.turbidity = 0.6
		physical_sky.sun_disk_scale = 0.4
		physical_sky.ground_color = Color(0.02, 0.03, 0.05)
		physical_sky.energy_multiplier = 0.12
		sun.rotation_degrees = Vector3(-28, 150, 0)
		sun.light_energy = 0.22
		sun.light_color = Color(0.65, 0.74, 1.0)
		sun.light_angular_distance = 0.2
		simple_sky.sky_top_color = Color("070b16")
		simple_sky.sky_horizon_color = Color("1a2744")
		simple_sky.ground_bottom_color = Color("05060a")
		simple_sky.ground_horizon_color = Color("1a2744")
		env.fog_light_color = Color("1c2740")
		env.volumetric_fog_albedo = Color(0.35, 0.42, 0.6)
		env.ambient_light_energy = 0.22
	simple_sky.sky_energy_multiplier = 1.0
	simple_sky.sun_angle_max = 28.0
	simple_sky.sun_curve = 0.08
	RenderingServer.global_shader_parameter_set("tod_lamp", [0.25, 1.5, 4.2][tod])


func _apply_grade() -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.tonemap_exposure = [1.05, 1.0, 0.92][tod]
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.22 if tod != 2 else 1.08
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 480.0 if preset >= Preset.MEDIUM else 700.0
	env.fog_depth_end = 2600.0
	env.fog_depth_curve = 1.35
	env.fog_light_energy = 0.85
	env.fog_sky_affect = 0.25
	env.fog_aerial_perspective = 0.28 if preset <= Preset.HIGH else 0.12
	env.fog_sun_scatter = 0.35 if tod == 1 else 0.12
	env.background_energy_multiplier = 1.0


func _apply_effects() -> void:
	var ultra := preset == Preset.ULTRA
	var high := preset == Preset.HIGH
	var medium := preset == Preset.MEDIUM
	var ssao := preset <= Preset.MEDIUM and tier < 6
	var ssil := preset <= Preset.HIGH and tier < 6
	var ssr := preset <= Preset.HIGH and tier < 3
	var vol := preset <= Preset.HIGH and tier < 4
	var sdfgi := ultra and tier < 5
	var glow := preset <= Preset.MEDIUM

	env.ssao_enabled = ssao
	env.ssao_radius = 1.8 if ultra else (1.25 if high else 1.0)
	env.ssao_intensity = 1.55 if ultra else (1.15 if high else 0.75)
	env.ssao_power = 1.25
	env.ssao_detail = 0.55
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.98
	env.ssao_light_affect = 0.15

	env.ssil_enabled = ssil
	env.ssil_radius = 5.0 if ultra else 3.2
	env.ssil_intensity = 0.85 if ultra else 0.45
	env.ssil_sharpness = 0.98
	env.ssil_normal_rejection = 1.0

	env.ssr_enabled = ssr
	env.ssr_max_steps = 64 if ultra else 32
	env.ssr_fade_in = 0.08
	env.ssr_fade_out = 1.4
	env.ssr_depth_tolerance = 0.3

	env.sdfgi_enabled = sdfgi
	if sdfgi:
		env.sdfgi_use_occlusion = true
		env.sdfgi_read_sky_light = true
		env.sdfgi_bounce_feedback = 0.42
		env.sdfgi_cascades = 6
		env.sdfgi_min_cell_size = 1.15
		env.sdfgi_cascade0_distance = 48.0
		env.sdfgi_max_distance = 700.0
		env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_100_PERCENT
		env.sdfgi_energy = 1.15
		env.sdfgi_normal_bias = 1.15
		env.sdfgi_probe_bias = 1.05

	env.glow_enabled = glow
	env.glow_normalized = false
	env.glow_intensity = 0.65 if ultra else (0.45 if high else 0.22)
	env.glow_strength = 0.9
	env.glow_bloom = 0.1 if ultra else 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_scale = 1.6
	env.glow_hdr_luminance_cap = 12.0
	env.set("glow_levels/1", 0.0)
	env.set("glow_levels/2", 0.15)
	env.set("glow_levels/3", 0.45)
	env.set("glow_levels/4", 0.75)
	env.set("glow_levels/5", 0.55)
	env.set("glow_levels/6", 0.3)
	env.set("glow_levels/7", 0.12)

	env.volumetric_fog_enabled = vol
	env.volumetric_fog_density = 0.0035 if ultra else 0.002
	env.volumetric_fog_length = 140.0 if ultra else 80.0
	env.volumetric_fog_anisotropy = 0.62 if tod != 2 else 0.25
	env.volumetric_fog_detail_spread = 1.0
	env.volumetric_fog_ambient_inject = 0.45
	env.volumetric_fog_gi_inject = 0.85 if sdfgi else 0.35
	env.volumetric_fog_emission = Color(0, 0, 0)
	env.volumetric_fog_sky_affect = 0.4
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = 0.85

	if preset == Preset.LOW:
		env.fog_enabled = true
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.sdfgi_enabled = false
		env.glow_enabled = false
		env.volumetric_fog_enabled = false


func _apply_shadows() -> void:
	var on := preset != Preset.LOW and tier < 6 and not force_no_shadow
	sun.shadow_enabled = on
	if not on:
		sun.directional_shadow_max_distance = 80.0
		return
	if preset == Preset.ULTRA:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_max_distance = 380.0
		sun.directional_shadow_fade_start = 0.82
		sun.directional_shadow_split_1 = 0.05
		sun.directional_shadow_split_2 = 0.14
		sun.directional_shadow_split_3 = 0.38
		sun.shadow_blur = 1.35
		sun.shadow_bias = 0.04
		sun.shadow_normal_bias = 1.15
		RenderingServer.directional_shadow_atlas_set_size(8192, true)
	elif preset == Preset.HIGH:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_max_distance = 240.0
		sun.directional_shadow_fade_start = 0.85
		sun.directional_shadow_split_1 = 0.08
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.45
		sun.shadow_blur = 1.0
		RenderingServer.directional_shadow_atlas_set_size(4096, true)
	else:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits = true
		sun.directional_shadow_max_distance = 170.0
		sun.shadow_blur = 0.6
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	sun.shadow_opacity = 0.82
	sun.light_volumetric_fog_energy = 1.3 if tod == 1 else 0.6


func _apply_aa() -> void:
	var vp := host.get_viewport()
	if force_msaa >= 0:
		vp.msaa_3d = force_msaa
		vp.use_taa = not force_no_taa
		return
	var scale := 1.0
	var fsr := false
	if tier == 1:
		scale = 0.85
		fsr = true
	elif tier >= 2:
		scale = 0.7
		fsr = true
	if fsr:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = scale
		vp.use_taa = false
		vp.msaa_3d = Viewport.MSAA_DISABLED
		return
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	if preset == Preset.ULTRA:
		# FSR2 自带时域抗锯齿；原生分辨率用 TAA + MSAA 2x，细杆比纯 MSAA 稳
		vp.use_taa = true
		vp.msaa_3d = Viewport.MSAA_2X
	elif preset == Preset.LOW:
		vp.use_taa = false
		vp.msaa_3d = Viewport.MSAA_2X
	else:
		# 高 / 标准保持原来的 MSAA 4x，避免 TAA 在高速细杆上爬行
		vp.use_taa = false
		vp.msaa_3d = Viewport.MSAA_4X


func _apply_exposure() -> void:
	# 截图和软件渲染用固定曝光，避免自动曝光还没收敛就把画面压暗
	var auto := preset <= Preset.HIGH and not shot_mode and not software and tier < 5
	cam_attr.exposure_sensitivity = 100.0
	cam_attr.exposure_multiplier = [1.12, 1.05, 1.25][tod]
	cam_attr.auto_exposure_enabled = auto
	cam_attr.auto_exposure_scale = 0.5
	cam_attr.auto_exposure_speed = 1.4
	cam_attr.auto_exposure_min_sensitivity = 60.0
	cam_attr.auto_exposure_max_sensitivity = 500.0


func _push_accents() -> void:
	if host.get_tree() == null:
		return
	var mul: float = [0.4, 1.45, 2.6][tod]
	for n in host.get_tree().get_nodes_in_group("accent_light"):
		if n is Light3D and n.has_meta("base_energy"):
			(n as Light3D).light_energy = float(n.get_meta("base_energy")) * mul
	# 地标自发光（玻璃、航标、大理石洗墙）和低画质细节开关
	host.get_tree().call_group("landmark_host", "apply_landmark_style", tod, preset)


func _push_car_style() -> void:
	if host.get_tree() == null:
		return
	var shadows := preset == Preset.ULTRA and tod == 2 and tier < 6
	host.get_tree().call_group("player_car", "set_light_style", tod, shadows)


func _toast(text: String) -> void:
	if host == null:
		return
	var hud = host.get_node_or_null("HUD")
	if hud != null and hud.has_method("set_quality_hint"):
		hud.set_quality_hint(true, text)


func _process(delta: float) -> void:
	if not styled:
		styled = true
		if adapter == "":
			var before := preset
			_detect_adapter()
			if preset != before:
				apply()
		_push_accents()
		_push_car_style()
	_motion(delta)
	if auto_lock:
		return
	warmup_left -= delta
	if warmup_left > 0.0:
		return
	fps_t += delta
	fps_n += 1
	if fps_t < 2.0:
		return
	var fps := fps_n / fps_t
	fps_t = 0.0
	fps_n = 0
	if fps < 48.0 and tier < 6:
		good_windows = 0
		tier += 1
		apply()
		_toast("画质自动降低 · %s（F4 手动切换）" % _tier_label())
		print("AUTOQ tier=%d preset=%s fps=%.1f" % [tier, PRESET_NAME[preset], fps])
	elif fps > 57.5 and tier > 0:
		good_windows += 1
		if good_windows >= 4:
			good_windows = 0
			tier -= 1
			apply()
			print("AUTOQ tier=%d preset=%s fps=%.1f" % [tier, PRESET_NAME[preset], fps])
	else:
		good_windows = 0


func _tier_label() -> String:
	match tier:
		1, 2:
			return "分辨率"
		3:
			return "关闭反射"
		4:
			return "关闭体积雾"
		5:
			return "关闭全局光照"
		_:
			return "关闭阴影与环境光遮蔽"


func _motion(delta: float) -> void:
	if blur_mat == null or host.get_tree() == null:
		return
	var cars := host.get_tree().get_nodes_in_group("player_car")
	if cars.is_empty():
		blur_rect.visible = false
		return
	var kmh: float = cars[0].speed_kmh()
	var t := clampf((kmh - 45.0) / 100.0, 0.0, 1.0)
	if preset == Preset.LOW:
		t = 0.0
	elif preset == Preset.MEDIUM:
		t *= 0.45
	blur_rect.visible = t > 0.05
	if blur_rect.visible:
		blur_mat.set_shader_parameter("amount", lerpf(
			float(blur_mat.get_shader_parameter("amount") if blur_mat.get_shader_parameter("amount") != null else 0.0),
			t, clampf(delta * 4.0, 0.0, 1.0)))
