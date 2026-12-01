shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// 带贴图的卡通着色：Kenney 低模。漫反射仍分阶，粗糙度略低以便玻璃窗吃到一点反射。
// 每实例可单独染色：MeshInstance3D.set_instance_shader_parameter("tint", Color)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform float mat_rough : hint_range(0.05, 1.0) = 0.72;
instance uniform float mat_metal : hint_range(0.0, 1.0) = 0.0;
uniform float bands : hint_range(1.0, 8.0) = 3.0;
uniform float brightness : hint_range(0.5, 1.5) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.72;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.16;
uniform float wrap : hint_range(0.0, 0.5) = 0.14;
global uniform float tod_lamp;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * tint.rgb * brightness;
	ALBEDO = c;
	ROUGHNESS = mat_rough;
	METALLIC = mat_metal;
	// 贴图里偏蓝、亮度中等的像素当成窗玻璃，夜晚才亮。墙面和树叶不会进这个区间。
	float blue = c.b - max(c.r, c.g);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float win = smoothstep(0.08, 0.18, blue) * smoothstep(0.86, 0.5, lum);
	float night = smoothstep(0.55, 2.1, tod_lamp);
	EMISSION = vec3(1.0, 0.84, 0.5) * win * night * 2.5;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float wrapped = clamp(ndl * (1.0 - wrap) + wrap, 0.0, 1.0);
	float q = wrapped * bands;
	float f = floor(q);
	float fr = fract(q);
	float b = (f + smoothstep(0.32, 0.68, fr)) / max(bands, 1.0);
	b = max(b, 0.32);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;

	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2) * rim_strength;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * rim * 0.4;
}
