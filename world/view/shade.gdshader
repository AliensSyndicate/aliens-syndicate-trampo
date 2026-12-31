shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled;
// Grounded contact AO skirt under every vehicle, deepening beyond real shadow range.
uniform float from = 0.0;
varying flat float strength;

void vertex() {
	float dist = distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
	strength = mix(0.56,0.74,smoothstep(from-10.0,from,dist));
}

void fragment() {
	vec2 at = abs(UV*2.0-1.0);
	vec2 edge = 1.0-smoothstep(vec2(0.50,0.68),vec2(1.0),at);
	ALBEDO = vec3(0.02,0.02,0.03);
	ALPHA = edge.x*edge.y*strength;
}
