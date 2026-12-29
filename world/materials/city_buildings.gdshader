shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// The buildings. Every corner brings the paint of its house (COLOR.rgb), the piece that
// it is made of (COLOR.a, see world/roads/fronts.gd) and where on it (UV). The pieces are
// the layers of two textures made by art/fachadas/src/kit.py:
//   cor     colour, and how much of the paint of the house shows
//   relevo  relief to the right and upwards, roughness, and glass

uniform sampler2DArray cor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relevo : filter_linear_mipmap, repeat_enable;
// What windows mirror, there being no reflections in the scene on most phones.
uniform vec3 sky_low : source_color = vec3(0.93, 0.90, 0.84);
uniform vec3 sky_high : source_color = vec3(0.42, 0.66, 0.92);
uniform vec3 street : source_color = vec3(0.30, 0.32, 0.36);
// Relief is only worked out up to here, in metres.
uniform float relief_reach = 70.0;

varying flat float piece;
varying flat vec3 tint;
varying vec3 up;

void vertex() {
	piece = floor(COLOR.a * 255.0 + 0.5);
	tint = COLOR.rgb;
	up = (VIEW_MATRIX * vec4(abs(NORMAL.y) > 0.7 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0), 0.0)).xyz;
}

void fragment() {
	vec3 at = vec3(UV, piece);
	vec4 c = texture(cor, at);
	vec4 r = texture(relevo, at);
	vec3 paint = c.rgb * mix(vec3(1.0), tint, c.a);
	vec3 n = normalize(NORMAL);
	float near = 1.0 - smoothstep(relief_reach * 0.5, relief_reach, length(VERTEX));
	if (near > 0.0) {
		vec2 lean = (r.xy * 2.0 - 1.0) * near;
		vec3 high = normalize(up);
		n = normalize(n + cross(high, n) * lean.x + high * lean.y);
		NORMAL = n;
	}
	float glass = r.a;
	if (glass > 0.05) {
		vec3 away = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
		vec3 mirrored = away.y > 0.0 ? mix(sky_low, sky_high, clamp(away.y * 1.7, 0.0, 1.0)) : mix(sky_low, street, clamp(-away.y * 6.0, 0.0, 1.0));
		float much = glass * (0.14 + 0.62 * pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0));
		paint *= 1.0 - much;
		EMISSION = mirrored * much * 0.85;
	}
	ALBEDO = paint;
	ROUGHNESS = r.b;
	SPECULAR = 0.35;
}
