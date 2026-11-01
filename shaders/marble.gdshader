shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// 大理石石材：三平面映射取样，任何尺寸的方块上纹理密度都一致（凯旋门用）

uniform sampler2D marble_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float scale = 0.05;
uniform float bands : hint_range(1.0, 8.0) = 3.0;
uniform vec4 tint : source_color = vec4(1.0);

varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv;
	if (abs(wnor.y) > 0.72) {
		uv = wpos.xz;
	} else if (abs(wnor.x) > 0.72) {
		uv = wpos.zy;
	} else {
		uv = wpos.xy;
	}
	ALBEDO = texture(marble_tex, uv * scale).rgb * tint.rgb;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float b = floor(ndl * bands) / bands;
	b = max(b, 0.42);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
}
