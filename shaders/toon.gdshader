shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float bands : hint_range(1.0, 8.0) = 3.0;
uniform float brightness : hint_range(0.5, 1.5) = 1.0;

void fragment() {
	ALBEDO = albedo_color.rgb * brightness;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float b = floor(ndl * bands) / bands;
	b = max(b, 0.32);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * b;
}
