shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_asphalt : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_walk : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_nor;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Pixel-width-aware line mask that stays crisp and visible far down long roads.
float line_aa(float dist, float half_w, float fw) {
	float w = max(half_w, fw * 0.72);
	float edge = max(half_w * 0.25, fw * 0.45);
	float mask = 1.0 - smoothstep(w - edge, w + edge, dist);
	return mask * clamp(half_w / w * 1.15, 0.62, 1.0);
}

void fragment() {
	bool is_road = UV.y < 0.5;
	// Sharper mip selection on roads prevents distant markings from blurring into asphalt.
	vec3 raw = is_road ? texture(tiles, UV, -1.25).rgb : texture(tiles, UV).rgb;
	vec2 uv_xz = v_world_pos.xz;
	vec2 gx = dFdx(uv_xz);
	vec2 gy = dFdy(uv_xz);
	float near = 1.0 - smoothstep(42.0, 68.0, -VERTEX.z);
	float macro = 0.94 + 0.12 * sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.041);

	vec3 t_asf = textureGrad(tex_asphalt, uv_xz / 4.8, gx / 4.8, gy / 4.8).rgb;
	vec3 n_asf = vec3(0.5, 0.5, 1.0);
	vec3 alb = raw;
	float rough = 0.82;
	vec3 bump_sample = vec3(0.5, 0.5, 1.0);
	float bump_amt = 0.0;

	if (is_road) {
		if (near > 0.0) {
			n_asf = textureGrad(nor_asphalt, uv_xz / 4.8, gx / 4.8, gy / 4.8).rgb;
		}
		float wear = 0.92 + 0.14 * dot(t_asf, vec3(0.333));

		// Separate yellow centre lines and white edge/curve markings from the asphalt swatch.
		float max_c = max(raw.r, max(raw.g, raw.b));
		float min_c = min(raw.r, min(raw.g, raw.b));
		float is_yellow = smoothstep(0.05, 0.14, raw.r - raw.b);
		float is_white = smoothstep(0.42, 0.60, min_c) * (1.0 - smoothstep(0.06, 0.16, max_c - min_c));
		float is_paint = max(is_yellow, is_white);

		// Rich urban charcoal asphalt blending Gataki's subtle patch variation with real PBR grain.
		float patch = clamp(dot(raw, vec3(0.333)) * 3.8, 0.88, 1.12);
		vec3 asphalt_col = t_asf * vec3(0.92, 0.94, 0.98) * patch * macro;
		vec3 paint_col = raw * wear * 1.12;
		alb = mix(asphalt_col, clamp(paint_col, vec3(0.05), vec3(1.0)), is_paint);

		// On straight road tiles (R031, col 0 row 0), reinforce double-yellow centre lines
		// and white kerb edge lines analytically so they never vanish at grazing distance.
		if (UV.x < 0.25) {
			float v_local = (UV.y * 2.0 - 0.03125) / 0.9375;
			float fw_v = max(fwidth(v_local), 0.0005);
			float y_mask = max(
				line_aa(abs(v_local - 0.4833), 0.0085, fw_v),
				line_aa(abs(v_local - 0.5167), 0.0085, fw_v)
			);
			float w_edge = max(
				line_aa(abs(v_local - 0.0637), 0.0090, fw_v),
				line_aa(abs(v_local - 0.9363), 0.0090, fw_v)
			);
			vec3 yellow_line = vec3(0.92, 0.72, 0.24) * wear;
			vec3 edge_line = vec3(0.88, 0.86, 0.82) * wear;
			alb = mix(alb, yellow_line, y_mask);
			alb = mix(alb, edge_line, w_edge);
			is_paint = max(is_paint, max(y_mask, w_edge));
		}

		// Multi-lane broken white dividers (avenues with 4+ lanes) — pixel-width-aware
		// in both axes so dashes stay clearly legible hundreds of metres ahead.
		if (UV2.x > 0.0) {
			float v_local = (UV.y * 2.0 - 0.03125) / 0.9375;
			float lanes = round(UV2.y / max(0.001, v_local));
			float divider = round(UV2.y);
			if (divider > 0.0 && divider < lanes && abs(divider - lanes * 0.5) > 0.1) {
				float fw_y = max(fwidth(UV2.y), 0.001);
				float fw_x = max(fwidth(UV2.x), 0.01);
				float cross_mask = line_aa(abs(UV2.y - divider), 0.026, fw_y);
				float phase = mod(UV2.x, 6.0);
				float dash_fade = smoothstep(3.3 - fw_x * 0.5, 3.3 + fw_x * 0.5, phase)
					* (1.0 - smoothstep(6.0 - fw_x * 0.5, 6.0 + fw_x * 0.5, phase));
				float dash_along = mix(dash_fade, 0.68, smoothstep(1.2, 2.8, fw_x));
				float dash = cross_mask * dash_along;
				vec3 white_line = vec3(0.90, 0.89, 0.85) * wear;
				alb = mix(alb, white_line, dash);
				is_paint = max(is_paint, dash);
			}
		}
		rough = mix(0.76, 0.58, is_paint);
		bump_sample = n_asf;
		bump_amt = mix(0.95, 0.25, is_paint);
	} else {
		// Single unified Gataki R063 sidewalk across the entire city.
		vec3 t_walk = textureGrad(tex_walk, uv_xz / 4.8, gx / 4.8, gy / 4.8).rgb;
		vec3 t_conc = textureGrad(tex_concrete, uv_xz / 4.2, gx / 4.2, gy / 4.2).rgb;
		float lum = dot(raw, vec3(0.333));
		float bevel_shade = clamp(lum * 1.18, 0.78, 1.06);
		alb = mix(t_conc * 0.96, t_walk * vec3(0.96, 0.95, 0.92) * macro, 0.92) * bevel_shade;
		rough = 0.78;
	}

	ALBEDO = clamp(alb, vec3(0.02), vec3(0.98));
	ROUGHNESS = rough;
	METALLIC = 0.0;
	bump_amt *= near;
	if (bump_amt > 0.02) {
		vec3 n_ts = bump_sample * 2.0 - 1.0;
		vec3 n_ws = normalize(v_world_nor + vec3(n_ts.x, 0.0, n_ts.y) * (bump_amt * 0.42));
		NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	}
}
