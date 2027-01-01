shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_asphalt : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_walk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_paulista_walk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_se_walk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// The pavements are three of the pieces of art/fachadas/src/kit.py, eight metres wide.
uniform sampler2DArray tex_floor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
const float FLOOR_PATTERN = 32.0;
const float FLOOR_STEPS = 33.0;
const float FLOOR_SLABS = 34.0;
// The squares of the whole map from above: red, how far into a bed of grass, and green,
// how far into the round place with a pattern. See world/roads/gardens.gd.
uniform sampler2D gardens : filter_linear, repeat_disable;
const float MAP = 2000.0;
// How wet the street is (0..1) and active rain ripple intensity (0..1): see world/weather.gd.
global uniform float street_wet;
uniform float rain_ripples : hint_range(0.0, 1.0) = 0.0;
// The sidewalks and slabs are light, and the sun is strong: this keeps their drawing.
const vec3 SUNNY = vec3(0.74, 0.67, 0.58);
const vec3 STONE = vec3(0.64, 0.57, 0.49);

// The look of world/scenery.gd. rail_decks has, a metre to a pixel, the height plus 100
// of the deck whose wall gives way to a railing.
#include "street_style.gdshaderinc"
uniform sampler2D rail_decks : filter_nearest, repeat_disable;
varying vec3 v_world_pos;
varying vec3 v_world_nor;
// The colour of the mesh is the same in all of a triangle, so what it stands for is worked
// out for its corners, and each pixel reads only the textures of its own surface.
varying vec3 v_color;
varying vec4 v_ground; // road, sidewalk, kerb, grass
varying vec3 v_other; // yard, concrete, painted line

float match_col(vec3 c, vec3 target, float radius) {
	return 1.0 - smoothstep(radius * 0.35, radius, length(c - target));
}

// Low-cost animated concentric raindrop ripples in world XZ for puddles.
vec2 rain_ripple_normal(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float h = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	float phase = fract(t * 0.85 + h);
	vec2 off = vec2(fract(h * 13.7), fract(h * 7.3)) - 0.5;
	vec2 d = f - off * 0.45;
	float dist = length(d);
	float wave = sin((dist - phase * 0.55) * 42.0) * exp(-dist * 7.0) * (1.0 - phase);
	float ring = smoothstep(0.0, 0.04, dist) * (1.0 - smoothstep(0.04, 0.48, dist));
	return (dist > 0.001 ? d / dist : vec2(0.0)) * wave * ring;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR.rgb;

	// Exact linear equivalents of world/roads/paving.gd vertex colours
	vec3 c_asphalt   = vec3(0.0284, 0.0423, 0.0685);
	vec3 c_avenue    = vec3(0.0160, 0.0242, 0.0395);
	vec3 c_paulista  = vec3(0.0467, 0.0666, 0.1022);
	vec3 c_tunnel    = vec3(0.0437, 0.0612, 0.0953);
	vec3 c_mark      = vec3(1.0000, 0.9131, 0.7084);
	vec3 c_band      = vec3(0.9216, 0.5210, 0.0666);
	vec3 c_kerb      = vec3(0.7682, 0.7157, 0.5972);
	vec3 c_walk      = vec3(0.5333, 0.4910, 0.4179);
	vec3 c_land      = vec3(0.2307, 0.4452, 0.2542);
	vec3 c_yard      = vec3(0.3968, 0.4072, 0.3372);
	vec3 c_concrete  = vec3(0.3325, 0.3763, 0.4508);
	vec3 c_lining    = vec3(0.1301, 0.1714, 0.2195);
	vec3 c_soffit    = vec3(0.0529, 0.0782, 0.1221);

	float m_road = max(
		max(match_col(v_color, c_asphalt, 0.038), match_col(v_color, c_avenue, 0.038)),
		max(match_col(v_color, c_paulista, 0.042), match_col(v_color, c_tunnel, 0.042))
	);
	float m_mark = max(match_col(v_color, c_mark, 0.16), match_col(v_color, c_band, 0.18));
	float m_walk = match_col(v_color, c_walk, 0.09);
	float m_kerb = match_col(v_color, c_kerb, 0.10);
	float m_land = match_col(v_color, c_land, 0.16);
	float m_yard = match_col(v_color, c_yard, 0.08);
	// Soffit (0.053, 0.078, 0.122) is close in colour to Paulista asphalt — only match it on downward faces!
	float is_soffit = v_world_nor.y < -0.35 ? match_col(v_color, c_soffit, 0.05) : 0.0;
	float m_conc = max(
		max(match_col(v_color, c_concrete, 0.08), match_col(v_color, c_lining, 0.05)),
		is_soffit
	) * (1.0 - m_road);
	// The concrete wall of the decks goes down to a low kerb: the railing stands on it.
	// The car is still stopped by the wall of the collision.
	if (look_on > 0.5 && max(m_conc, max(m_kerb, match_col(v_color, c_band, 0.18))) > 0.5) {
		float deck = textureLod(rail_decks, v_world_pos.xz / MAP + 0.5, 0.0).r - 100.0;
		if (deck > -99.0 && v_world_pos.y > deck + 0.12 && v_world_pos.y < deck + 2.4) {
			float drop = v_world_pos.y - (deck + 0.12);
			VERTEX.y -= drop;
			v_world_pos.y -= drop;
		}
	}
	v_ground = vec4(m_road, m_walk, m_kerb, m_land);
	v_other = vec3(m_yard, m_conc, m_mark);
}

