shader_type canvas_item;
// Two rows of leaning segments: speed above, from green to red, and nitro below. The
// last segment that is lit fills up little by little.
const float COUNT = 24.0;
const float LEAN = 0.24;
const float FULL = 0.78;
uniform vec2 size = vec2(300.0,42.0);
// Height of the upper row, and where the lower one starts.
uniform float upper = 20.0;
uniform float lower = 28.0;
uniform float speed = 0.0;
uniform float nitro = 1.0;
uniform float firing = 0.0;

void fragment() {
	vec2 p = UV*size;
	bool below = p.y>=lower;
	float cell = (size.x-size.y*LEAN)/COUNT;
	float u = (p.x-(size.y-p.y)*LEAN)/cell;
	float k = floor(u);
	float f = (u-k)/FULL;
	float soft = 1.0/(cell*FULL);
	float inside = smoothstep(0.0,soft,f)*(1.0-smoothstep(1.0-soft,1.0,f));
	inside *= step(0.0,k)*step(k,COUNT-0.5)*float(below || p.y<upper);
	float value = below ? nitro : speed;
	float lit = step(f,clamp(value*COUNT-k,0.0,1.0))*step(0.0001,value*COUNT-k);
	float part = (k+0.5)/COUNT;
	vec3 tint = part<0.5 ? vec3(0.2,0.86,0.42) : (part<0.78 ? vec3(1.0,0.8,0.16) : vec3(1.0,0.27,0.2));
	if (below) {
		// Dimmer until it is full, when it can be used again.
		tint = mix(vec3(0.1,0.45,1.0),vec3(0.45,0.92,1.0),firing);
		tint *= nitro<1.0 && firing<0.5 ? 0.8 : 1.0;
	}
	COLOR = vec4(mix(vec3(0.067,0.082,0.16),tint,lit),mix(0.62,1.0,lit)*inside);
}
