shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_asphalt : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_walk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_paulista_walk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float street_wet;
#include "../materials/street_style.gdshaderinc"
uniform float rain_ripples : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_nor;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Pixel-width-aware line mask that stays crisp without aliasing or shimmer far down roads.
float line_aa(float dist, float half_w, float fw) {
	float w = max(half_w, fw * 0.75);
	float edge = max(half_w * 0.25, fw * 0.5);
	float mask = 1.0 - smoothstep(w - edge, w + edge, dist);
	return mask * clamp(half_w / w * 1.1, 0.55, 1.0);
}

// Avenida Paulista: red bidirectional central bike lane (ciclofaixa), 3 lanes per direction,
// yellow box junction grid, zebra crosswalks, and Portuguese mosaic wide sidewalks.
float paulista_bike_icon(vec2 p) {
	float w1 = abs(length(p - vec2(-0.46, 0.16)) - 0.22) - 0.044;
	float w2 = abs(length(p - vec2(0.46, 0.16)) - 0.22) - 0.044;
	vec2 f0 = vec2(-0.46, 0.16);
	vec2 f1 = vec2(-0.04, 0.16);
	vec2 f2 = vec2(0.22, -0.18);
	vec2 f3 = vec2(-0.18, -0.18);
	vec2 f4 = vec2(0.46, 0.16);
	float d = min(w1, w2);
	vec2 pa, ba;
	pa = p - f0; ba = f1 - f0; d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.038);
	pa = p - f1; ba = f2 - f1; d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.038);
	pa = p - f2; ba = f3 - f2; d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.038);
	pa = p - f3; ba = f0 - f3; d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.038);
	pa = p - f2; ba = f4 - f2; d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.038);
	pa = p - vec2(0.18, -0.32); ba = vec2(0.14, 0.0); d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.040);
	pa = p - vec2(-0.24, -0.30); ba = vec2(0.16, 0.0); d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.040);
	vec2 ap = p - vec2(1.45, 0.0);
	pa = ap - vec2(-0.42, 0.0); ba = vec2(0.68, 0.0); d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.050);
	pa = ap - vec2(0.06, -0.22); ba = vec2(0.28, 0.22); d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.050);
	pa = ap - vec2(0.06, 0.22); ba = vec2(0.28, -0.22); d = min(d, length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)) - 0.050);
	return 1.0 - smoothstep(-0.02, 0.03, d);
}

vec3 paulista_walk(vec2 p, float blur) {
	vec2 q = p * 0.95;
	float w = sin(q.x * 1.15) * 0.28 + q.y * 0.95;
	float wave = smoothstep(0.0 - blur * 0.5, 0.08 + blur * 0.5, abs(fract(w) - 0.5) - 0.23);
	vec2 tile = abs(fract(p * 3.1) - 0.5);
	float grit = 0.94 + 0.08 * sin(dot(floor(p * 3.1), vec2(12.7, 31.3)));
	float joint = smoothstep(0.42, 0.49, max(tile.x, tile.y)) * (1.0 - smoothstep(0.2, 0.65, blur)) * 0.14;
	vec3 cream = vec3(0.58, 0.52, 0.44) * grit;
	vec3 dark = vec3(0.16, 0.15, 0.17) * grit;
	float dy = abs(p.y - 688.10678);
	vec3 col = mix(dark, cream, wave);
	float tactile = 1.0 - smoothstep(0.18, 0.24, abs(dy - 12.95));
	col = mix(col, vec3(0.76, 0.56, 0.09), tactile * 0.72);
	return col * (1.0 - joint);
}

