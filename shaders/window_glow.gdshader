shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// 玻璃窗。INSTANCE_CUSTOM.r = 这扇灯开着（0/1），.g = 色温偏差。
// 夜晚发光跟着全局 tod_lamp，不必重建网格。
global uniform float tod_lamp;
varying flat vec2 win;

void vertex() {
	win = INSTANCE_CUSTOM.rg;
}

void fragment() {
	float night = smoothstep(0.48, 2.05, tod_lamp);
	float on = win.r * night;
	vec3 glass = vec3(0.13, 0.18, 0.26);
	vec3 lit = vec3(1.0, 0.74 + win.g * 0.18, 0.38 + win.g * 0.08);
	ALBEDO = mix(glass, lit, on * 0.42);
	ROUGHNESS = mix(0.22, 0.07, on);
	METALLIC = 0.06;
	EMISSION = lit * on * 3.1;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float b = max(ndl, 0.35);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
	vec3 hh = normalize(LIGHT + VIEW);
	float spec = pow(clamp(dot(NORMAL, hh), 0.0, 1.0), 48.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * spec * 0.35;
}
