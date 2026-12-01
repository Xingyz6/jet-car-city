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
var sky_from := 0
var sky_to := 0
var sky_mix := 1.0
var star_tex: Texture2D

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
	sky_from = tod
	sky_to = tod
	sky_mix = 1.0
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
	simple_sky.sky_cover_modulate = Color(1, 1, 1, 0)
	star_tex = _make_stars()
	# 各档都用同一张程序化天空。物理天空在 ACES 下容易被压成灰蓝。
	sky.sky_material = simple_sky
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
	sky_from = sky_to if sky_mix >= 1.0 else sky_from
	tod = (tod + 1) % 3
	sky_to = tod
	sky_mix = 0.0
	_apply_sky_blend(0.0)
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
	if sky_mix >= 1.0:
		sky_from = tod
		sky_to = tod
	_apply_sky_blend(sky_mix)


func _sky_pack(i: int) -> Dictionary:
	# 程序化天空：颜色写死，不走物理散射，避免 ACES 把晴天压成灰青。
	match i:
		0:
			return {
				"top": Color(0.05, 0.24, 0.78),
				"horizon": Color(0.62, 0.84, 1.0),
				"gbot": Color(0.28, 0.50, 0.82),
				"ghor": Color(0.64, 0.84, 1.0),
				"curve": 0.62,
				"genergy": 0.92,
				"sun_disk": 32.0,
				"sun_curve": 0.035,
				"fog": Color(0.55, 0.75, 0.95),
				"vol": Color(0.62, 0.78, 0.95),
				"amb": 0.42,
				"sun_rot": Vector3(-48, -36, 0),
				"sun_e": 0.88,
				"sun_col": Color(1.0, 0.97, 0.90),
				"sun_soft": 0.25,
				"exposure": 0.86,
				"sat": 1.2,
				"lamp": 0.2,
				"stars": 0.0,
			}
		1:
			return {
				"top": Color(0.32, 0.16, 0.62),
				"horizon": Color(1.0, 0.46, 0.22),
				"gbot": Color(0.36, 0.12, 0.28),
				"ghor": Color(0.98, 0.38, 0.32),
				"curve": 0.055,
				"genergy": 0.95,
				"sun_disk": 40.0,
				"sun_curve": 0.02,
				"fog": Color(0.95, 0.55, 0.32),
				"vol": Color(0.9, 0.5, 0.28),
				"amb": 0.34,
				"sun_rot": Vector3(-12, -58, 0),
				"sun_e": 1.05,
				"sun_col": Color(1.0, 0.5, 0.2),
				"sun_soft": 0.55,
				"exposure": 0.88,
				"sat": 1.18,
				"lamp": 1.5,
				"stars": 0.0,
			}
		_:
			return {
				"top": Color(0.03, 0.06, 0.20),
				"horizon": Color(0.12, 0.20, 0.48),
				"gbot": Color(0.02, 0.03, 0.08),
				"ghor": Color(0.08, 0.12, 0.32),
				"curve": 0.14,
				"genergy": 0.82,
				"sun_disk": 6.0,
				"sun_curve": 0.2,
				"fog": Color(0.10, 0.16, 0.38),
				"vol": Color(0.12, 0.18, 0.40),
				"amb": 0.2,
				"sun_rot": Vector3(-22, 140, 0),
				"sun_e": 0.18,
				"sun_col": Color(0.72, 0.82, 1.0),
				"sun_soft": 0.15,
				"exposure": 0.9,
				"sat": 1.15,
				"lamp": 4.2,
				"stars": 1.0,
			}


func _c(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, t)


