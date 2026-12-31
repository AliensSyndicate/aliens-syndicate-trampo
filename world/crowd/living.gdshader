shader_type spatial;
render_mode specular_disabled;
// One shader for every person and animal. Bones come from a texture with all
// the clips; colours from a table with one row per outfit.
const int ROWS = 2048;
const int STEP = 57;
uniform sampler2D bones : filter_nearest, repeat_disable;
uniform sampler2D looks : source_color, filter_nearest, repeat_disable;
uniform sampler2DArray pages : filter_linear_mipmap, repeat_disable;
varying flat vec3 first;
varying flat vec3 second;
varying flat vec3 third;
varying flat float layer;
// 1 where the page holds its own colours (the faces that came from VRoid).
varying flat float own;
// A supporter's shirt (see cast.gd): which, and the body it is on.
varying flat int shirt;
varying flat float tall;
varying vec3 rest;
varying vec2 trim;

mat4 bone(ivec2 at) {
	return mat4(texelFetch(bones, at, 0), texelFetch(bones, at+ivec2(1,0), 0), texelFetch(bones, at+ivec2(2,0), 0), vec4(0.0,0.0,0.0,1.0));
}

mat4 pose(float frame, ivec2 ids, float weight) {
	int f = int(frame+0.5);
	ivec2 at = ivec2((f/ROWS)*STEP, f%ROWS);
	mat4 m = bone(at+ivec2(ids.x*3,0));
	if (weight < 0.996) {
		m = m*weight+bone(at+ivec2(ids.y*3,0))*(1.0-weight);
	}
	return m;
}

void vertex() {
	// Instance data: frame, frame being left behind, how much of it remains (plus
	// the height above the ground, for the shadow), outfit (plus the body height).
	float left = fract(INSTANCE_CUSTOM.z);
	ivec2 ids = ivec2(COLOR.rg*255.0+0.5);
	mat4 m = pose(INSTANCE_CUSTOM.x, ids, COLOR.b);
	if (left > 0.0) {
		m = m*(1.0-left)+pose(INSTANCE_CUSTOM.y, ids, COLOR.b)*left;
	}
	rest = VERTEX;
	// Metres from the end of the sleeve and out from the neck: see importer.gd.
	trim = UV2;
	vec4 p = vec4(VERTEX,1.0);
	VERTEX = (p*m).xyz;
	// Hems and soles never cross the pavement.
	VERTEX.y = max(VERTEX.y,0.002);
	NORMAL = normalize((vec4(NORMAL,0.0)*m).xyz);
	int row = int(INSTANCE_CUSTOM.w+0.5);
	int kind = int(COLOR.a*255.0+0.5);
	shirt = kind == 2 ? row/1000 : 0;
	row %= 1000;
	// The height comes in the fraction, a quarter higher for who is seated.
	float part = INSTANCE_CUSTOM.w-floor(INSTANCE_CUSTOM.w+0.5);
	tall = (part > 0.24 ? part-0.25 : part)*10.0;
	tall = tall < 0.5 ? 1.7 : tall;
	own = kind == 8 ? 1.0 : 0.0;
	int region = kind == 8 ? 0 : kind*3;
	vec4 a = texelFetch(looks, ivec2(region,row), 0);
	first = a.rgb;
	second = texelFetch(looks, ivec2(region+1,row), 0).rgb;
	third = texelFetch(looks, ivec2(region+2,row), 0).rgb;
	layer = floor(a.a*255.0+0.5);
}

// Stripes standing on the body: how much of this point is stripe. Far away, when
// they are too thin to draw, their average.
float stripes(float x, float period, float width) {
	float u = x/period;
	float blur = fwidth(u);
	float from = abs(fract(u+0.5)-0.5);
	float on = 1.0-smoothstep(width*0.5/period-blur, width*0.5/period+blur, from);
	return mix(on, width/period, clamp(blur*2.0-0.5, 0.0, 1.0));
}

vec3 srgb(float r, float g, float b) {
	return pow(vec3(r,g,b)/255.0, vec3(2.2));
}

vec3 jersey() {
	vec3 white = srgb(240.0,240.0,238.0);
	vec3 black = srgb(20.0,20.0,22.0);
	vec3 red = srgb(205.0,20.0,32.0);
	float h = rest.y/tall;
	bool cuff = trim.x < 0.028;
	bool collar = trim.y < 0.020;
	// The notch of a polo collar, open at the front.
	float drop = 0.815-h;
	bool notch = rest.z > 0.0 && drop > 0.0 && drop < 0.045 && abs(abs(rest.x/tall)-(0.045-drop)*0.45) < 0.006;
	vec3 cloth;
	if (shirt == 1) {
		cloth = mix(black, white, stripes(rest.x+0.026, 0.052, 0.009));
		cloth = cuff || collar ? white : cloth;
	} else if (shirt == 2) {
		cloth = mix(srgb(8.0,78.0,44.0), white, stripes(rest.x+0.0525, 0.105, 0.022));
		cloth = cuff || collar || notch ? white : cloth;
	} else if (shirt == 3) {
		// Red, a white strip, black: on the body only, the sleeves are plain.
		cloth = trim.x < 0.22 ? white : h > 0.706 && h < 0.736 ? red : h > 0.666 && h < 0.695 ? black : white;
		// Collar and cuffs in two lines, red outside and black inside.
		cloth = cuff ? (trim.x < 0.014 ? black : red) : cloth;
		cloth = collar ? (trim.y < 0.010 ? black : red) : cloth;
		cloth = notch ? red : cloth;
	} else if (shirt == 4) {
		cloth = mix(black, white, stripes(rest.x, 0.160, 0.085));
		cloth = collar || cuff ? black : cloth;
		cloth = notch ? white : cloth;
	} else {
		cloth = srgb(253.0,213.0,0.0);
		cloth = cuff || collar ? srgb(8.0,104.0,46.0) : cloth;
	}
	return cloth;
}

void fragment() {
	// Page: light painted by hand, second colour, accent and warmth of the skin.
	vec4 page = texture(pages, vec3(UV,layer));
	vec3 base = mix(mix(first,second,page.g),third,page.b);
	base *= mix(vec3(1.0),vec3(1.0,0.50,0.42),page.a);
	base *= page.r*2.0;
	if (own > 0.5) {
		// Skin as a ratio to its tone, so that it takes the look's; the rest as drawn.
		base = page.a > 0.5 ? first*page.rgb*2.0 : page.rgb*page.rgb;
	}
	if (shirt > 0) {
		// Plain cloth: none of the print of whatever it covers.
		base = jersey();
	}
	ALBEDO = base;
	ROUGHNESS = 0.9;
}

// As in an anime: light and shade with a clear line between them, the shade a little
// warm on its edge, and a thin light along the side of the body that faces the sun.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.02, 0.10, facing)*ATTENUATION;
	float edge = lit*(1.0-lit)*4.0;
	float rim = smoothstep(0.62, 0.80, 1.0-max(dot(NORMAL, VIEW), 0.0))*smoothstep(0.0, 0.5, facing)*ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR/PI*(lit*0.66+edge*vec3(0.14,0.04,0.02)+rim*0.22);
}
