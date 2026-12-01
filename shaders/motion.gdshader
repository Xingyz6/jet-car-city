shader_type canvas_item;
// 速度感：径向动态模糊 + 四周速度线。中心保持清楚，HUD 画在更高的层上所以不会被糊到。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 radial = uv - vec2(0.5);
	vec3 col = texture(screen_tex, uv).rgb;
	if (amount > 0.02) {
		vec2 step_uv = radial * amount * 0.028;
		col += texture(screen_tex, uv - step_uv).rgb;
		col += texture(screen_tex, uv - step_uv * 2.0).rgb;
		col += texture(screen_tex, uv - step_uv * 3.2).rgb;
		col += texture(screen_tex, uv + step_uv * 0.6).rgb;
		col /= 5.0;
		float dist = length(radial * vec2(1.5, 1.0));
		float across = atan(radial.y, radial.x) * 18.0;
		float id = floor(across);
		float n = hash(id + floor(TIME * 16.0));
		float band = smoothstep(0.42, 0.02, abs(fract(across) - 0.5));
		float line = band * step(0.78, n) * amount * smoothstep(0.12, 0.38, dist);
		col += vec3(0.85, 0.94, 1.0) * line * 0.55;
	}
	COLOR = vec4(col, 1.0);
}
