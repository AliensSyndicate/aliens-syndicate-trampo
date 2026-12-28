shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D reflection_tex : source_color, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 base_tint : source_color = vec4(0.14, 0.28, 0.36, 1.0);
uniform float distortion : hint_range(0.0, 0.05) = 0.012;
uniform float reflectivity : hint_range(0.0, 1.0) = 0.85;
uniform float wave_speed : hint_range(0.0, 0.5) = 0.05;

void fragment() {
	vec2 uv_a = UV * 6.0 + vec2(TIME * wave_speed, TIME * wave_speed * 0.6);
	vec2 uv_b = UV * 11.0 - vec2(TIME * wave_speed * 0.8, TIME * wave_speed * 0.4);
	float n1 = texture(noise_tex, uv_a).r;
	float n2 = texture(noise_tex, uv_b).r;
	vec2 ripple = vec2(n1 - 0.5, n2 - 0.5) * distortion;

	// Sample mirrored planar reflection viewport using flipped X screen UV.
	vec2 refl_uv = clamp(vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + ripple, vec2(0.002), vec2(0.998));
	vec3 refl = texture(reflection_tex, refl_uv).rgb;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float mix_f = clamp(mix(0.35, reflectivity, fresnel), 0.0, 1.0);
	ALBEDO = mix(base_tint.rgb, refl, mix_f);
	ROUGHNESS = 0.08 + abs(n1 - n2) * 0.08;
	METALLIC = 0.05;
	CLEARCOAT = 0.9;
	CLEARCOAT_ROUGHNESS = 0.06;
	NORMAL_MAP = vec3(0.5 + ripple.x * 8.0, 0.5 + ripple.y * 8.0, 1.0);
}