void paulista_road(vec2 p, float blur, vec3 asphalt_col, inout vec3 alb, inout float rough, inout float is_paint) {
	float dy = p.y - 688.10678;
	float ady = abs(dy);
	if (ady > 12.05) return;

	float jx_list[8];
	jx_list[0] = -600.0; jx_list[1] = -515.0; jx_list[2] = -302.0; jx_list[3] = -205.0;
	jx_list[4] = 10.0;   jx_list[5] = 100.0;  jx_list[6] = 335.0;  jx_list[7] = 512.0;
	float jhalf[8];
	jhalf[0] = 8.5; jhalf[1] = 6.5; jhalf[2] = 6.5; jhalf[3] = 6.5;
	jhalf[4] = 6.5; jhalf[5] = 10.0; jhalf[6] = 8.5; jhalf[7] = 12.0;

	float in_box = 0.0;
	float in_zebra = 0.0;
	float near_cross = 0.0;
	for (int i = 0; i < 8; i++) {
		float dx = abs(p.x - jx_list[i]);
		float hw = jhalf[i];
		if (dx < hw + 1.0) in_box = max(in_box, 1.0);
		if (dx >= hw + 1.4 && dx <= hw + 5.4 && ady > 1.7 && ady < 11.7) in_zebra = 1.0;
		if (dx < hw + 6.0) near_cross = 1.0;
	}

	// Start cleanly from asphalt so Gataki's default double-yellow line is completely replaced
	alb = asphalt_col;
	is_paint = 0.0;
	vec3 paint_w = vec3(0.86, 0.84, 0.78);
	vec3 paint_y = vec3(0.90, 0.58, 0.06);
	vec3 bike_red = vec3(0.56, 0.075, 0.088);
	vec3 curb_c = vec3(0.54, 0.50, 0.45);
	float aa = max(blur * 0.55, 0.03);
	float grain = 0.94 + 0.12 * sin(p.x * 0.35 + p.y * 0.5) * cos(p.x * 0.17 - p.y * 0.4);

	if (ady < 1.38) {
		float red_m = 1.0 - smoothstep(1.32 - aa, 1.36 + aa, ady);
		alb = mix(alb, bike_red * grain, red_m * mix(1.0, 0.74, in_box));
		is_paint = max(is_paint, red_m);
		float dash_c = step(0.45, fract(p.x / 4.2));
		float line_c = (1.0 - smoothstep(0.055 - aa, 0.085 + aa, ady)) * dash_c * (1.0 - in_box);
		alb = mix(alb, paint_w, line_c);
		if (in_box < 0.5 && near_cross < 0.5 && blur < 0.85) {
			float cy = dy > 0.0 ? 0.68 : -0.68;
			float dir_x = dy > 0.0 ? 1.0 : -1.0;
			vec2 bp = vec2((fract((p.x + 8.0) / 16.0) - 0.5) * 16.0 * dir_x, (dy - cy) * dir_x);
			float icon = paulista_bike_icon(bp);
			alb = mix(alb, paint_w, icon * 0.96);
		}
	} else if (ady <= 1.92 && near_cross < 0.5) {
		float cm = 1.0 - smoothstep(1.86 - aa, 1.92 + aa, ady);
		float edge_d = 1.0 - smoothstep(1.34 - aa, 1.42 + aa, ady);
		alb = mix(alb, curb_c * grain, cm);
		alb = mix(alb, vec3(0.26, 0.25, 0.23), edge_d * 0.35);
		is_paint = max(is_paint, cm);
	}

	if (ady > 1.92 && ady < 11.95) {
		float dash_l = step(0.50, fract(p.x / 5.4));
		if (near_cross < 0.5) {
			float l1 = (1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 5.27))) * dash_l;
			float l2 = (1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 8.53))) * dash_l;
			float l_in = 1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 2.02));
			float l_out = 1.0 - smoothstep(0.065 - aa, 0.095 + aa, abs(ady - 11.65));
			float lm = max(max(l1, l2), max(l_in, l_out));
			alb = mix(alb, paint_w, lm * 0.94);
			is_paint = max(is_paint, lm);
		}
		if (in_zebra > 0.5) {
			float stripe = step(0.46, fract(ady / 0.85));
			alb = mix(alb, paint_w, stripe * 0.96);
			is_paint = max(is_paint, stripe);
		}
		if (in_box > 0.5 && ady > 1.5 && ady < 11.6) {
			float g1 = abs(fract((p.x + p.y) / 3.4) - 0.5);
			float g2 = abs(fract((p.x - p.y) / 3.4) - 0.5);
			float grid = smoothstep(0.43 - aa * 0.08, 0.46 + aa * 0.08, max(g1, g2));
			alb = mix(alb, paint_y, grid * 0.86);
			float b_top = 1.0 - smoothstep(0.11, 0.15, abs(ady - 11.55));
			alb = mix(alb, paint_y, b_top * 0.92);
			is_paint = max(is_paint, max(grid, b_top));
		}
	}
}

