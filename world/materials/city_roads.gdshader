shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_asphalt : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_walk_hist : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_walk_hist : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_walk_paul : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D nor_walk_paul : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_concrete : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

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
	v_ground = vec4(m_road, m_walk, m_kerb, m_land);
	v_other = vec3(m_yard, m_conc, m_mark);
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

	// Block-consistent sidewalk selection (zero mid-quadra blending!):
	//   Opção 1 (Paulista Moderna)   -> Avenida Paulista / Bela Vista / Bixiga / Consolação (z >= 400)
	//                                   e extremos norte (z < -501)
	//   Opção 2 (Pedra Portuguesa)   -> Centro Histórico, Sé, República, Anhangabaú, São Bento,
	//                                   Liberdade, 25 de Março, Mercadão (-501 <= z < 400)
	bool use_paulista_slab = (v_world_pos.z >= 400.0) || (v_world_pos.z < -501.0);

	// Compute screen-space derivatives once outside branches so textureGrad is 100% valid on Mali/Adreno/Metal!
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	float near = is_up ? 1.0 - smoothstep(40.0, 65.0, -VERTEX.z) : 0.0;

	vec3 t_asf = vec3(0.0);
	vec3 n_asf = vec3(0.5, 0.5, 1.0);
	if (max(m_road, m_mark) > 0.05) {
		t_asf = textureGrad(tex_asphalt, uv / 4.8, gx / 4.8, gy / 4.8).rgb;
		if (near > 0.0) n_asf = textureGrad(nor_asphalt, uv / 4.8, gx / 4.8, gy / 4.8).rgb;
	}
	vec3 t_conc = vec3(0.151, 0.141, 0.132);
	if (max(m_road, max(m_walk, m_land)) < 0.99) {
		t_conc = textureGrad(tex_concrete, uv / 4.2, gx / 4.2, gy / 4.2).rgb;
	}
	vec3 t_walk = vec3(0.0);
	vec3 n_walk = vec3(0.5, 0.5, 1.0);
	if (max(m_walk, m_yard) > 0.05) {
		if (use_paulista_slab) {
			t_walk = textureGrad(tex_walk_paul, uv / 2.8, gx / 2.8, gy / 2.8).rgb;
			if (near > 0.0) n_walk = textureGrad(nor_walk_paul, uv / 2.8, gx / 2.8, gy / 2.8).rgb;
		} else {
			t_walk = textureGrad(tex_walk_hist, uv / 2.6, gx / 2.6, gy / 2.6).rgb;
			if (near > 0.0) n_walk = textureGrad(nor_walk_hist, uv / 2.6, gx / 2.6, gy / 2.6).rgb;
		}
	}
	vec3 t_grass = vec3(0.0);
	if (m_land > 0.05) {
		vec3 g_near = textureGrad(tex_grass, uv / 3.0, gx / 3.0, gy / 3.0).rgb;
		vec3 g_far = textureGrad(tex_grass, uv / 13.0, gx / 13.0, gy / 13.0).rgb;
		t_grass = mix(g_near, g_far, 0.38);
	}

	// Subtle macro breakup for sunlight variation across blocks and parks
	float macro = 0.94 + 0.12 * sin(v_world_pos.x * 0.045) * cos(v_world_pos.z * 0.041);

	vec3 alb = v_color * mix(vec3(1.0), t_conc * 1.40, 0.50);
	float rough = 0.80;
	vec3 bump_sample = vec3(0.5, 0.5, 1.0);
	float bump_amt = 0.0;

	if (m_road > 0.05) {
		// Rich urban charcoal asphalt matching world/gataki/paving.gdshader seamlessly
		vec3 road_base = t_asf * vec3(0.92, 0.94, 0.98) * macro;
		alb = mix(alb, clamp(road_base, vec3(0.03), vec3(0.55)), m_road);
		rough = mix(rough, 0.76, m_road);
		bump_sample = mix(bump_sample, n_asf, m_road);
		bump_amt = max(bump_amt, m_road * 0.95);
	}
	if (m_walk > 0.05) {
		// Cohesive São Paulo sidewalks matching world/gataki/paving.gdshader
		vec3 walk_alb = use_paulista_slab
			? t_walk * vec3(0.96, 0.94, 0.90) * macro
			: t_walk * vec3(0.94, 0.92, 0.88) * macro;
		alb = mix(alb, clamp(walk_alb, vec3(0.04), vec3(0.90)), m_walk);
		rough = mix(rough, use_paulista_slab ? 0.70 : 0.74, m_walk);
		bump_sample = mix(bump_sample, n_walk, m_walk);
		bump_amt = max(bump_amt, m_walk * 0.70);
	}
	if (m_kerb > 0.05) {
		// Crisp bright kerbstone for instant driving edge readability
		alb = mix(alb, t_conc * vec3(1.18, 1.15, 1.08), m_kerb);
		rough = mix(rough, 0.70, m_kerb);
	}
	if (m_land > 0.05) {
		// Rich park grass with natural breakup and visible blade texture at mid-distance
		float turf = 0.86 + 0.28 * sin(v_world_pos.x * 0.09 + 1.3) * cos(v_world_pos.z * 0.08 - 0.7);
		vec3 grass_alb = t_grass * vec3(0.92, 1.14, 0.78) * macro * turf;
		alb = mix(alb, clamp(grass_alb, vec3(0.03), vec3(0.68)), m_land);
		rough = mix(rough, 0.90, m_land);
	}
	if (m_yard > 0.05) {
		vec3 yard_alb = mix(t_conc * 1.02, t_walk * 0.92, 0.45);
		alb = mix(alb, yard_alb, m_yard);
		rough = mix(rough, 0.80, m_yard);
	}
	if (m_conc > 0.05) {
		float shade = v_color.g < 0.12 ? 0.60 : (v_color.g < 0.25 ? 0.82 : 1.06);
		alb = mix(alb, t_conc * shade * 1.14, m_conc);
		rough = mix(rough, 0.76, m_conc);
	}
	if (m_mark > 0.05) {
		// Crisp warm-white & amber arcade lane markings with light tire wear
		vec3 paint_alb = v_color * (0.90 + 0.20 * dot(t_asf, vec3(0.333)));
		alb = mix(alb, clamp(paint_alb * 1.12, vec3(0.05), vec3(1.0)), m_mark);
		rough = mix(rough, 0.56, m_mark);
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	bump_amt *= near;
	if (bump_amt > 0.02) {
		// World-space tangent-free bump for asphalt and both sidewalk styles
		vec3 n_ts = bump_sample * 2.0 - 1.0;
		vec3 n_ws = normalize(v_world_nor + vec3(n_ts.x, 0.0, n_ts.y) * (bump_amt * 0.42));
		NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	}
}
