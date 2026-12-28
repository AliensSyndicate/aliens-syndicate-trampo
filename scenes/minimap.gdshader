shader_type canvas_item;
// The streets around the car, turned so that ahead is up, inside a soft circle.
uniform sampler2D streets: filter_linear, repeat_disable;
// Metres: side of the square the texture covers, and from the centre to the rim.
uniform float span;
uniform float reach;
// How far below the centre the car stands, as a fraction of the radius.
uniform float low;
uniform vec2 here;
uniform vec2 ahead = vec2(0.0,-1.0);
uniform vec4 road: source_color;
uniform vec4 back: source_color;

void fragment() {
	vec2 at = UV*2.0-1.0;
	vec2 right = vec2(-ahead.y,ahead.x);
	vec2 place = here+(right*at.x+ahead*(low-at.y))*reach;
	float street = texture(streets,place/span+0.5).r;
	COLOR = mix(back,road,street);
	COLOR.a *= 1.0-smoothstep(0.86,1.0,length(at));
}
