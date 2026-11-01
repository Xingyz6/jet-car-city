shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float outline_width = 0.035;
uniform vec4 outline_color : source_color = vec4(0.07, 0.08, 0.11, 1.0);

void vertex() {
	VERTEX += NORMAL * outline_width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
