shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_asphalt : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_walk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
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

		// Single clean unified charcoal asphalt (never stacks raw baked lines under analytic lines).
		vec3 asphalt_col = clamp(t_asf * vec3(0.76, 0.72, 0.68) * macro * wear, vec3(0.06), vec3(0.44));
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
		if (look_on > 0.5) {
			alb = mix(alb, alb * vec3(1.02, 0.94, 1.14) + vec3(0.008, 0.006, 0.014), 1.0 - is_paint);
		}
		rough = mix(mix(0.86, 0.48, clamp((wear - 0.86) * 3.0, 0.0, 1.0)), 0.56, is_paint);
		bump_sample = n_asf;
		bump_amt = mix(1.25, 0.28, is_paint);
	} else {
		// Single unified warm Gataki R063 sidewalk across the entire city.
		vec3 t_walk = textureGrad(tex_walk, uv_xz / 4.8, gx / 4.8, gy / 4.8).rgb;
		vec3 t_conc = textureGrad(tex_concrete, uv_xz / 4.2, gx / 4.2, gy / 4.2).rgb;
		float lum = dot(raw, vec3(0.333));
		float bevel_shade = clamp(lum * 1.18, 0.78, 1.06);
		alb = mix(t_conc * 0.94, t_walk * vec3(0.74, 0.67, 0.58) * macro, 0.92) * bevel_shade;
		rough = 0.78;
		if (look_on > 0.5) {
			alb = street_stone(uv_xz, length(gx) + length(gy));
		}
	}

	float pool = smoothstep(0.50, 0.86, sin(v_world_pos.x * 0.27 + sin(v_world_pos.z * 0.11)) * sin(v_world_pos.z * 0.21 + 0.6) * 0.5 + 0.5);
	float wet = is_road ? street_wet : street_wet * 0.55;
	float sheen = wet * (0.32 + 0.68 * pool);
	bump_amt *= near;
	vec3 n_ws = v_world_nor;
	if (bump_amt > 0.02) {
		vec3 n_ts = bump_sample * 2.0 - 1.0;
		n_ws = normalize(v_world_nor + vec3(n_ts.x, 0.0, n_ts.y) * mix(bump_amt * 0.42, bump_amt * 0.12, wet * pool));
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