func _apply_sky_blend(t: float) -> void:
	var a: Dictionary = _sky_pack(sky_from)
	var b: Dictionary = _sky_pack(sky_to)
	simple_sky.sky_top_color = _c(a["top"], b["top"], t)
	simple_sky.sky_horizon_color = _c(a["horizon"], b["horizon"], t)
	simple_sky.ground_bottom_color = _c(a["gbot"], b["gbot"], t)
	simple_sky.ground_horizon_color = _c(a["ghor"], b["ghor"], t)
	simple_sky.sky_curve = lerpf(a["curve"], b["curve"], t)
	simple_sky.ground_curve = 0.08
	simple_sky.sky_energy_multiplier = lerpf(a["genergy"], b["genergy"], t)
	simple_sky.ground_energy_multiplier = 1.0
	simple_sky.sun_angle_max = lerpf(a["sun_disk"], b["sun_disk"], t)
	simple_sky.sun_curve = lerpf(a["sun_curve"], b["sun_curve"], t)
	var stars: float = lerpf(a["stars"], b["stars"], t)
	simple_sky.sky_cover = star_tex if stars > 0.04 else null
	simple_sky.sky_cover_modulate = Color(1, 1, 1, stars)
	# 物理天空留着，但不再拿来当背景。参数调成晴天，免得以后误开又变灰。
	physical_sky.rayleigh_coefficient = 3.2
	physical_sky.rayleigh_color = Color(0.12, 0.38, 1.0)
	physical_sky.mie_coefficient = 0.0008
	physical_sky.turbidity = 1.05
	physical_sky.ground_color = Color(0.55, 0.75, 0.98)
	physical_sky.energy_multiplier = 1.3
	physical_sky.sun_disk_scale = 1.2
	env.fog_light_color = _c(a["fog"], b["fog"], t)
	env.volumetric_fog_albedo = _c(a["vol"], b["vol"], t)
	env.ambient_light_energy = lerpf(a["amb"], b["amb"], t)
	var ra: Vector3 = a["sun_rot"]
	var rb: Vector3 = b["sun_rot"]
	sun.rotation_degrees = ra.lerp(rb, t)
	sun.light_energy = lerpf(a["sun_e"], b["sun_e"], t)
	sun.light_color = _c(a["sun_col"], b["sun_col"], t)
	sun.light_angular_distance = lerpf(a["sun_soft"], b["sun_soft"], t)
	# 夜晚不要在天上再画一个太阳盘
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY if stars < 0.5 else DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	env.tonemap_exposure = lerpf(a["exposure"], b["exposure"], t)
	env.adjustment_saturation = lerpf(a["sat"], b["sat"], t)
	RenderingServer.global_shader_parameter_set("tod_lamp", lerpf(a["lamp"], b["lamp"], t))


func _make_stars() -> Texture2D:
	var img := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 220:
		var x := rng.randi_range(0, 255)
		var y := rng.randi_range(0, 70)
		var v := rng.randf_range(0.55, 1.0)
		img.set_pixel(x, y, Color(v, v, minf(1.0, v + 0.15), 1))
	return ImageTexture.create_from_image(img)


func _apply_grade() -> void:
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	# white 拉高，亮天空不会被 ACES 压成中灰
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.08
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 1600.0
	env.fog_depth_end = 3600.0
	env.fog_depth_curve = 1.8
	env.fog_light_energy = 0.08
	# 雾不要染天空，否则晴天会变成灰青
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0
	env.fog_sun_scatter = 0.15 if tod != 2 else 0.0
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
	env.ssil_radius = 3.5 if ultra else 2.4
	env.ssil_intensity = 0.22 if ultra else 0.12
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
	env.glow_intensity = 0.32 if ultra else (0.22 if high else 0.1)
	env.glow_strength = 0.55
	env.glow_bloom = 0.04 if ultra else 0.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.25
	env.glow_hdr_scale = 1.1
	env.glow_hdr_luminance_cap = 12.0
	env.set("glow_levels/1", 0.0)
	env.set("glow_levels/2", 0.15)
	env.set("glow_levels/3", 0.45)
	env.set("glow_levels/4", 0.75)
	env.set("glow_levels/5", 0.55)
	env.set("glow_levels/6", 0.3)
	env.set("glow_levels/7", 0.12)

	env.volumetric_fog_enabled = vol
	env.volumetric_fog_density = 0.001 if ultra else 0.0006
	env.volumetric_fog_length = 64.0 if ultra else 40.0
	env.volumetric_fog_anisotropy = 0.35 if tod != 2 else 0.1
	env.volumetric_fog_detail_spread = 1.0
	env.volumetric_fog_ambient_inject = 0.12
	env.volumetric_fog_gi_inject = 0.85 if sdfgi else 0.35
	env.volumetric_fog_emission = Color(0, 0, 0)
	env.volumetric_fog_sky_affect = 0.0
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
	sun.light_volumetric_fog_energy = 0.35 if tod == 1 else 0.12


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
	cam_attr.exposure_multiplier = [0.78, 0.82, 0.9][tod]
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
	if sky_mix < 1.0:
		sky_mix = minf(1.0, sky_mix + delta * 1.7)
		_apply_sky_blend(sky_mix)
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