// A Praça da Sé: placas rosa-lilás e a rosa dos ventos em volta do marco zero.
vec3 se_floor(vec2 p, float blur) {
	vec2 g = p / 1.15;
	vec2 cell = floor(g);
	float h = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	vec3 slab = h < 0.34 ? vec3(0.33, 0.215, 0.25) : (h < 0.67 ? vec3(0.28, 0.185, 0.255) : vec3(0.37, 0.25, 0.26));
	vec2 f = abs(fract(g) - 0.5);
	float joint = smoothstep(0.47 - blur, 0.49 + blur, max(f.x, f.y)) * (1.0 - smoothstep(0.25, 0.7, blur));
	vec3 c = mix(slab, vec3(0.17, 0.115, 0.15), joint);
	float r = length(p);
	if (r > 13.0) return c;
	// Disco claro, com as placas em anéis.
	float ring_joint = smoothstep(0.42, 0.5, abs(fract(r / 1.3) - 0.5));
	c = mix(c, mix(vec3(0.43, 0.31, 0.29), vec3(0.22, 0.155, 0.18), ring_joint * 0.6), 1.0 - smoothstep(12.2 - blur, 12.2 + blur, r));
	// Precomputed unit directions for the 8 compass points (eliminates 16 cos/sin per pixel).
	const vec2 WAYS[8] = vec2[8](
		vec2(1.0, 0.0),
		vec2(0.70710678, 0.70710678),
		vec2(0.0, 1.0),
		vec2(-0.70710678, 0.70710678),
		vec2(-1.0, 0.0),
		vec2(-0.70710678, -0.70710678),
		vec2(0.0, -1.0),
		vec2(0.70710678, -0.70710678)
	);
	// Oito pontas: quatro longas e quatro curtas, cada metade num tom.
	for (int i = 0; i < 8; i++) {
		vec2 way = WAYS[i];
		float u = dot(p, way);
		float v = way.x * p.y - way.y * p.x;
		bool long_one = (i % 2) == 0;
		float len = long_one ? 10.6 : 8.2;
		if (u > 0.0 && u < len) {
			float wide = (long_one ? 1.9 : 1.35) * (1.0 - u / len);
			float m = 1.0 - smoothstep(wide - blur, wide + blur, abs(v));
			vec3 tone = v > 0.0 ? vec3(0.24, 0.075, 0.045) : vec3(0.085, 0.055, 0.085);
			if (!long_one) tone = v > 0.0 ? vec3(0.30, 0.13, 0.07) : vec3(0.15, 0.095, 0.12);
			c = mix(c, tone, m);
		}
	}
	float dark = 1.0 - smoothstep(0.34 - blur, 0.34 + blur, abs(r - 11.75));
	dark = max(dark, 1.0 - smoothstep(0.13 - blur, 0.13 + blur, abs(r - 10.85)));
	dark = max(dark, 1.0 - smoothstep(0.2 - blur, 0.2 + blur, abs(r - 3.4)));
	return mix(c, vec3(0.07, 0.05, 0.09), dark);
}

