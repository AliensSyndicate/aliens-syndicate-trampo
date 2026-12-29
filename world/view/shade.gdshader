shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled;
// Soft dark patch under a vehicle, where the sun of the profile casts no real shadow.
uniform float from = 0.0;
varying flat float strength;

void vertex() {
	strength = 0.55*smoothstep(from-8.0,from,distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD));
}

void fragment() {
	vec2 at = abs(UV*2.0-1.0);
	vec2 edge = 1.0-smoothstep(vec2(0.62,0.78),vec2(1.0),at);
	ALBEDO = vec3(0.05,0.07,0.14);
	ALPHA = edge.x*edge.y*strength;
}
