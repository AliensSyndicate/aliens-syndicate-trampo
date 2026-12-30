shader_type spatial;
// Trees far away: two crossed cards with the picture of the whole tree. A MultiMesh
// says in its custom data which column of the picture each one shows.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;

global uniform float street_wet;

varying flat float column;

void vertex() {
	column = INSTANCE_CUSTOM.r;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 paint = texture(picture, UV + vec2(column, 0.0));
	ALBEDO = paint.rgb * (1.0 - 0.22 * street_wet);
	ROUGHNESS = 0.95;
	ALPHA = paint.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
