shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 blur_vector = vec2(0.0, 0.0);
uniform float radial_strength : hint_range(0.0, 0.04) = 0.0;

void fragment() {
	vec2 dir = blur_vector + (SCREEN_UV - vec2(0.5)) * radial_strength;
	float mag = length(dir);
	if (mag < 0.0002) {
		COLOR = texture(screen_tex, SCREEN_UV);
	} else {
		vec2 clamped = dir * min(mag, 0.028) / mag;
		vec4 acc = vec4(0.0);
		const int SAMPLES = 7;
		for (int i = 0; i < SAMPLES; i++) {
			float t = (float(i) / float(SAMPLES - 1)) - 0.5;
			acc += texture(screen_tex, clamp(SCREEN_UV + clamped * t, vec2(0.001), vec2(0.999)));
		}
		COLOR = acc / float(SAMPLES);
	}
}
