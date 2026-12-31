// The inside of the tunnels, lit by the shader itself: no real lamp is needed on a phone.
// UV: metres along; on the walls how high, on the vault how far from the middle.
// UV2: metres to the nearest mouth, and the kind of face (see world/tunnels.gd).
shader_type spatial;
render_mode unshaded, cull_disabled;

varying float fade;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
			mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float kind = floor(UV2.y + 0.5);
	float along = UV.x;
	// How much a lamp is beside this place: one every 6 m.
	float lamp = 0.5 + 0.5 * cos(TAU * (along - 3.0) / 6.0);
	float day = 1.0 - smoothstep(0.0, 26.0, UV2.x);
	float fw = max(fwidth(UV.x), fwidth(UV.y));
	vec3 col = COLOR.rgb;
	float shine = 0.0;
	if (kind == 0.0) {
		vec2 cell = floor(UV / 0.3);
		vec2 in_tile = fract(UV / 0.3);
		// Hills of light blue, in steps of whole tiles.
		float x = cell.x * 0.3;
		float hill = 1.9 + 0.55 * sin(x * 0.42) + 0.25 * sin(x * 1.13 + 1.7);
		bool low = cell.y * 0.3 < floor(hill / 0.3) * 0.3;
		col = low ? vec3(0.44, 0.62, 0.82) : vec3(0.07, 0.17, 0.52);
		col *= 0.9 + 0.2 * hash(cell);
		if (hash(floor(cell / 2.0) + 7.0) > 0.95 && hash(cell + 3.0) > 0.72) {
			col = vec3(0.86, 0.14, 0.16);
		}
		vec2 edge = min(in_tile, 1.0 - in_tile);
		float grout = 1.0 - smoothstep(0.03, 0.03 + fw / 0.3, min(edge.x, edge.y));
		float near = 1.0 - smoothstep(0.02, 0.15, fw);
		col = mix(col, low ? vec3(0.66, 0.74, 0.86) : vec3(0.04, 0.08, 0.26), grout * near * 0.8);
		// A bevel that catches the light at the top of each tile.
		col += near * 0.09 * smoothstep(0.7, 0.93, in_tile.y);
		col *= 0.78 + 0.22 * smoothstep(0.0, 3.2, UV.y) + 0.1 * lamp;
		shine = pow(lamp, 6.0) * smoothstep(1.9, 2.6, UV.y) * (1.0 - smoothstep(2.6, 3.2, UV.y)) * 0.35;
	} else if (kind == 1.0) {
		float paint = noise(vec2(along * 0.6, UV.y * 1.1)) * 0.6 + noise(vec2(along * 1.9, UV.y * 4.0)) * 0.4;
		col = mix(vec3(0.27, 0.24, 0.36), vec3(0.38, 0.33, 0.42), paint);
		// Light spreads over the vault from each row of lamps.
		float beside = exp(-abs(abs(UV.y) - 2.9) * 0.75);
		col += vec3(0.30, 0.25, 0.23) * beside * (0.1 + 0.9 * pow(lamp, 2.0));
		col *= 0.85 + 0.15 * smoothstep(0.0, 1.2, abs(UV.y));
	} else if (kind == 2.0) {
		float block_edge = abs(fract(along / 3.0) - 0.5) * 3.0;
		bool black = (UV.y > 0.24 && UV.y < 0.42) || (UV.y > 0.58 && UV.y < 0.76);
		col = black ? vec3(0.09, 0.08, 0.13) : vec3(0.98, 0.70, 0.10);
		col *= 0.86 + 0.28 * noise(vec2(along * 2.2, UV.y * 6.0));
		col *= 1.0 - 0.45 * smoothstep(1.47, 1.5, block_edge);
		col *= 0.8 + 0.2 * smoothstep(0.0, 0.5, UV.y) + 0.08 * lamp;
		shine = UV.y > 0.97 ? 0.18 : 0.0;
	} else if (kind == 4.0) {
		col = vec3(1.0, 0.97, 0.92);
	} else {
		col *= 0.88 + 0.16 * lamp;
	}
	col += shine * vec3(0.8, 0.85, 1.0);
	// The warm evening that comes in at the mouths.
	if (kind != 4.0) {
		col *= mix(vec3(1.0), vec3(1.2, 1.02, 0.82), day);
		col += vec3(0.04, 0.02, 0.0) * day;
	}
	ALBEDO = pow(clamp(col, 0.0, 1.0), vec3(2.2)) * (kind == 4.0 ? 1.8 : 1.0);
}
