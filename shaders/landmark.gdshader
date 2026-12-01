shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 地标：金属/玻璃走真实高光，石材在背光面仍保持石灰岩的亮度。
// 自发光跟全局 tod_lamp 走：白天几乎不亮，日落渐起，夜晚才进辉光。
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.5;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy : hint_range(0.0, 16.0) = 0.0;
global uniform float tod_lamp;

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	float glow = clamp((tod_lamp - 0.2) / 3.6, 0.0, 1.0);
	EMISSION = emission * emission_energy * mix(0.06, 0.85, glow);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// 石材补一点向阳色，免得北立面只剩天光蓝；金属少补，对比还在。
	float fill = mix(0.26, 0.04, metallic);
	float wrapped = clamp(ndl * (1.0 - fill) + fill, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrapped;

	vec3 h = normalize(LIGHT + VIEW);
	float shin = mix(10.0, 88.0, 1.0 - roughness);
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), shin);
	float spec_amt = spec * (1.0 - roughness) * mix(0.22, 1.0, metallic);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * spec_amt;
}
