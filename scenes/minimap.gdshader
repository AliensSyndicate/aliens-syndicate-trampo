shader_type canvas_item;
// The streets around the car, turned so that ahead is up, clipped to a rounded hexagon
// matching the HUD driving buttons.
uniform sampler2D streets: filter_linear, repeat_disable;
// Metres: side of the square the texture covers, and from the centre to the rim.
uniform float span;
uniform float reach;
// How far below the centre the car stands, as a fraction of the radius.
uniform float low;
uniform float tilt = 0.065;
uniform vec2 here;
uniform vec2 ahead = vec2(0.0,-1.0);
uniform vec4 road: source_color;
uniform vec4 back: source_color;

// Signed distance to a hexagon with softly rounded corners.
float sd_hexagon(vec2 p, float r) {
	const vec3 k = vec3(-0.866025404, 0.5, 0.577350269);
	p = abs(p);
	p -= 2.0 * min(dot(k.xy, p), 0.0) * k.xy;
	p -= vec2(clamp(p.x, -k.z * r, k.z * r), r);
	return length(p) * sign(p.y);
}

void fragment() {
	vec2 at = UV*2.0-1.0;
	vec2 right = vec2(-ahead.y,ahead.x);
	vec2 place = here+(right*at.x+ahead*(low-at.y))*reach;
	float street = texture(streets,place/span+0.5).r;
	COLOR = mix(back,road,street);
	// Rotate only the clipping hexagon so it aligns with the tilted bezel.
	float c = cos(-tilt);
	float s = sin(-tilt);
	vec2 rot_at = vec2(at.x*c - at.y*s, at.x*s + at.y*c);
	float d = sd_hexagon(vec2(rot_at.y, rot_at.x), 0.64) - 0.19;
	COLOR.a *= 1.0 - smoothstep(-0.025, 0.005, d);
}
