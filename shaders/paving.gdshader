shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// 人行道方砖：世界坐标切缝，低画质只留平色。
uniform float detail : hint_range(0.0, 1.0) = 1.0;
uniform vec3 base_color : source_color = vec3(0.86, 0.82, 0.74);

varying vec3 wpos;
varying vec3 wnor;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 tile = wpos.xz / 1.15;
	vec2 id = floor(tile);
	vec2 f = fract(tile);
	float var = hash(id);
	vec3 col = base_color * mix(0.90, 1.06, var);
	col = mix(col, col * vec3(1.03, 0.98, 0.94), hash(id + 19.0));
	float grout = 1.0;
	if (detail > 0.4) {
		float gx = smoothstep(0.0, 0.07, f.x) * smoothstep(1.0, 0.93, f.x);
		float gz = smoothstep(0.0, 0.07, f.y) * smoothstep(1.0, 0.93, f.y);
		grout = gx * gz;
		col = mix(col * 0.62, col, grout);
		float speckle = hash(floor(wpos.xz * 8.0));
		col *= mix(0.94, 1.03, speckle);
	}
	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.72, grout * detail);
	METALLIC = 0.0;
	if (detail > 0.4 && wnor.y > 0.7) {
		float eps = 0.08;
		float g0 = grout;
		vec2 fx = fract((wpos.xz + vec2(eps, 0.0)) / 1.15);
		vec2 fz = fract((wpos.xz + vec2(0.0, eps)) / 1.15);
		float gx = smoothstep(0.0, 0.07, fx.x) * smoothstep(1.0, 0.93, fx.x);
		float gxv = smoothstep(0.0, 0.07, fx.y) * smoothstep(1.0, 0.93, fx.y);
		float gz = smoothstep(0.0, 0.07, fz.x) * smoothstep(1.0, 0.93, fz.x);
		float gzv = smoothstep(0.0, 0.07, fz.y) * smoothstep(1.0, 0.93, fz.y);
		float hx = gx * gxv;
		float hz = gz * gzv;
		vec3 nrm = normalize(vec3((g0 - hx) * 0.35, 1.0, (g0 - hz) * 0.35));
		NORMAL = normalize(mat3(VIEW_MATRIX) * nrm);
	}
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float wrapped = clamp(ndl * 0.84 + 0.16, 0.0, 1.0);
	float q = wrapped * 3.0;
	float f = floor(q);
	float fr = fract(q);
	float b = (f + smoothstep(0.32, 0.68, fr)) / 3.0;
	b = max(b, 0.34);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
}
