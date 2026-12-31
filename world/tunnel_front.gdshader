// Fronts, islands and walls of the open cuts: painted plaster in the sun, with the
// soft shade of leaves that the reference has.
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

varying vec3 place;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col = COLOR.rgb;
	col *= 0.76 + 0.14 * (noise(place * 0.9) * 0.65 + noise(place * 4.0) * 0.35);
	// Shade of leaves: small spots, only under where a crown would be.
	float leaves = noise(place * 3.2) * 0.65 + noise(place * 6.5) * 0.35;
	float crown = smoothstep(0.55, 0.75, noise(place * 0.3));
	col *= mix(vec3(1.0), vec3(0.91, 0.88, 0.94), smoothstep(0.50, 0.60, leaves) * crown);
	ALBEDO = pow(clamp(col, 0.0, 1.0), vec3(2.2));
	ROUGHNESS = 0.85;
}
