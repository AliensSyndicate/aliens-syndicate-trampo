shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// The buildings. Every corner brings the paint of its house (COLOR.rgb), the piece that
// it is made of (COLOR.a, see world/roads/fronts.gd) and where on it (UV). The pieces are
// the layers of two textures made by art/fachadas/src/kit.py:
//   cor     colour, and how much of the paint of the house shows
//   relevo  relief to the right and upwards, roughness, and glass

uniform sampler2DArray cor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray relevo : filter_linear_mipmap, repeat_enable;
// What windows mirror, reacting smoothly to weather & afternoon sun angle.
global uniform float street_wet;
uniform vec3 sky_low : source_color = vec3(0.82, 0.80, 0.76);
uniform vec3 sky_high : source_color = vec3(0.14, 0.36, 0.70);
uniform vec3 street : source_color = vec3(0.18, 0.17, 0.16);
// Relief is only worked out up to here, in metres.
uniform float relief_reach = 95.0;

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
	vec3 paint = c.rgb * mix(vec3(1.0), tint, c.a) * vec3(0.88, 0.83, 0.77);
	vec3 n = normalize(NORMAL);
	vec2 lean_raw = r.xy * 2.0 - 1.0;
	float near = 1.0 - smoothstep(relief_reach * 0.5, relief_reach, length(VERTEX));
	// Analytic crevice AO from relief gradient: darkens window sills, frames, and recesses.
	float crevice_ao = 1.0 - clamp(length(lean_raw) * 0.22, 0.0, 0.22) * (0.4 + 0.6 * near);
	paint *= crevice_ao;
	if (near > 0.0) {
		vec2 lean = lean_raw * near;
		vec3 high = normalize(up);
		n = normalize(n + cross(high, n) * lean.x + high * lean.y);
		NORMAL = n;
	}
	float glass = r.a;
	vec3 emit = vec3(0.0);
	vec3 sun_dir = normalize(vec3(-0.4176, 0.6157, 0.6682));
	if (glass > 0.05) {
		vec3 away = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz);
		vec3 low_c = mix(sky_low, vec3(0.68, 0.70, 0.74), street_wet * 0.75);
		vec3 high_c = mix(sky_high, vec3(0.38, 0.44, 0.52), street_wet * 0.75);
		vec3 mirrored = away.y > 0.0 ? mix(low_c, high_c, clamp(away.y * 1.65, 0.0, 1.0)) : mix(low_c, street, clamp(-away.y * 5.0, 0.0, 1.0));
		float glint = pow(max(dot(away, sun_dir), 0.0), 34.0) * (1.0 - street_wet * 0.8);
		float much = glass * (0.20 + 0.60 * pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0));
		paint *= 1.0 - much * 0.82;
		emit = (mirrored * much * 0.68) + vec3(1.0, 0.90, 0.68) * glint * glass * 1.15;
	}
	// Subtle simulated atmospheric sun-scatter rim on facades facing toward the sun.
	float sun_rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.5) * max(dot(normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz), sun_dir), 0.0);
	emit += vec3(1.0, 0.90, 0.72) * sun_rim * 0.09 * (1.0 - street_wet * 0.85);
	ALBEDO = paint;
	ROUGHNESS = mix(r.b, max(0.08, r.b * 0.55), street_wet);
	SPECULAR = mix(0.38, 0.68, glass);
	EMISSION = emit;
}
