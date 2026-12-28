shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;
// Soft shape on the pavement, stretched away from the sun. It receives the same
// data as the person above it and works out the rest here.
uniform vec2 sun = vec2(0.37,-0.6);
uniform float range = 45.0;
varying flat float strength;

void vertex() {
	float lift = floor(INSTANCE_CUSTOM.z)/32.0;
	float kind = INSTANCE_CUSTOM.w-floor(INSTANCE_CUSTOM.w+0.5);
	bool seat = kind>0.24;
	float size = (seat ? kind-0.25 : kind)*3.6;
	vec3 at = MODEL_MATRIX[3].xyz;
	float slope = MODEL_MATRIX[2].y*MODEL_MATRIX[2].z-MODEL_MATRIX[0].y*MODEL_MATRIX[2].x;
	vec2 cross_way = vec2(sun.y,-sun.x)*(seat ? 0.42 : min(0.27+lift*0.1,0.5))/0.705;
	vec2 flat_at = sun*(size+lift)+cross_way*VERTEX.x+sun*(size/0.705+0.28)*VERTEX.z;
	vec3 p = at+vec3(flat_at.x,slope*flat_at.y-lift+0.045,flat_at.y);
	strength = 0.62*clamp(1.0-lift*0.14,0.0,1.0)*clamp((range-distance(at,CAMERA_POSITION_WORLD))/8.0,0.0,1.0);
	VERTEX = (VIEW_MATRIX*vec4(strength>0.0 ? p : at,1.0)).xyz;
}

void fragment() {
	vec2 at = UV*2.0-1.0;
	float edge = clamp(1.0-dot(at,at),0.0,1.0);
	ALBEDO = vec3(0.05,0.07,0.14);
	ALPHA = edge*edge*(3.0-2.0*edge)*strength;
}
