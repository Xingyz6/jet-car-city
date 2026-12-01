shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// 三阶卡通，但带柔和阶梯、边缘光和可控粗糙度。
// 粗糙度低于 1 时 SSR / 环境反射能在路面和石材上露出来，同时漫反射仍是卡通阶。
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float bands : hint_range(1.0, 8.0) = 3.0;
uniform float brightness : hint_range(0.5, 1.5) = 1.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.78;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 16.0) = 0.0;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.22;
uniform float wrap : hint_range(0.0, 0.5) = 0.16;
global uniform float tod_lamp;

void fragment() {
	ALBEDO = albedo_color.rgb * brightness;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = emission * emission_energy * max(tod_lamp, 0.0);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float wrapped = clamp(ndl * (1.0 - wrap) + wrap, 0.0, 1.0);
	float q = wrapped * bands;
	float f = floor(q);
	float fr = fract(q);
	float b = (f + smoothstep(0.32, 0.68, fr)) / max(bands, 1.0);
	b = max(b, 0.30);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;

	vec3 h = normalize(LIGHT + VIEW);
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), mix(10.0, 72.0, 1.0 - roughness));
	float spec_band = smoothstep(0.55, 0.82, spec) * (1.0 - roughness);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * spec_band * 0.28;

	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * rim_strength;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * rim * 0.45;
}
