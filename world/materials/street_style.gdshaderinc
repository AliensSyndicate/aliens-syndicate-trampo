// The pavement and the kerb of the look of world/scenery.gd, the same for both street
// shaders. kerb_map has, a metre to a pixel, how far into a block that place is.
uniform float look_on = 0.0;
uniform sampler2D kerb_map : filter_linear, repeat_disable;

float kerb_depth(vec2 p) {
	return textureLod(kerb_map, p / 1600.0 + 0.5, 0.0).r;
}

// The sloped face of the kerb, the stones on top of it, and big slabs from there on. fw
// is how many metres a pixel covers: what is finer than that fades instead of shimmering.
// BEVEL is as wide as the face in world/roads/paving.gd.
const float BEVEL = 0.35;

vec3 street_stone(vec2 p, float fw) {
	float d = kerb_depth(p);
	vec2 n = vec2(kerb_depth(p + vec2(1.0, 0.0)) - kerb_depth(p - vec2(1.0, 0.0)),
			kerb_depth(p + vec2(0.0, 1.0)) - kerb_depth(p - vec2(0.0, 1.0)));
	// Far from every kerb, and where two meet, the pattern follows the map.
	n = (d < 6.0 && length(n) > 0.6) ? normalize(n) : vec2(0.0, 1.0);
	float along = d < 6.0 ? dot(p, vec2(-n.y, n.x)) : p.x;
	float across = d < 6.0 ? d - 0.75 : p.y;
	float soft = clamp(fw, 0.008, 0.3);
	float grain = fract(sin(dot(floor(p * 6.0), vec2(12.9898, 78.233))) * 43758.5453);
	float fine = 1.0 - smoothstep(0.03, 0.16, soft);

	// Slabs, each row shifted from the one beside it.
	vec2 s = vec2(along, across) / vec2(1.2, 1.0);
	s.x += mod(floor(s.y), 2.0) * 0.5;
	vec2 to = min(fract(s), 1.0 - fract(s)) * vec2(1.2, 1.0);
	float gap = 1.0 - smoothstep(0.018, 0.018 + soft, min(to.x, to.y));
	float shade = fract(sin(dot(floor(s), vec2(41.3, 17.9))) * 9631.7);
	vec3 colour = vec3(0.56, 0.52, 0.47) * (0.94 + 0.10 * shade + (grain - 0.5) * 0.05 * fine);
	colour *= 1.0 - 0.28 * gap;

	// The kerb: long stones. Their face is darker than their top, and the edge between
	// the two catches the sun.
	if (d < 0.75) {
		float joint = min(fract(along / 0.95), 1.0 - fract(along / 0.95)) * 0.95;
		float cut = 1.0 - smoothstep(0.03, 0.03 + soft, joint);
		float seam = 1.0 - smoothstep(0.035, 0.035 + soft, abs(d - 0.70));
		vec3 top = vec3(0.68, 0.62, 0.54);
		vec3 face = vec3(0.30, 0.28, 0.29);
		colour = mix(face, top, smoothstep(BEVEL - soft, BEVEL + soft, d));
		colour *= 0.96 + (grain - 0.5) * 0.06 * fine;
		colour *= 1.0 + 0.25 * (1.0 - smoothstep(0.05, 0.05 + soft, abs(d - BEVEL - 0.05)));
		colour *= 1.0 - 0.36 * max(cut, seam);
		// Subtle contact occlusion where kerb meets asphalt.
		colour *= 1.0 - 0.28 * (1.0 - smoothstep(0.02, 0.10, d));
	}
	return colour;
}
