shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_bark : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_foliage : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_detail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 v_local_pos;
varying vec3 v_local_nor;
varying flat vec3 v_color;
// What the colour stands for, the same in all of a triangle: trunk, leaves, light leaves.
varying flat vec3 v_kind;

float match_col(vec3 c, vec3 target, float radius) {
	return 1.0 - smoothstep(radius * 0.35, radius, length(c - target));
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_nor = normalize(NORMAL);
	v_color = COLOR.rgb;
	// Exact linear equivalents of traffic_body.gd Kind.TREE colours
	float m_trunk = match_col(v_color, vec3(0.1620, 0.0823, 0.0561), 0.055);
	float m_leaf_lo = match_col(v_color, vec3(0.0369, 0.2307, 0.1119), 0.085);
	float m_leaf_hi = match_col(v_color, vec3(0.1812, 0.4233, 0.0999), 0.095);
	float m_leaf = max(m_leaf_lo, m_leaf_hi);
	v_kind = vec3(m_trunk, m_leaf, m_leaf_hi);
}

void fragment() {
	// Object-space triplanar UVs so bark & leaves stick cleanly when trees break/fall
	vec3 an = abs(v_local_nor);
	vec2 uv = an.y > 0.6 ? v_local_pos.xz : (an.x > an.z ? v_local_pos.zy : v_local_pos.xy);

	float m_trunk = v_kind.x;
	float m_leaf = v_kind.y;
	float m_leaf_hi = v_kind.z;

	vec3 alb = v_color;
	float rough = 0.42;
	float metal = 0.05;

	if (m_trunk > 0.05) {
		vec3 bark = texture(tex_bark, uv * 1.15).rgb;
		float root_ao = mix(0.76, 1.0, smoothstep(0.0, 0.8, v_local_pos.y));
		alb = mix(alb, bark * 1.05 * root_ao, m_trunk);
		rough = mix(rough, 0.90, m_trunk);
		metal = mix(metal, 0.0, m_trunk);
	} else if (m_leaf > 0.05) {
		vec3 leaf = texture(tex_foliage, uv * 1.35).rgb;
		// Rich olive/forest-emerald foliage + soft underside crown AO (simulates dappled shade)
		float canopy_ao = mix(0.78, 1.06, clamp(v_local_nor.y * 0.5 + 0.5, 0.0, 1.0));
		vec3 leaf_c = clamp((leaf - 0.18) * 1.8 + 0.20, vec3(0.02), vec3(1.0));
		vec3 leaf_tint = mix(vec3(0.24, 0.56, 0.26), vec3(0.62, 0.78, 0.28), m_leaf_hi);
		alb = mix(alb, leaf_c * leaf_tint * 1.18 * canopy_ao, m_leaf);
		rough = mix(rough, 0.76, m_leaf);
		metal = mix(metal, 0.0, m_leaf);
	} else {
		// Subtle micro-grain + soft metallic sheen on urban props/poles/signs
		vec3 grain = texture(tex_detail, uv * 0.75).rgb;
		float lum = dot(v_color, vec3(0.333));
		float base_ao = mix(0.84, 1.0, smoothstep(0.0, 0.5, v_local_pos.y));
		alb = v_color * mix(0.95, 1.06, grain.r) * base_ao;
		// Matte rubber/dark parts, satin painted metals
		rough = lum < 0.04 ? 0.86 : 0.30;
		metal = lum < 0.04 ? 0.0 : 0.28;
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
}
