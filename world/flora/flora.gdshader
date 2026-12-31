shader_type spatial;
// Trees, bushes and grass of the kit of Quaternius, near the camera. Colour of the
// vertex: foliage, shade of the leaves (a quarter of 1.25), how much the wind moves it.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_enable;

// How hard it blows, and how wet everything is: see world/weather.gd.
global uniform float wind;
global uniform float street_wet;

void vertex() {
	vec3 place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = COLOR.b * (0.04 + 0.16 * wind);
	float beat = TIME * (1.3 + 1.6 * wind) + place.x * 0.21 + place.z * 0.17;
	VERTEX.x += sin(beat) * sway + sin(beat * 2.7 + place.y * 1.9) * sway * 0.25;
	VERTEX.z += cos(beat * 0.8) * sway * 0.7;
}

void fragment() {
	// A card of leaves is lit the same from both sides.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec4 paint = texture(picture, UV);
	float leaf = step(0.5, COLOR.r);
	vec3 tone = paint.rgb;
	if (leaf > 0.5) {
		tone = mix(tone, vec3(dot(tone, vec3(0.3, 0.6, 0.1))), 0.1) * (COLOR.g * 1.25);
	}
	ALBEDO = tone * (1.0 - 0.22 * street_wet);
	ROUGHNESS = mix(0.9, 0.42, street_wet);
	SPECULAR = mix(0.15, 0.45, street_wet);
	// The bark has no holes, whatever its picture says.
	ALPHA = max(paint.a, 1.0 - leaf);
	// Only leaves that all but touch the camera open up: skip dither math past 4.5 m.
	float dist_sq = dot(VERTEX, VERTEX);
	if (leaf > 0.5 && dist_sq < 20.25) {
		float near = smoothstep(2.0, 4.5, sqrt(dist_sq));
		float grain = fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.0058))));
		ALPHA *= step(grain, near + 0.001);
	}
	ALPHA_SCISSOR_THRESHOLD = 0.4;
}