// Avenida Paulista: red bidirectional central bike lane (ciclofaixa), 3 lanes per direction,
// yellow box junction grid, zebra crosswalks, and Portuguese mosaic wide sidewalks.
float paulista_bike_icon(vec2 p) {
	// p is in local metres centered on the icon, x along direction of travel (forward = +x)
	float w1 = abs(length(p - vec2(-0.46, 0.16)) - 0.22) - 0.042;
	float w2 = abs(length(p - vec2(0.46, 0.16)) - 0.22) - 0.042;
	// Simple diamond frame bars
	vec2 f0 = vec2(-0.46, 0.16);
	vec2 f1 = vec2(-0.04, 0.16);
	vec2 f2 = vec2(0.22, -0.18);
	vec2 f3 = vec2(-0.18, -0.18);
	vec2 f4 = vec2(0.46, 0.16);
	float d = min(w1, w2);
	float seg;
	vec2 pa, ba;
	pa = p - f0; ba = f1 - f0; seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.036; d = min(d, seg);
	pa = p - f1; ba = f2 - f1; seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.036; d = min(d, seg);
	pa = p - f2; ba = f3 - f2; seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.036; d = min(d, seg);
	pa = p - f3; ba = f0 - f3; seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.036; d = min(d, seg);
	pa = p - f2; ba = f4 - f2; seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.036; d = min(d, seg);
	// Rider handlebar / seat ticks
	pa = p - vec2(0.18, -0.32); ba = vec2(0.12, 0.0); seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.038; d = min(d, seg);
	pa = p - vec2(-0.24, -0.30); ba = vec2(0.14, 0.0); seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.038; d = min(d, seg);
	// Directional arrow ahead of bike
	vec2 ap = p - vec2(1.45, 0.0);
	pa = ap - vec2(-0.42, 0.0); ba = vec2(0.68, 0.0); seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.048; d = min(d, seg);
	pa = ap - vec2(0.06, -0.22); ba = vec2(0.28, 0.22); seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.048; d = min(d, seg);
	pa = ap - vec2(0.06, 0.22); ba = vec2(0.28, -0.22); seg = length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.048; d = min(d, seg);
	return 1.0 - smoothstep(-0.02, 0.03, d);
}

float paulista_z(float x) {
	if (x < -737.4) return mix(744.10, 747.50, clamp((x + 855.0) / 117.6, 0.0, 1.0));
	if (x < -657.0) return mix(747.50, 754.39, (x + 737.4) / 80.4);
	if (x < -576.1) return mix(754.39, 758.20, (x + 657.0) / 80.9);
	if (x < -230.5) return mix(758.20, 770.09, (x + 576.1) / 345.6);
	if (x < -57.9)  return mix(770.09, 772.73, (x + 230.5) / 172.6);
	if (x < 449.8)  return mix(772.73, 773.85, (x + 57.9) / 507.7);
	if (x < 726.1)  return mix(773.85, 762.27, (x - 449.8) / 276.3);
	return mix(762.27, 759.90, clamp((x - 726.1) / 128.9, 0.0, 1.0));
}

vec3 paulista_walk(vec2 p, float blur) {
	// Classic São Paulo Portuguese mosaic (cream limestone & charcoal geometric pattern)
	vec2 q = p * 0.95;
	float w = sin(q.x * 1.15) * 0.28 + q.y * 0.95;
	float wave = smoothstep(0.0 - blur * 0.5, 0.08 + blur * 0.5, abs(fract(w) - 0.5) - 0.23);
	// Subtle fine stone tile joints
	vec2 tile = abs(fract(p * 3.1) - 0.5);
	float grit = 0.94 + 0.08 * sin(dot(floor(p * 3.1), vec2(12.7, 31.3)));
	float joint = smoothstep(0.42, 0.49, max(tile.x, tile.y)) * (1.0 - smoothstep(0.2, 0.65, blur)) * 0.14;
	vec3 cream = vec3(0.56, 0.50, 0.42) * grit;
	vec3 dark = vec3(0.15, 0.14, 0.16) * grit;
	// Subtle blue/yellow tactile guide band close to the kerb
	float dy = abs(p.y - paulista_z(p.x));
	vec3 col = mix(dark, cream, wave);
	float tactile = 1.0 - smoothstep(0.18, 0.24, abs(dy - 12.95));
	col = mix(col, vec3(0.72, 0.54, 0.09), tactile * 0.72);
	return col * (1.0 - joint);
}

