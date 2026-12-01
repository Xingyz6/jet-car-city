shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

// 卡通城市里的海：顶点波浪、菲涅尔深浅、浪尖和岸边泡沫。
// 不写自定义 light()，这样 SSR、环境反射和太阳高光走引擎 PBR。
uniform vec3 deep_color : source_color = vec3(0.03, 0.16, 0.30);
uniform vec3 shallow_color : source_color = vec3(0.18, 0.62, 0.74);
uniform vec3 foam_color : source_color = vec3(0.86, 0.95, 0.96);
uniform float wave_amp = 0.42;
uniform float wave_scale = 1.0;
uniform float time_scale = 0.55;
uniform float shore_z = 368.0;
uniform float roughness_water : hint_range(0.0, 1.0) = 0.045;

varying float crest;
varying float shore;

void vertex() {
	vec3 p = VERTEX;
	float t = TIME * time_scale;
	float x = p.x * wave_scale;
	float z = p.z * wave_scale;
	float w1 = sin(x * 0.045 + t) * cos(z * 0.034 + t * 0.75);
	float w2 = sin(x * 0.11 - t * 1.25 + z * 0.08) * 0.42;
	float w3 = sin((x + z) * 0.17 + t * 1.6) * 0.2;
	float h = (w1 + w2 + w3) * wave_amp;
	p.y += h;
	float dx = cos(x * 0.045 + t) * 0.045 * cos(z * 0.034 + t * 0.75);
	dx += cos(x * 0.11 - t * 1.25 + z * 0.08) * 0.11 * 0.42;
	dx += cos((x + z) * 0.17 + t * 1.6) * 0.17 * 0.2;
	float dz = sin(x * 0.045 + t) * (-sin(z * 0.034 + t * 0.75)) * 0.034;
	dz += cos(x * 0.11 - t * 1.25 + z * 0.08) * 0.08 * 0.42;
	dz += cos((x + z) * 0.17 + t * 1.6) * 0.17 * 0.2;
	NORMAL = normalize(vec3(-dx * wave_amp, 1.0, -dz * wave_amp));
	VERTEX = p;
	crest = smoothstep(0.25, 0.95, w1 * 0.5 + 0.5);
	vec3 wp = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	shore = smoothstep(70.0, 0.0, abs(wp.z - shore_z));
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(deep_color, shallow_color, clamp(fres * 0.75 + shore * 0.35, 0.0, 1.0));
	float foam = clamp(crest * 0.55 + shore * 0.85, 0.0, 1.0);
	// 破碎的泡沫边，避免一整条白边
	float chop = sin(VERTEX.x * 0.35 + TIME * 1.4) * sin(VERTEX.z * 0.28 - TIME);
	foam *= smoothstep(-0.2, 0.55, chop + shore);
	ALBEDO = mix(col, foam_color, foam);
	ROUGHNESS = mix(roughness_water, 0.62, foam);
	METALLIC = 0.0;
}
