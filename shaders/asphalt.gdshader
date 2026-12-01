shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;

// 柏油：世界坐标程序化颗粒、车辙和法线。低画质少算一层噪声。
uniform float detail : hint_range(0.0, 1.0) = 1.0;
uniform vec3 road_color : source_color = vec3(0.43, 0.45, 0.48);
uniform vec3 far_color : source_color = vec3(0.58, 0.61, 0.63);

varying vec3 wpos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float height_at(vec2 p) {
	float n = noise(p * 0.16);
	if (detail > 0.5) {
		n = n * 0.72 + noise(p * 0.55) * 0.28;
	}
	return n;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float cell = 90.0;
	float dx = abs(mod(wpos.x + cell * 0.5, cell) - cell * 0.5);
	float dz = abs(mod(wpos.z + cell * 0.5, cell) - cell * 0.5);
	float on_x = 1.0 - smoothstep(10.6, 12.4, dx);
	float on_z = 1.0 - smoothstep(10.6, 12.4, dz);
	float road = clamp(on_x + on_z, 0.0, 1.0);

	float h = height_at(wpos.xz);
	float grit = noise(wpos.xz * 0.7);
	vec3 col = mix(far_color, road_color, road);
	col *= mix(0.84, 1.08, h);
	col = mix(col, col * vec3(0.8, 0.82, 0.84), grit * 0.22 * road);

	// 轮迹：沿车道略暗、略亮的抛光
	float lane_x = min(min(abs(dx - 3.5), abs(dx - 7.1)), abs(dx - 0.4));
	float lane_z = min(min(abs(dz - 3.5), abs(dz - 7.1)), abs(dz - 0.4));
	float wear = 0.0;
	wear += (1.0 - smoothstep(0.15, 0.95, lane_x)) * on_x;
	wear += (1.0 - smoothstep(0.15, 0.95, lane_z)) * on_z;
	wear = clamp(wear, 0.0, 1.0) * detail;
	col = mix(col, col * vec3(0.75, 0.77, 0.8), wear * 0.5);

	// 靠近路缘的一条焦油缝
	float curb_x = smoothstep(0.55, 0.0, abs(dx - 11.15));
	float curb_z = smoothstep(0.55, 0.0, abs(dz - 11.15));
	col = mix(col, col * 0.62, clamp(curb_x * on_x + curb_z * on_z, 0.0, 1.0) * 0.65);

	// 横向伸缩缝
	float seam = smoothstep(0.045, 0.0, abs(fract(wpos.x * 0.21) - 0.5) * 2.0 - 0.92);
	seam = max(seam, smoothstep(0.045, 0.0, abs(fract(wpos.z * 0.21) - 0.5) * 2.0 - 0.92));
	col = mix(col, col * 0.78, seam * road * detail * 0.45);

	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.88, 0.55, h * 0.35) - wear * 0.22, 0.38, 0.96);
	METALLIC = 0.04 + wear * 0.03;

	if (detail > 0.4 && abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y) > 0.65) {
		float eps = 0.5;
		float hx = height_at(wpos.xz + vec2(eps, 0.0));
		float hz = height_at(wpos.xz + vec2(0.0, eps));
		vec3 nrm = normalize(vec3((h - hx) * 0.22, 1.0, (h - hz) * 0.22));
		NORMAL = normalize(mat3(VIEW_MATRIX) * nrm);
	}
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float wrapped = clamp(ndl * 0.86 + 0.14, 0.0, 1.0);
	float q = wrapped * 3.0;
	float f = floor(q);
	float fr = fract(q);
	float b = (f + smoothstep(0.32, 0.68, fr)) / 3.0;
	b = max(b, 0.28);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
	vec3 hh = normalize(LIGHT + VIEW);
	float spec = pow(clamp(dot(NORMAL, hh), 0.0, 1.0), mix(8.0, 64.0, 1.0 - ROUGHNESS));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(0.45, 0.85, spec) * (1.0 - ROUGHNESS) * 0.55;
}
