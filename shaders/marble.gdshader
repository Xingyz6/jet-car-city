shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// 大理石：三平面映射 + 真实高光（凯旋门在夕阳和 SSR 下能吃到反射）

uniform sampler2D marble_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float scale = 0.05;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.38;
uniform float metallic : hint_range(0.0, 1.0) = 0.02;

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
	vec3 tex = texture(marble_tex, uv * scale).rgb;
	float vein = smoothstep(0.35, 0.75, tex.r);
	ALBEDO = tex * tint.rgb * mix(0.92, 1.05, vein);
	ROUGHNESS = mix(roughness + 0.12, roughness, vein);
	METALLIC = metallic;
}