void paulista_road(vec2 p, float blur, inout vec3 alb, inout float rough, inout float spec) {
	float center_z = paulista_z(p.x);
	float dy = p.y - center_z;
	float ady = abs(dy);
	if (ady > 12.05) return;

	// Check proximity to each real cross street junction along Avenida Paulista
	float jx_list[15];
	jx_list[0] = -737.4; jx_list[1] = -657.0; jx_list[2] = -576.1; jx_list[3] = -500.4;
	jx_list[4] = -395.3; jx_list[5] = -311.6; jx_list[6] = -230.5; jx_list[7] = -57.9;
	jx_list[8] = 50.8;   jx_list[9] = 175.1;  jx_list[10] = 296.7; jx_list[11] = 449.8;
	jx_list[12] = 584.1; jx_list[13] = 636.5; jx_list[14] = 726.1;
	float jhalf[15];
	jhalf[0] = 9.0; jhalf[1] = 5.5; jhalf[2] = 6.0; jhalf[3] = 7.5;
	jhalf[4] = 5.5; jhalf[5] = 5.5; jhalf[6] = 5.5; jhalf[7] = 5.5;
	jhalf[8] = 5.5; jhalf[9] = 5.5; jhalf[10] = 5.5; jhalf[11] = 8.5;
	jhalf[12] = 5.5; jhalf[13] = 5.5; jhalf[14] = 5.5;

	float in_box = 0.0;
	float in_zebra = 0.0;
	float near_cross = 0.0;
	for (int i = 0; i < 15; i++) {
		float dx = abs(p.x - jx_list[i]);
		float hw = jhalf[i];
		if (dx < hw + 1.0) in_box = max(in_box, 1.0);
		if (dx >= hw + 1.4 && dx <= hw + 5.4 && ady > 1.7 && ady < 11.7) in_zebra = 1.0;
		if (dx < hw + 6.0) near_cross = 1.0;
	}

	// Keep the crisp white paint color (warm daylight white)
	vec3 paint_w = vec3(0.84, 0.82, 0.76);
	vec3 paint_y = vec3(0.86, 0.56, 0.06);
	vec3 bike_red = vec3(0.54, 0.075, 0.085);
	vec3 curb_c = vec3(0.52, 0.49, 0.44);

	float aa = max(blur * 0.6, 0.03);

	// 1. Central red bidirectional ciclofaixa (between junctions + subtle crossing tint through junctions)
	if (ady < 1.38) {
		float grain = 0.94 + 0.12 * sin(p.x * 0.35 + p.y * 0.5) * cos(p.x * 0.17 - p.y * 0.4);
		float red_m = 1.0 - smoothstep(1.32 - aa, 1.36 + aa, ady);
		alb = mix(alb, bike_red * grain, red_m * mix(1.0, 0.72, in_box));
		rough = mix(rough, 0.74, red_m);
		// Dashed white center divider inside bike lane
		float dash_c = step(0.45, fract(p.x / 4.2));
		float line_c = (1.0 - smoothstep(0.055 - aa, 0.085 + aa, ady)) * dash_c * (1.0 - in_box);
		alb = mix(alb, paint_w, line_c);
		// Procedural white bike icon + direction arrow every 16 m
		if (in_box < 0.5 && near_cross < 0.5 && blur < 0.8) {
			float cy = dy > 0.0 ? 0.68 : -0.68;
			float dir_x = dy > 0.0 ? 1.0 : -1.0;
			vec2 bp = vec2((fract((p.x + 8.0) / 16.0) - 0.5) * 16.0 * dir_x, (dy - cy) * dir_x);
			float icon = paulista_bike_icon(bp);
			alb = mix(alb, paint_w, icon * 0.95);
		}
	} else if (ady <= 1.92 && near_cross < 0.5) {
		float grain = 0.94 + 0.12 * sin(p.x * 0.35 + p.y * 0.5) * cos(p.x * 0.17 - p.y * 0.4);
		// Low concrete separator curb between bike lane and car lanes
		float cm = 1.0 - smoothstep(1.86 - aa, 1.92 + aa, ady);
		float edge_d = 1.0 - smoothstep(1.34 - aa, 1.42 + aa, ady);
		alb = mix(alb, curb_c * grain, cm);
		alb = mix(alb, vec3(0.28, 0.27, 0.25), edge_d * 0.35);
	}

	// 2. Three lanes per carriageway: solid inner/outer lines + 2 dashed white lane dividers per side
	if (ady > 1.92 && ady < 11.95) {
		float dash_l = step(0.50, fract(p.x / 5.4));
		if (near_cross < 0.5) {
			float l1 = (1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 5.27))) * dash_l;
			float l2 = (1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 8.53))) * dash_l;
			float l_in = 1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 2.02));
			float l_out = 1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 11.65));
			float lm = max(max(l1, l2), max(l_in, l_out));
			alb = mix(alb, paint_w, lm * 0.92);
			rough = mix(rough, 0.55, lm);
			spec = mix(spec, 0.45, lm);
		}
		// White zebra crosswalks flanking every intersection
		if (in_zebra > 0.5) {
			float stripe = step(0.46, fract(ady / 0.85));
			alb = mix(alb, paint_w, stripe * 0.95);
		}
		// Yellow box junction grid (caixa amarela) inside intersections
		if (in_box > 0.5 && ady > 1.5 && ady < 11.6) {
			float g1 = abs(fract((p.x + p.y) / 3.4) - 0.5);
			float g2 = abs(fract((p.x - p.y) / 3.4) - 0.5);
			float grid = smoothstep(0.43 - aa * 0.08, 0.46 + aa * 0.08, max(g1, g2));
			alb = mix(alb, paint_y, grid * 0.82);
			// Outer yellow box border
			float b_top = 1.0 - smoothstep(0.11, 0.15, abs(ady - 11.55));
			alb = mix(alb, paint_y, b_top * 0.9);
		}
	}
}

