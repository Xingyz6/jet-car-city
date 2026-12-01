shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// MultiMesh 每实例颜色。alpha 是自发光强度，乘全局 tod_lamp（T 键白天/日落/夜晚）。
global uniform float tod_lamp;
varying flat vec4 tint;

void vertex() {
	tint = INSTANCE_CUSTOM;
}

void fragment() {
	ALBEDO = tint.rgb;
	ROUGHNESS = mix(0.78, 0.32, clamp(tint.a, 0.0, 1.0));
	METALLIC = 0.03;
	EMISSION = tint.rgb * tint.a * max(tod_lamp, 0.0);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float wrapped = clamp(ndl * 0.84 + 0.16, 0.0, 1.0);
	float q = wrapped * 3.0;
	float fb = floor(q);
	float fr = fract(q);
	float b = (fb + smoothstep(0.32, 0.68, fr)) / 3.0;
	b = max(b, 0.32);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * 0.18;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * rim;
}
