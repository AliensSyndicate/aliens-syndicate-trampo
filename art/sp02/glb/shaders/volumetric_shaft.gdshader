shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 ray_color : source_color = vec4(1.0, 0.90, 0.68, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.16;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void fragment() {
	float v_fade = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.12, UV.y);
	float edge_fade = pow(abs(dot(NORMAL, VIEW)), 1.6);
	float shimmer = 0.65 + 0.35 * texture(noise_tex, vec2(UV.x * 2.0 + TIME * 0.015, UV.y * 1.5 - TIME * 0.025)).r;
	float alpha = v_fade * edge_fade * shimmer * intensity;
	ALBEDO = ray_color.rgb;
	ALPHA = clamp(alpha, 0.0, 0.45);
}
