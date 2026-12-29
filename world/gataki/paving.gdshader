shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tiles : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_asphalt : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_walk_hist : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_walk_hist : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_walk_paul : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_walk_paul : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_nor;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 raw = texture(tiles, UV).rgb;
	vec2 uv_xz = v_world_pos.xz;
	vec2 gx = dFdx(uv_xz);
	vec2 gy = dFdy(uv_xz);
	float near = 1.0 - smoothstep(42.0, 68.0, -VERTEX.z);
	float macro = 0.94 + 0.12 * sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.041);

	vec3 t_asf = textureGrad(tex_asphalt, uv_xz / 4.8, gx / 4.8, gy / 4.8).rgb;
	vec3 n_asf = vec3(0.5, 0.5, 1.0);
	bool is_road = UV.y < 0.5;
	vec3 alb = raw;
	float rough = 0.82;
	vec3 bump_sample = vec3(0.5, 0.5, 1.0);
	float bump_amt = 0.0;

	if (is_road) {
		if (near > 0.0) {
			n_asf = textureGrad(nor_asphalt, uv_xz / 4.8, gx / 4.8, gy / 4.8).rgb;
		}
		// Separate yellow centre lines and white edge/curve markings from the asphalt swatch.
		float max_c = max(raw.r, max(raw.g, raw.b));
		float min_c = min(raw.r, min(raw.g, raw.b));
		float is_yellow = smoothstep(0.08, 0.18, raw.r - raw.b);
		float is_white = smoothstep(0.50, 0.68, min_c) * (1.0 - smoothstep(0.06, 0.16, max_c - min_c));
		float is_paint = max(is_yellow, is_white);

		// Rich urban charcoal asphalt blending Gataki's subtle patch variation with real PBR grain.
		float patch = clamp(dot(raw, vec3(0.333)) * 3.8, 0.88, 1.12);
		vec3 asphalt_col = t_asf * vec3(0.92, 0.94, 0.98) * patch * macro;

		// Crisp slightly-weathered markings; keep the street's actual lane count via UV2.
		vec3 paint_col = raw * (0.90 + 0.18 * dot(t_asf, vec3(0.333))) * 1.12;
		alb = mix(asphalt_col, clamp(paint_col, vec3(0.05), vec3(1.0)), is_paint);
		if (UV2.x > 0.0) {
			float lanes = round(UV2.y / max(0.001, (UV.y * 2.0 - 0.03125) / 0.9375));
			float divider = round(UV2.y);
			if (divider > 0.0 && divider < lanes && abs(divider - lanes * 0.5) > 0.1) {
				float dist = abs(UV2.y - divider);
				float dash = (1.0 - smoothstep(0.016, 0.023, dist)) * step(3.5, mod(UV2.x, 6.0));
				vec3 white_line = vec3(0.86, 0.85, 0.82) * (0.90 + 0.18 * dot(t_asf, vec3(0.333)));
				alb = mix(alb, white_line, dash);
				is_paint = max(is_paint, dash);
			}
		}
		rough = mix(0.76, 0.58, is_paint);
		bump_sample = n_asf;
		bump_amt = mix(0.95, 0.25, is_paint);
	} else {
		// Sidewalk row: match block-consistent São Paulo sidewalks across the whole city.
		bool use_paulista = (v_world_pos.z >= 400.0) || (v_world_pos.z < -501.0);
		vec3 t_walk;
		vec3 n_walk = vec3(0.5, 0.5, 1.0);
		if (use_paulista) {
			t_walk = textureGrad(tex_walk_paul, uv_xz / 2.8, gx / 2.8, gy / 2.8).rgb;
			if (near > 0.0) n_walk = textureGrad(nor_walk_paul, uv_xz / 2.8, gx / 2.8, gy / 2.8).rgb;
		} else {
			t_walk = textureGrad(tex_walk_hist, uv_xz / 2.6, gx / 2.6, gy / 2.6).rgb;
			if (near > 0.0) n_walk = textureGrad(nor_walk_hist, uv_xz / 2.6, gx / 2.6, gy / 2.6).rgb;
		}
		vec3 t_conc = textureGrad(tex_concrete, uv_xz / 4.2, gx / 4.2, gy / 4.2).rgb;
		float lum = dot(raw, vec3(0.333));
		// Preserve Gataki's subtle kerb/bevel darkening without turning sidewalks chalk white.
		float bevel_shade = clamp(lum * 1.18, 0.72, 1.06);
		vec3 walk_col = use_paulista
			? t_walk * vec3(0.96, 0.94, 0.90) * macro
			: t_walk * vec3(0.94, 0.92, 0.88) * macro;
		alb = mix(t_conc * 0.95, walk_col, 0.86) * bevel_shade;
		rough = use_paulista ? 0.70 : 0.74;
		bump_sample = n_walk;
		bump_amt = 0.70;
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
