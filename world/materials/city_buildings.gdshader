shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_hist_plaster : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_hist_ornament : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mod_glass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mod_grid : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_storefront : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_roof : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_nor;
varying vec3 v_color;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nor = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR.rgb;
}

void fragment() {
	// Crisp metric world-space UVs for walls and roofs (zero stretching, seamless across sectors)
	bool is_roof = abs(v_world_nor.y) > 0.6;
	vec2 wall_uv = vec2(abs(v_world_nor.x) > abs(v_world_nor.z) ? v_world_pos.z : v_world_pos.x, v_world_pos.y);

	if (is_roof) {
		vec3 roof_t = texture(tex_roof, v_world_pos.xz / 6.0).rgb;
		ALBEDO = mix(roof_t * 0.92, roof_t * v_color * 1.45, 0.35);
		ROUGHNESS = 0.86;
		METALLIC = 0.0;
	} else {
		// Detect commercial ground-floor plinth (volumes.gd PLINTH / EDGE_PLINTH)
		vec3 c_plinth = vec3(0.0844, 0.1356, 0.1845);
		vec3 c_eplinth = vec3(0.0685, 0.1022, 0.1441);
		bool is_plinth = length(v_color - c_plinth) < 0.055 || length(v_color - c_eplinth) < 0.055;

		// Deterministic per-lot style variation without extra draw calls
		float lot_h = hash21(floor(v_world_pos.xz / 18.0));

		if (is_plinth) {
			vec3 shop = texture(tex_storefront, wall_uv / 4.2).rgb;
			float shop_id = hash21(vec2(floor(wall_uv.x / 5.5) + floor(v_world_pos.z / 8.0), floor(v_world_pos.x / 8.0)));
			vec3 shop_tint = mix(vec3(0.86, 0.90, 0.96), vec3(1.12, 0.94, 0.78), shop_id);
			if (shop_id > 0.72) shop_tint = vec3(0.76, 0.94, 1.08);
			float bay = step(0.14, fract(wall_uv.x / 5.5));
			float is_vitrine = step(0.55, shop_id) * bay * step(0.16, fract(wall_uv.y / 3.4));
			vec3 vitrine_col = mix(vec3(0.10, 0.16, 0.24), vec3(0.26, 0.38, 0.50), fract(wall_uv.y / 3.4));
			ALBEDO = mix(mix(shop * 0.45, shop * shop_tint * 1.12, bay), vitrine_col, is_vitrine);
			ROUGHNESS = mix(mix(0.72, 0.44, bay), 0.16, is_vitrine);
			METALLIC = mix(0.22 * bay, 0.32, is_vitrine);
		} else {
			// Regional architectural identity matching São Paulo GDD
			float paulista = smoothstep(560.0, 780.0, v_world_pos.z);
			float centro_x = 1.0 - smoothstep(220.0, 520.0, abs(v_world_pos.x - 110.0));
			float centro_z = 1.0 - smoothstep(180.0, 420.0, abs(v_world_pos.z + 320.0));
			float historico = centro_x * centro_z;

			// Only the textures of this kind of building are read. Lots change in the middle of
			// a wall, so how fast the coordinates go by has to be known before choosing.
			vec2 gx = dFdx(wall_uv);
			vec2 gy = dFdy(wall_uv);

			// Base tint derived from volumes.gd palette, brightened for Crazy Taxi World Tour daylight clarity
			vec3 pal = clamp(v_color * 1.28 + 0.06, vec3(0.10), vec3(0.95));

			vec3 alb;
			float rough = 0.68;
			float metal = 0.0;

			if (paulista > 0.5 || (historico < 0.2 && lot_h > 0.62)) {
				// Modern glass curtain walls & corporate towers (bright sunlit sky contrast)
				vec3 g_tint = mix(vec3(0.88, 1.04, 1.22), vec3(1.10, 1.10, 1.08), lot_h);
				vec3 glass = textureGrad(tex_mod_glass, wall_uv / 9.5, gx / 9.5, gy / 9.5).rgb;
				alb = glass * g_tint;
				if (lot_h >= 0.55) {
					alb = textureGrad(tex_mod_grid, wall_uv / 10.5, gx / 10.5, gy / 10.5).rgb * mix(vec3(1.06), pal * 1.38, 0.45);
				}
				// Glossy windows where luminance is lower/cooler
				float pane = 1.0 - smoothstep(0.18, 0.42, dot(glass, vec3(0.333)));
				rough = mix(0.48, 0.14, pane);
				metal = mix(0.10, 0.36, pane);
			} else if (historico > 0.35 && lot_h < 0.68) {
				// Historic Centro: ornamental stucco + warm plaster + crisp window rhythm
				vec3 base_hist;
				if (lot_h < 0.45) {
					base_hist = textureGrad(tex_hist_plaster, wall_uv / 4.5, gx / 4.5, gy / 4.5).rgb;
				} else {
					base_hist = textureGrad(tex_hist_ornament, wall_uv / 3.2, gx / 3.2, gy / 3.2).rgb;
				}
				vec3 hist_col = mix(vec3(1.0, 0.90, 0.78), vec3(0.95, 0.72, 0.66), smoothstep(0.25, 0.55, lot_h));
				alb = base_hist * mix(pal, hist_col, 0.55) * 1.25;
				// Subtle procedural recessed window rhythm matching 3.1m floor height
				vec2 win_uv = fract(wall_uv / vec2(3.6, 3.1));
				float in_win = step(0.28, win_uv.x) * step(win_uv.x, 0.72) * step(0.22, win_uv.y) * step(win_uv.y, 0.80);
				float win_rand = hash21(floor(wall_uv / vec2(3.6, 3.1)) + lot_h * 17.0);
				vec3 win_col = mix(vec3(0.06, 0.11, 0.18), vec3(0.24, 0.37, 0.50), win_uv.y * 0.85 + 0.15 * win_rand);
				float frame = step(0.23, win_uv.x) * step(win_uv.x, 0.77) * step(0.18, win_uv.y) * step(win_uv.y, 0.84) - in_win;
				alb = mix(alb, vec3(0.88, 0.84, 0.76), frame * 0.80);
				alb = mix(alb, win_col, in_win);
				rough = mix(0.80, 0.16, in_win);
				metal = mix(0.0, 0.30, in_win);
			} else {
				// Mixed urban blocks: modern grid facades & stylized painted concrete/plaster
				if (lot_h < 0.75) {
					alb = textureGrad(tex_mod_grid, wall_uv / 10.5, gx / 10.5, gy / 10.5).rgb * mix(vec3(0.95), pal * 1.35, 0.5);
				} else {
					alb = textureGrad(tex_hist_plaster, wall_uv / 4.5, gx / 4.5, gy / 4.5).rgb * pal * 1.55;
				}
				rough = mix(0.58, 0.78, step(0.75, lot_h));
				metal = mix(0.12, 0.0, step(0.75, lot_h));
			}

			// Subtle floor ledge band every 3.1 m for crisp architectural read
			float cornice = 1.0 - smoothstep(0.0, 0.09, fract(wall_uv.y / 3.1));
			alb *= (1.0 - 0.10 * cornice);

			ALBEDO = alb;
			ROUGHNESS = rough;
			METALLIC = metal;
		}
	}
}