void fragment() {
	// Seamless world-space UVs (consistent orientation across every block and 200 m sector)
	vec2 uv_xz = v_world_pos.xz;
	vec2 uv_wall = vec2(abs(v_world_nor.x) > abs(v_world_nor.z) ? v_world_pos.z : v_world_pos.x, v_world_pos.y);
	bool is_up = abs(v_world_nor.y) > 0.55;
	vec2 uv = is_up ? uv_xz : uv_wall;

	float m_road = v_ground.x;
	float m_walk = v_ground.y;
	float m_kerb = v_ground.z;
	float m_land = v_ground.w;
	float m_yard = v_other.x;
	float m_conc = v_other.y;
	float m_mark = v_other.z;

	// Compute screen-space derivatives once outside branches so textureGrad is 100% valid on Mali/Adreno/Metal!
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	// Long, smooth bump fade so there is no visible divider band ahead of the car.
	float near = is_up ? 1.0 - smoothstep(55.0, 140.0, -VERTEX.z) : 0.0;

	vec3 t_asf = vec3(0.0);
	vec3 n_asf = vec3(0.5, 0.5, 1.0);
	if (max(m_road, m_mark) > 0.05) {
		t_asf = textureGrad(tex_asphalt, uv / 6.2, gx / 6.2, gy / 6.2).rgb;
		if (near > 0.0) n_asf = textureGrad(nor_asphalt, uv / 6.2, gx / 6.2, gy / 6.2).rgb;
	}
	vec3 t_conc = vec3(0.151, 0.141, 0.132);
	if (max(m_road, max(m_walk, m_land)) < 0.99) {
		t_conc = textureGrad(tex_concrete, uv / 4.2, gx / 4.2, gy / 4.2).rgb;
	}
	vec3 t_walk = vec3(0.0);
	if (m_walk > 0.05) {
		t_walk = textureGrad(tex_walk, uv / 4.8, gx / 4.8, gy / 4.8).rgb;
	}
	vec3 t_grass = vec3(0.0);
	vec3 t_floor = vec3(0.0);
	float bed = 0.0;
	float stone_edge = 0.0;
	if (m_land > 0.05) {
		vec2 plan = texture(gardens, uv_xz / MAP + 0.5).rg;
		// Eight metres from one end of the scale to the other.
		float inside = (plan.r - 0.5) * 8.0;
		float blur = clamp(length(gx) + length(gy), 0.02, 1.5);
		bed = smoothstep(-blur, blur, inside);
		stone_edge = (1.0 - smoothstep(0.16, 0.16 + blur, abs(inside + 0.16))) * step(blur, 1.0);
		float figured = smoothstep(-blur, blur, (plan.g - 0.5) * 8.0);
		float which = figured > 0.5 ? (uv_xz.x < -300.0 || uv_xz.y > 300.0 ? FLOOR_STEPS : FLOOR_PATTERN) : FLOOR_SLABS;
		t_floor = textureGrad(tex_floor, vec3(uv / 8.0, which), gx / 8.0, gy / 8.0).rgb;
		// A ring of dark stone around the pattern.
		t_floor *= 1.0 - 0.55 * (1.0 - smoothstep(0.35, 0.35 + blur, abs((plan.g - 0.5) * 8.0)));
	} else if (m_yard > 0.05) {
		t_floor = textureGrad(tex_floor, vec3(uv / 8.0, FLOOR_SLABS), gx / 8.0, gy / 8.0).rgb;
	}
	if (bed > 0.0) {
		vec3 g_near = textureGrad(tex_grass, uv / 3.0, gx / 3.0, gy / 3.0).rgb;
		vec3 g_far = textureGrad(tex_grass, uv / 13.0, gx / 13.0, gy / 13.0).rgb;
		t_grass = mix(g_near, g_far, 0.38);
	}

	// Subtle macro breakup for sunlight variation across blocks and parks
	float macro = 0.94 + 0.12 * sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.041);
	// Low-cost asphalt wear variation (breaks tiling cleanly without extra texture reads)
	float wear = 0.92 + 0.16 * sin(v_world_pos.x * 0.19 + v_world_pos.z * 0.05) * sin(v_world_pos.z * 0.17 - v_world_pos.x * 0.04);

	vec3 alb = v_color * mix(vec3(1.0), t_conc * 1.40, 0.50);
	float rough = 0.80;
	float spec = 0.34;
	vec3 emit = vec3(0.0);
	vec3 bump_sample = vec3(0.5, 0.5, 1.0);
	float bump_amt = 0.0;

	if (m_road > 0.05) {
		// TRAMPO HC2 velvety cool-slate asphalt — clean figure-ground contrast for vibrant vehicles
		vec3 road_base = t_asf * vec3(0.96, 0.98, 1.04) * macro * wear;
		alb = mix(alb, clamp(road_base, vec3(0.08), vec3(0.46)), m_road);
		rough = mix(rough, mix(0.84, 0.62, clamp((wear - 0.86) * 2.4, 0.0, 1.0)), m_road);
		spec = mix(spec, 0.42, m_road);
		bump_sample = mix(bump_sample, n_asf, m_road);
		bump_amt = max(bump_amt, m_road * 0.72);
	}
	if (m_walk > 0.05) {
		// TRAMPO HC2 concrete slab sidewalks — warm-neutral and clean in morning sun
		vec3 walk_alb = t_walk * vec3(0.96, 0.93, 0.88) * macro;
		alb = mix(alb, clamp(walk_alb, vec3(0.10), vec3(0.86)), m_walk);
		rough = mix(rough, 0.80, m_walk);
	}
	if (m_kerb > 0.05) {
		// Crisp bright kerbstone for instant driving edge readability
		alb = mix(alb, t_conc * vec3(1.12, 1.09, 1.02), m_kerb);
		rough = mix(rough, 0.72, m_kerb);
		spec = mix(spec, 0.34, m_kerb);
	}
	if (m_land > 0.05) {
		// TRAMPO HC2 lush emerald-chartreuse park grass
		float turf = 0.92 + 0.16 * sin(v_world_pos.x * 0.09 + 1.3) * cos(v_world_pos.z * 0.08 - 0.7);
		vec3 grass_alb = t_grass * vec3(0.94, 1.02, 0.90) * macro * turf;
		vec3 ground = mix(t_floor * STONE * macro, clamp(grass_alb, vec3(0.05), vec3(0.72)), bed);
		ground = mix(ground, vec3(0.38, 0.34, 0.28), stone_edge);
		alb = mix(alb, ground, m_land);
		rough = mix(rough, mix(0.78, 0.90, bed), m_land);
	}
	if (m_yard > 0.05) {
		alb = mix(alb, t_floor * STONE * macro, m_yard);
		rough = mix(rough, 0.80, m_yard);
	}
	if (m_conc > 0.05) {
		// Clean architectural HC2 concrete viaducts with cool-tinted underside shadows
		float shade = v_color.g < 0.12 ? 0.50 : (v_color.g < 0.25 ? 0.78 : 0.98);
		float under = v_world_nor.y < -0.35 ? 0.72 : 1.0;
		alb = mix(alb, t_conc * shade * under * vec3(0.96, 0.96, 1.00), m_conc);
		rough = mix(rough, 0.82, m_conc);
	}
	if (m_mark > 0.05) {
		// Weathered warm amber/cream arcade lane markings embedded into asphalt grain
		float grit = dot(t_asf, vec3(0.333));
		vec3 paint_tint = mix(v_color, v_color * vec3(1.04, 0.92, 0.74), 0.45);
		vec3 paint_alb = paint_tint * (0.86 + 0.24 * grit) * mix(0.92, 1.04, wear);
		alb = mix(alb, clamp(paint_alb * 1.06, vec3(0.05), vec3(0.94)), m_mark);
		rough = mix(rough, 0.56, m_mark);
		spec = mix(spec, 0.50, m_mark);
	}

	if (look_on > 0.5) {
		// Warm, purplish charcoal.
		alb = mix(alb, alb * vec3(1.02, 0.94, 1.14) + vec3(0.008, 0.006, 0.014), m_road);
		float stone = (is_up ? 1.0 : 0.0) * clamp(m_walk + m_kerb + m_yard + m_land * (1.0 - bed), 0.0, 1.0);
		if (stone > 0.01) {
			alb = mix(alb, street_stone(uv_xz, length(gx) + length(gy)), stone);
		}
	}
	if (is_up && uv_xz.x > 428.0 && uv_xz.x < 552.0 && uv_xz.y > 146.0 && uv_xz.y < 240.0) {
		float square = clamp(m_land + m_yard + m_walk, 0.0, 1.0) * (1.0 - m_kerb);
		if (square > 0.01) {
			vec3 se_art = se_floor(uv_xz - vec2(490.5, 194.5), clamp(length(gx) + length(gy), 0.01, 1.0) * 0.8);
			vec3 se_tex = textureGrad(tex_se_walk, uv_xz / 5.2, gx / 5.2, gy / 5.2).rgb * vec3(0.92, 0.88, 0.86);
			alb = mix(alb, mix(se_tex, se_art, 0.42), square);
		}
	}
	// Avenida Paulista: central red ciclofaixa, 3 lanes per direction, yellow box junctions & HC2 Portuguese mosaic sidewalks.
	if (is_up && uv_xz.x > -855.0 && uv_xz.x < 855.0 && uv_xz.y > 728.0 && uv_xz.y < 792.0) {
		float p_blur = clamp(length(gx) + length(gy), 0.01, 1.2);
		float pz = paulista_z(uv_xz.x);
		if (max(m_road, m_mark) > 0.25 && abs(uv_xz.y - pz) <= 12.05) {
			paulista_road(uv_xz, p_blur, alb, rough, spec);
		} else if (m_walk > 0.25 && m_kerb < 0.5 && abs(uv_xz.y - pz) <= 20.0) {
			vec3 pw = textureGrad(tex_paulista_walk, uv_xz / 4.2, gx / 4.2, gy / 4.2).rgb * vec3(0.92, 0.90, 0.86);
			float tactile = 1.0 - smoothstep(0.18, 0.24, abs(abs(uv_xz.y - pz) - 12.95));
			pw = mix(pw, vec3(0.82, 0.62, 0.12), tactile * 0.82);
			alb = mix(alb, pw, m_walk);
		}
	}

	// Seam contact AO where road, kerb, and sidewalk meet (grounds edges without SSAO cost).
	float kerb_seam = clamp(min(m_road, m_kerb) + min(m_kerb, m_walk), 0.0, 1.0) * 2.2;
	float seam_ao = 1.0 - clamp(kerb_seam, 0.0, 1.0) * 0.16;

	// Wet ground is darker and mirrors the sky + city + sun; puddles form with rain ripples.
	// Skip puddle trig/smoothstep entirely on dry sunny matches.
	float wet = is_up ? street_wet : street_wet * 0.4;
	float pool = 0.0;
	float pool_edge = 0.0;
	float sheen = 0.0;
	if (wet > 0.01) {
		float pool_raw = sin(v_world_pos.x * 0.27 + sin(v_world_pos.z * 0.11)) * sin(v_world_pos.z * 0.21 + 0.6) * 0.5 + 0.5;
		pool = smoothstep(0.50, 0.86, pool_raw);
		pool_edge = smoothstep(0.42, 0.56, pool_raw) * (1.0 - smoothstep(0.66, 0.86, pool_raw));
		sheen = wet * (0.34 + 0.66 * pool);
	}
	bump_amt *= near;
	vec3 n_ws_final = v_world_nor;
	if (bump_amt > 0.02) {
		// World-space tangent-free bump for asphalt and both sidewalk styles (softened inside puddles)
		vec3 n_ts = bump_sample * 2.0 - 1.0;
		float bump_scale = mix(bump_amt * 0.24, bump_amt * 0.08, wet * pool);
		n_ws_final = normalize(v_world_nor + vec3(n_ts.x, 0.0, n_ts.y) * bump_scale);
	}
	if (is_up && near > 0.05 && wet > 0.08 && pool > 0.05 && rain_ripples > 0.02) {
		vec2 rip = rain_ripple_normal(v_world_pos.xz * 1.15, TIME) + rain_ripple_normal(v_world_pos.xz * 1.85 + vec2(3.7, 1.9), TIME * 1.23);
		n_ws_final = normalize(n_ws_final + vec3(rip.x, 0.0, rip.y) * (0.18 * rain_ripples * pool * near));
	}
	vec3 n_view = normalize((VIEW_MATRIX * vec4(n_ws_final, 0.0)).xyz);
	NORMAL = n_view;
	if (is_up && sheen > 0.02) {
		vec3 sun_dir = normalize(vec3(-0.4176, 0.6157, 0.6682));
		vec3 refl = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n_view), 0.0)).xyz;
		float omv = 1.0 - clamp(dot(n_view, VIEW), 0.0, 1.0);
		float fres = 0.12 + 0.78 * (omv * omv * omv);
		// Refracted sky + warm urban horizon band inside puddles (simulates reflected buildings/cars).
		vec3 sky_top = vec3(0.16, 0.38, 0.72);
		vec3 city_band = mix(vec3(0.46, 0.43, 0.40), vec3(0.76, 0.80, 0.86), smoothstep(0.02, 0.18, refl.y));
		vec3 sky_refl = mix(city_band, sky_top, clamp(refl.y * 1.8, 0.0, 1.0));
		float sun_glint = pow(max(dot(normalize(refl), sun_dir), 0.0), 30.0) * (1.0 - 0.50 * rain_ripples);
		emit += (sky_refl * fres * mix(0.36, 0.62, pool) + vec3(1.0, 0.90, 0.68) * sun_glint * 0.46) * sheen;
	}
	float depth_darken = wet * (0.24 + 0.18 * pool + 0.08 * pool_edge);
	ALBEDO = alb * seam_ao * (1.0 - depth_darken);
	ROUGHNESS = mix(rough, mix(0.30, 0.05, pool), wet);
	METALLIC = 0.0;
	SPECULAR = mix(spec, 0.86, sheen);
	EMISSION = emit;
}
