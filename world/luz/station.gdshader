// Toon paint of the Estação da Luz and of its train. COLOR is the paint, UV metres along
// and up, UV2.x the kind of face (see world/luz/brush.gd). Nothing is drawn outside
// [west, east]: that is how the train goes into the tunnels.
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

uniform float west = -100000.0;
uniform float east = 100000.0;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// 1 on the joint of a grid of this size, fading out before it would flicker.
float joint(vec2 at, vec2 size, float thick) {
	vec2 d = min(fract(at / size), 1.0 - fract(at / size)) * size;
	vec2 w = fwidth(at);
	vec2 l = 1.0 - smoothstep(vec2(thick) - w, vec2(thick) + w, d);
	return max(l.x, l.y) * (1.0 - smoothstep(0.3, 1.2, max(w.x, w.y) / min(size.x, size.y) * 3.0));
}

void fragment() {
	if (place.x < west || place.x > east) {
		discard;
	}
	int kind = int(UV2.x + 0.5);
	vec3 col = COLOR.rgb;
	float shine = 0.06;
	if (kind == 1) { // brick
		vec2 at = UV + vec2(mod(floor(UV.y / 0.45), 2.0) * 0.55, 0.0);
		col *= 0.9 + 0.2 * hash(floor(at / vec2(1.1, 0.45)));
		col = mix(col, vec3(0.93, 0.74, 0.55), 0.55 * joint(at, vec2(1.1, 0.45), 0.035));
	} else if (kind == 2) { // stone courses
		col *= 1.0 - 0.14 * joint(UV, vec2(2.4, 0.9), 0.04);
	} else if (kind == 3) { // glass with mullions
		col = mix(col, vec3(0.75, 0.86, 1.0), 0.35 * smoothstep(0.55, 0.95, sin((UV.x + UV.y * 1.4) * 0.22)));
		col = mix(col, vec3(0.22, 0.17, 0.18), joint(UV, vec2(1.3, 1.6), 0.07));
		shine = 0.18;
	} else if (kind == 4) { // lit
		shine = 0.75;
	} else if (kind == 5) { // slate outside, wooden planks inside
		if (FRONT_FACING) {
			col *= 1.0 - 0.25 * joint(UV, vec2(1.5, 2.6), 0.06);
		} else {
			col = vec3(0.62, 0.36, 0.17) * (0.85 + 0.3 * hash(vec2(floor(UV.y / 0.5), 3.0)));
			shine = 0.22;
		}
	} else if (kind == 6) { // gravel
		col *= 0.75 + 0.5 * hash(floor(UV * 5.0));
	} else if (kind == 7) { // floor tiles
		col *= 1.0 - 0.18 * joint(UV, vec2(1.2, 1.2), 0.025);
	} else if (kind == 8) { // the dark of a tunnel
		col = vec3(0.025, 0.02, 0.05);
		shine = 0.0;
	}
	vec3 linear = pow(col, vec3(2.2));
	// The train fades into the dark at a mouth.
	float dark = smoothstep(0.0, 5.0, min(place.x - west, east - place.x));
	linear *= mix(0.08, 1.0, dark);
	ALBEDO = linear;
	EMISSION = linear * shine * dark;
	ROUGHNESS = 0.85;
	if (kind == 8) {
		ALBEDO = vec3(0.0);
		EMISSION = linear;
	}
}
