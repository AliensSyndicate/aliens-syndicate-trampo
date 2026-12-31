shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec4 tint_base : source_color = vec4(0.18, 0.62, 0.98, 0.72);
uniform vec4 tint_tip : source_color = vec4(0.98, 1.0, 1.0, 0.98);
varying float v_height;
varying float v_phase;

void vertex() {
	v_height = UV.y;
	vec3 world_o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Gentle wave rhythm cascading smoothly down the central promenade
	float phase = INSTANCE_CUSTOM.x * 6.28318 + world_o.z * 0.16;
	v_phase = phase;
	float pulse = 0.66 + 0.34 * sin(TIME * 2.2 + phase);
	float shimmer = 0.94 + 0.06 * sin(TIME * 12.0 + phase * 3.0);
	VERTEX.y *= pulse * shimmer;
	// Slender crystal column with airy sparkling spray flare at tip
	float flare = mix(0.88, 1.55, smoothstep(0.50, 1.0, v_height));
	VERTEX.xz *= flare * (0.94 + 0.08 * sin(TIME * 9.0 + phase));
}

void fragment() {
	// Crisp sparkling upward-rushing spray streaks legible against warm travertine
	float stream = 0.48 + 0.52 * sin(UV.y * 30.0 - TIME * 16.0 + v_phase * 2.5);
	float foam = smoothstep(0.35, 1.0, v_height) * (0.65 + 0.35 * sin(UV.x * 18.0 + TIME * 10.0));
	float rim = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 0.65);
	vec3 col = mix(tint_base.rgb, tint_tip.rgb, clamp(foam + stream * 0.42, 0.0, 1.0));
	float alpha = rim * mix(0.68, 0.94, stream) * (1.0 - smoothstep(0.86, 1.0, v_height));
	ALBEDO = col;
	ALPHA = alpha;
}
