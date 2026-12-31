shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 deep_color : source_color = vec4(0.06, 0.34, 0.48, 0.96);
uniform vec4 shallow_color : source_color = vec4(0.14, 0.68, 0.78, 0.90);
uniform vec4 glint_color : source_color = vec4(0.86, 0.98, 1.0, 1.0);
uniform float time_scale = 0.75;

varying vec2 v_local;

void vertex() {
	v_local = UV * 2.0 - 1.0;
	float wave = sin(VERTEX.x * 1.4 + TIME * 1.8) * cos(VERTEX.z * 1.6 - TIME * 1.5);
	VERTEX.y += wave * 0.018;
}

void fragment() {
	vec2 p = UV * 10.0;
	float t = TIME * time_scale;

	// Ondas cruzadas estilizadas e caustics suaves
	float w1 = sin(p.x * 1.7 + t * 1.9 + sin(p.y * 1.3 - t * 1.2));
	float w2 = sin(p.y * 2.1 - t * 1.6 + cos(p.x * 1.4 + t * 1.1));
	float caustic = smoothstep(0.55, 1.0, (w1 * w2) * 0.5 + 0.5);

	// Anéis suaves de marola expandindo a partir de 2 pontos do lago
	float d1 = length(UV - vec2(0.32, 0.45));
	float d2 = length(UV - vec2(0.72, 0.58));
	float ring1 = smoothstep(0.02, 0.0, abs(fract(d1 * 4.0 - t * 0.35) - 0.5) - 0.03) * (1.0 - smoothstep(0.12, 0.45, d1));
	float ring2 = smoothstep(0.02, 0.0, abs(fract(d2 * 4.5 - t * 0.32) - 0.5) - 0.03) * (1.0 - smoothstep(0.12, 0.42, d2));

	// Gradiente suave do centro fundo para as margens turquesa + espuma leve na borda
	float edge = clamp(length(v_local), 0.0, 1.0);
	float foam = smoothstep(0.86, 0.99, edge) * (0.65 + 0.35 * sin(atan(v_local.y, v_local.x) * 14.0 + t * 2.0));
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, smoothstep(0.15, 0.85, edge));
	col = mix(col, glint_color.rgb, clamp(caustic * 0.28 + (ring1 + ring2) * 0.42 + foam * 0.45, 0.0, 0.72));

	// Perturbação sutil da normal para reflexo vivo do sol e das árvores rosa
	NORMAL = normalize(NORMAL + vec3(w1 * 0.07, 0.0, w2 * 0.07));
	ALBEDO = col;
	ROUGHNESS = 0.09;
	METALLIC = 0.18;
	SPECULAR = 0.75;
	EMISSION = col * 0.18;
	ALPHA = mix(deep_color.a, shallow_color.a, edge);
}
