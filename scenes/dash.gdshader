shader_type canvas_item;
// Two rows of leaning segments matching the white + ink + teal + yellow + coral palette:
// speed above (white -> solar yellow -> coral red), nitro below (electric teal).
const float COUNT = 24.0;
const float LEAN = 0.24;
const float FULL = 0.80;
uniform vec2 size = vec2(300.0,42.0);
// Height of the upper row, and where the lower one starts.
uniform float upper = 20.0;
uniform float lower = 28.0;
uniform float nitro_cols = 24.0;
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
	float in_cell = smoothstep(0.0,soft,f)*(1.0-smoothstep(1.0-soft,1.0,f));
	float row_y = below ? (p.y-lower)/(size.y-lower) : p.y/upper;
	float cols = below ? nitro_cols : COUNT;
	in_cell *= step(0.0,k)*step(k,cols-0.5)*float(below || p.y<upper);
	// Crisp jet-black ink border around each slanted segment.
	float edge = step(f,0.13) + step(0.87,f) + step(row_y,0.14) + step(0.86,row_y);
	float border = clamp(edge,0.0,1.0);
	float value = below ? nitro : speed;
	float lit = step(f,clamp(value*cols-k,0.0,1.0))*step(0.0001,value*cols-k);
	float part = (k+0.5)/cols;
	vec3 tint = part<0.55 ? vec3(0.973,0.980,0.988) : (part<0.80 ? vec3(1.0,0.831,0.149) : vec3(0.937,0.243,0.212));
	if (below) {
		// Electric turquoise-mint (#1ce8b5), brightening toward white while firing.
		tint = mix(vec3(0.110,0.910,0.710),vec3(0.88,1.0,0.96),firing*0.55);
		tint *= nitro<1.0 && firing<0.5 ? 0.62 : 1.0;
	}
	vec3 ink = vec3(0.063,0.075,0.098);
	vec3 fill = mix(vec3(0.063,0.075,0.098),tint,lit);
	vec3 rgb = mix(fill,ink,border*0.95);
	float alpha = mix(mix(0.46,1.0,lit),0.90,border)*in_cell;
	COLOR = vec4(rgb,alpha);
}
