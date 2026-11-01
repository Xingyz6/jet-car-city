shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// 带贴图的三阶卡通着色：给 Kenney 低模用（共用 512×512 colormap 图集）
// 每实例可单独染色：MeshInstance3D.set_instance_shader_parameter("tint", Color)

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
instance uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float bands : hint_range(1.0, 8.0) = 3.0;
uniform float brightness : hint_range(0.5, 1.5) = 1.0;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * tint.rgb * brightness;
	ALBEDO = c;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float b = floor(ndl * bands) / bands;
	b = max(b, 0.34);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
}