void fragment() {
	bool is_road = UV.y < 0.5;
	vec3 raw = texture(tiles, UV).rgb;
	vec2 uv_xz = v_world_pos.xz;
	// Compute ALL screen-space derivatives outside every branch (required for Vulkan/Mali-G76 2x2 quads
	// so tile borders can never spike into a bright white seam line).
	vec2 gx = dFdx(uv_xz);
	vec2 gy = dFdy(uv_xz);
	float v_local = (UV.y * 2.0 - 0.03125) / 0.9375;
	float fw_v = clamp(fwidth(v_local), 0.0008, 0.015);
	float fw_y = clamp(fwidth(UV2.y), 0.002, 0.12);
	float fw_x = clamp(fwidth(UV2.x), 0.01, 0.8);
	// Long, smooth bump fade so there is no visible divider band ahead of the car.
	float near = 1.0 - smoothstep(55.0, 140.0, -VERTEX.z);
	float macro = 0.94 + 0.12 * sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.041);
	float wear = 0.92 + 0.16 * sin(v_world_pos.x * 0.19 + v_world_pos.z * 0.05) * sin(v_world_pos.z * 0.17 - v_world_pos.x * 0.04);

	// Exact same tiling scale (6.2 m) as city_roads.gdshader so seams disappear completely.
	vec3 t_asf = textureGrad(tex_asphalt, uv_xz / 6.2, gx / 6.2, gy / 6.2).rgb;
	vec3 n_asf = vec3(0.5, 0.5, 1.0);
	vec3 alb = raw;
	float rough = 0.82;
	vec3 bump_sample = vec3(0.5, 0.5, 1.0);
	float bump_amt = 0.0;

	if (is_road) {
		if (near > 0.0) {
			n_asf = textureGrad(nor_asphalt, uv_xz / 6.2, gx / 6.2, gy / 6.2).rgb;
		}
		float grit = dot(t_asf, vec3(0.333));
		float line_wear = 0.86 + 0.24 * grit;

		// TRAMPO HC2 velvety cool-slate asphalt
		vec3 asphalt_col = clamp(t_asf * vec3(0.96, 0.98, 1.04) * macro * wear, vec3(0.08), vec3(0.46));
		alb = asphalt_col;
		float is_paint = 0.0;

		// Straight two-way road tiles (R031, col 0 row 0): strictly guarded inside atlas cell margins.
		if (UV.x > 0.002 && UV.x < 0.248 && UV.y > 0.005 && UV.y < 0.495) {
			// Centre double-yellow guide line
			float y_mask = max(
				line_aa(abs(v_local - 0.4833), 0.0075, fw_v),
				line_aa(abs(v_local - 0.5167), 0.0075, fw_v)
			);
			// White outer edge lines inset safely inside the asphalt (never over kerbs/sidewalks)
			float w_edge = max(
				line_aa(abs(v_local - 0.048), 0.0070, fw_v),
				line_aa(abs(v_local - 0.952), 0.0070, fw_v)
			);
			vec3 yellow_line = vec3(0.88, 0.68, 0.22) * line_wear;
			vec3 edge_line = vec3(0.84, 0.82, 0.77) * line_wear;
			alb = mix(alb, yellow_line, y_mask);
			alb = mix(alb, edge_line, w_edge);
			is_paint = max(y_mask, w_edge);

			// Multi-lane broken white dividers safely clamped away from kerbs & centre double line.
			if (UV2.x > 0.0 && v_local > 0.09 && v_local < 0.91 && abs(v_local - 0.5) > 0.045) {
				float lanes = clamp(round(UV2.y / max(0.08, v_local)), 4.0, 10.0);
				float divider = round(UV2.y);
				if (divider >= 1.0 && divider < lanes && abs(divider - lanes * 0.5) > 0.25) {
					float cross_mask = line_aa(abs(UV2.y - divider), 0.022, fw_y);
					float phase = mod(UV2.x, 6.0);
					float dash_fade = smoothstep(3.4 - fw_x * 0.5, 3.4 + fw_x * 0.5, phase)
						* (1.0 - smoothstep(5.8 - fw_x * 0.5, 5.8 + fw_x * 0.5, phase));
					float dash_along = mix(dash_fade, 0.45, smoothstep(1.2, 2.8, fw_x));
					float dash = cross_mask * dash_along;
					alb = mix(alb, edge_line, dash);
					is_paint = max(is_paint, dash);
				}
			}
		}
		// Avenida Paulista: central red bidirectional ciclofaixa, 3 lanes per direction, yellow box junctions & crosswalks.
		if (abs(uv_xz.x) < 696.5 && abs(uv_xz.y - 688.10678) <= 12.05) {
			float p_blur = clamp(length(gx) + length(gy), 0.01, 1.2);
			paulista_road(uv_xz, p_blur, asphalt_col, alb, rough, is_paint);
		}
		if (look_on > 0.5) {
			alb = mix(alb, alb * vec3(1.02, 0.94, 1.14) + vec3(0.008, 0.006, 0.014), 1.0 - is_paint);
		}
		rough = mix(mix(0.84, 0.62, clamp((wear - 0.86) * 2.4, 0.0, 1.0)), 0.56, is_paint);
		bump_sample = n_asf;
		bump_amt = mix(0.72, 0.20, is_paint);
	} else {
		// TRAMPO HC2 concrete slab sidewalk
		vec3 t_walk = textureGrad(tex_walk, uv_xz / 4.8, gx / 4.8, gy / 4.8).rgb;
		float lum = dot(raw, vec3(0.333));
		float bevel_shade = clamp(lum * 1.10, 0.84, 1.04);
		alb = t_walk * vec3(0.96, 0.93, 0.88) * macro * bevel_shade;
		rough = 0.80;
		if (look_on > 0.5) {
			alb = mix(street_stone(uv_xz, length(gx) + length(gy)), alb, 0.35);
		}
		if (abs(uv_xz.x) < 696.5 && uv_xz.y > 668.0 && uv_xz.y < 707.5) {
			vec3 pw = textureGrad(tex_paulista_walk, uv_xz / 4.2, gx / 4.2, gy / 4.2).rgb * vec3(0.92, 0.90, 0.86);
			float tactile = 1.0 - smoothstep(0.18, 0.24, abs(abs(uv_xz.y - 688.10678) - 12.95));
			alb = mix(pw, vec3(0.82, 0.62, 0.12), tactile * 0.82);
		}
	}

	float pool = smoothstep(0.50, 0.86, sin(v_world_pos.x * 0.27 + sin(v_world_pos.z * 0.11)) * sin(v_world_pos.z * 0.21 + 0.6) * 0.5 + 0.5);
	float wet = is_road ? street_wet : street_wet * 0.55;
	float sheen = wet * (0.32 + 0.68 * pool);
	bump_amt *= near;
	vec3 n_ws = v_world_nor;
	if (bump_amt > 0.02) {
		vec3 n_ts = bump_sample * 2.0 - 1.0;
		n_ws = normalize(v_world_nor + vec3(n_ts.x, 0.0, n_ts.y) * mix(bump_amt * 0.24, bump_amt * 0.08, wet * pool));
	}
	vec3 n_view = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	NORMAL = n_view;
	vec3 emit = vec3(0.0);
	if (sheen > 0.02) {
		vec3 refl = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n_view), 0.0)).xyz;
		float fres = 0.12 + 0.74 * pow(1.0 - clamp(dot(n_view, VIEW), 0.0, 1.0), 3.0);
		vec3 sky_refl = mix(vec3(0.56, 0.58, 0.62), vec3(0.16, 0.38, 0.72), clamp(refl.y * 1.8, 0.0, 1.0));
		emit += sky_refl * fres * mix(0.30, 0.56, pool) * sheen;
	}
	ALBEDO = clamp(alb * (1.0 - wet * (0.24 + 0.18 * pool)), vec3(0.02), vec3(0.98));
	ROUGHNESS = mix(rough, mix(0.30, 0.06, pool), wet);
	METALLIC = 0.0;
	SPECULAR = mix(0.42, 0.84, sheen);
	EMISSION = emit;
}
