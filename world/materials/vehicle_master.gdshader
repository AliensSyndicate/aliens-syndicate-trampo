shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Centralized Master Material for the entire TRAMPO vehicle fleet (Godot 4.8 Mobile).
// Works across AWBMECREATIONS, Cosmo Art, DesignerSoup, and procedural Bike/Truck/Bus.
// UV.x encodes the semantic material role (0.0..1.0):
//   0.00 BODY      - dynamic body paint (instance body_color)
//   0.10 GLASS     - standardized tinted automotive glass
//   0.20 TIRE      - matte dark rubber
//   0.30 RIM       - satin alloy wheels/hubcaps
//   0.40 TRIM      - dark plastic/rubber bumpers, grilles, mirrors
//   0.50 HEADLIGHT - warm white front headlights
//   0.60 TAILLIGHT - red rear taillights / brake lights
//   0.70 REVERSE   - crisp white reverse lights
//   0.80 BLINKER   - amber turn signals / hazard lights
//   0.90 SIREN_RED - emergency lightbar red
//   0.95 SIREN_BLU - emergency lightbar blue
//   1.00 ACCENT    - secondary paint / roof / livery accent (instance accent_color)
//   1.20 FIXED     - the colour of the vertex itself (vehicles of tools/vehicles)
// UV.y encodes normalized vehicle height (0.0 bottom of tires -> 1.0 top of roof).

uniform sampler2D tex_detail : source_color, filter_linear_mipmap, repeat_enable;

// Shared surface styling (arcade clearcoat, grounded lower AO, crisp mobile reflections)
uniform float body_roughness : hint_range(0.05, 1.0) = 0.22;
uniform float body_metallic : hint_range(0.0, 1.0) = 0.26;
uniform float body_specular : hint_range(0.0, 1.0) = 0.72;
uniform float grain_strength : hint_range(0.0, 0.25) = 0.04;
uniform float color_saturation : hint_range(0.5, 1.5) = 1.16;

uniform vec4 glass_color : source_color = vec4(0.06, 0.12, 0.20, 1.0);
uniform float glass_roughness : hint_range(0.05, 1.0) = 0.12;
uniform float glass_metallic : hint_range(0.0, 1.0) = 0.24;

uniform vec4 tire_color : source_color = vec4(0.045, 0.050, 0.062, 1.0);
uniform float tire_roughness : hint_range(0.4, 1.0) = 0.88;

uniform vec4 rim_color : source_color = vec4(0.58, 0.62, 0.68, 1.0);
uniform float rim_roughness : hint_range(0.1, 1.0) = 0.34;
uniform float rim_metallic : hint_range(0.0, 1.0) = 0.55;

uniform vec4 trim_color : source_color = vec4(0.10, 0.115, 0.14, 1.0);
uniform float trim_roughness : hint_range(0.2, 1.0) = 0.62;
uniform float trim_metallic : hint_range(0.0, 1.0) = 0.08;

uniform vec4 headlight_color : source_color = vec4(1.0, 0.94, 0.78, 1.0);
uniform vec4 taillight_color : source_color = vec4(0.95, 0.11, 0.08, 1.0);
uniform vec4 reverse_color : source_color = vec4(0.96, 0.98, 1.0, 1.0);
uniform vec4 blinker_color : source_color = vec4(1.0, 0.62, 0.08, 1.0);

uniform float emissive_day : hint_range(0.0, 4.0) = 0.55;
uniform float emissive_night : hint_range(0.0, 6.0) = 2.6;

// Global environment state updated once per frame from VehicleMaterials
uniform float env_night : hint_range(0.0, 1.0) = 0.0;
uniform float env_wet : hint_range(0.0, 1.0) = 0.0;
uniform float env_rain : hint_range(0.0, 1.0) = 0.0;
uniform float env_time = 0.0;
uniform float far_detail : hint_range(0.0, 1.0) = 1.0;

// Per-instance dynamic customization (zero mesh/texture/material duplication!)
instance uniform vec4 body_color : source_color = vec4(0.89, 0.29, 0.21, 1.0);
instance uniform vec4 accent_color : source_color = vec4(0.96, 0.96, 0.96, 1.0);
// x: headlight boost (0..1), y: brake (0..1), z: reverse (0..1), w: blinker/hazard (0..1)
instance uniform vec4 lights_state = vec4(0.0, 0.0, 0.0, 0.0);
// 0 plain, 1 taxi SP, 2 SAMU, 3 PM-SP, 4 Bombeiros, 5 Entrega, 6 Onibus SP, 7 Escolar, 8 Servicos
instance uniform float livery_mode = 0.0;
instance uniform float siren_enabled = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_nor;
varying flat float v_role;
varying vec2 v_uv;

vec3 adjust_sat(vec3 c, float s) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	return clamp(mix(vec3(l), c, s), vec3(0.0), vec3(1.0));
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_nor = normalize(NORMAL);
	v_role = UV.x;
	v_uv = UV;
}

void fragment() {
	// Object-space micro-grain keeps low-poly flat faces subtly tactile without tiling seams
	vec3 an = abs(v_local_nor);
	vec2 g_uv = (an.y > 0.6 ? v_local_pos.xz : (an.x > an.z ? v_local_pos.zy : v_local_pos.xy)) * 0.85;
	float grain = texture(tex_detail, g_uv).r;
	float grain_mod = mix(1.0, mix(0.92, 1.08, grain), grain_strength * far_detail);

	float h = clamp(v_uv.y, 0.0, 1.0);
	float side = step(0.35, abs(v_local_nor.x));
	float front_back = step(0.35, abs(v_local_nor.z));
	float roof = step(0.65, v_local_nor.y);

	vec3 alb = body_color.rgb;
	float rough = body_roughness;
	float metal = body_metallic;
	float spec = body_specular;
	vec3 emit = vec3(0.0);

	float night_amt = max(env_night, env_rain * 0.55);
	float light_lvl = mix(emissive_day, emissive_night, night_amt);
	// Grounded lower-body ambient occlusion skirt so cars sit heavily on the asphalt
	float skirt_ao = mix(0.66, 1.0, smoothstep(0.04, 0.28, h));
	// View-independent analytic sky + sun Fresnel reflection (computed only on reflective roles below).
	vec3 n_view = normalize(NORMAL);
	float omv = 1.0 - clamp(dot(n_view, VIEW), 0.0, 1.0);
	float omv2 = omv * omv;

	// Classify UV.x role with clean bands
	float r = v_role;
	if (r < 0.05) {
		vec3 refl_ws = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n_view), 0.0)).xyz);
		vec3 sun_dir = normalize(vec3(-0.4176, 0.6157, 0.6682));
		vec3 sky_lo = mix(vec3(0.86, 0.82, 0.76), vec3(0.64, 0.68, 0.74), env_wet * 0.75);
		vec3 sky_hi = mix(vec3(0.16, 0.40, 0.76), vec3(0.38, 0.44, 0.52), env_wet * 0.75);
		vec3 sky_refl = refl_ws.y > 0.0 ? mix(sky_lo, sky_hi, clamp(refl_ws.y * 1.6, 0.0, 1.0)) : mix(sky_lo, vec3(0.16, 0.20, 0.28), clamp(-refl_ws.y * 4.0, 0.0, 1.0));
		float sun_glint = pow(max(dot(refl_ws, sun_dir), 0.0), 30.0) * (1.0 - env_wet * 0.75);
		// BODY paint + optional fictionalized Brazilian livery bands
		alb = adjust_sat(body_color.rgb, color_saturation);
		int liv = int(livery_mode + 0.5);
		if (liv == 1) {
			// Taxi SP (white body + subtle yellow/black side band)
			float band = smoothstep(0.36, 0.37, h) * (1.0 - smoothstep(0.45, 0.46, h)) * side;
			float checker = step(0.5, fract((v_local_pos.z + 10.0) * 2.5));
			alb = mix(alb, mix(vec3(0.08, 0.08, 0.09), vec3(0.96, 0.78, 0.08), checker), band);
		} else if (liv == 2) {
			// Emergência Médica (SAMU-inspired: white + red/orange horizontal stripes)
			float s_red = smoothstep(0.30, 0.31, h) * (1.0 - smoothstep(0.38, 0.39, h)) * (side + front_back * 0.5);
			float s_org = smoothstep(0.39, 0.40, h) * (1.0 - smoothstep(0.44, 0.45, h)) * side;
			alb = mix(alb, vec3(0.84, 0.11, 0.11), clamp(s_red, 0.0, 1.0));
			alb = mix(alb, vec3(0.96, 0.44, 0.08), s_org);
		} else if (liv == 3) {
			// Polícia Urbana (PM-SP-inspired: dark slate lower + white mid + red stripe)
			float lower = (1.0 - smoothstep(0.35, 0.36, h)) * (side + front_back);
			float stripe = smoothstep(0.36, 0.37, h) * (1.0 - smoothstep(0.42, 0.43, h)) * (side + front_back);
			float hood_dark = roof * step(-0.2, -v_local_pos.z) * (1.0 - step(0.62, h));
			alb = mix(alb, vec3(0.11, 0.12, 0.14), clamp(lower + hood_dark, 0.0, 1.0));
			alb = mix(alb, vec3(0.84, 0.10, 0.10), clamp(stripe, 0.0, 1.0));
		} else if (liv == 4) {
			// Bombeiros (red body + crisp white/yellow safety stripe)
			float s_wht = smoothstep(0.32, 0.33, h) * (1.0 - smoothstep(0.38, 0.39, h)) * (side + front_back);
			float s_yel = smoothstep(0.38, 0.39, h) * (1.0 - smoothstep(0.42, 0.43, h)) * side;
			alb = mix(alb, vec3(0.94, 0.94, 0.92), clamp(s_wht, 0.0, 1.0));
			alb = mix(alb, vec3(0.96, 0.78, 0.08), s_yel);
		} else if (liv == 5) {
			// Entrega Expressa (accent lower band + diagonal feel)
			float band = smoothstep(0.28, 0.29, h) * (1.0 - smoothstep(0.44, 0.45, h)) * side;
			alb = mix(alb, accent_color.rgb, band);
		} else if (liv == 6) {
			// Ônibus Municipal SP (body color + white waist band + pale roof)
			float waist = smoothstep(0.27, 0.28, h) * (1.0 - smoothstep(0.36, 0.37, h)) * (side + front_back);
			alb = mix(alb, vec3(0.92, 0.93, 0.94), clamp(waist + roof * step(0.85, h), 0.0, 1.0));
		} else if (liv == 7) {
			// Escolar (yellow + black waist band)
			float band = smoothstep(0.34, 0.35, h) * (1.0 - smoothstep(0.45, 0.46, h)) * (side + front_back);
			alb = mix(alb, vec3(0.06, 0.06, 0.07), clamp(band, 0.0, 1.0));
		} else if (liv == 8) {
			// Serviços Urbanos SP (reflective white safety stripe)
			float band = smoothstep(0.32, 0.33, h) * (1.0 - smoothstep(0.39, 0.40, h)) * (side + front_back);
			alb = mix(alb, vec3(0.92, 0.94, 0.92), clamp(band, 0.0, 1.0));
		}
		alb *= grain_mod * skirt_ao;
		// Wet weather sheen: slightly darker albedo & smoother clearcoat reflection
		alb *= mix(1.0, 0.86, env_wet * far_detail);
		rough = mix(body_roughness, max(0.08, body_roughness * 0.36), env_wet);
		metal = body_metallic;
		// Crisp automotive clearcoat Fresnel rim sheen (keeps yellow roof punchy & unwashed!)
		float rim = omv2 * omv2;
		float coat = (0.02 + 0.24 * rim) * mix(1.0, 1.5, env_wet) * far_detail;
		emit += (sky_refl * coat * 0.42 + vec3(1.0, 0.92, 0.76) * sun_glint * 0.22) * skirt_ao;
	} else if (r < 0.15) {
		// GLASS
		vec3 refl_ws = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n_view), 0.0)).xyz);
		vec3 sun_dir = normalize(vec3(-0.4176, 0.6157, 0.6682));
		vec3 sky_lo = mix(vec3(0.86, 0.82, 0.76), vec3(0.64, 0.68, 0.74), env_wet * 0.75);
		vec3 sky_hi = mix(vec3(0.16, 0.40, 0.76), vec3(0.38, 0.44, 0.52), env_wet * 0.75);
		vec3 sky_refl = refl_ws.y > 0.0 ? mix(sky_lo, sky_hi, clamp(refl_ws.y * 1.6, 0.0, 1.0)) : mix(sky_lo, vec3(0.16, 0.20, 0.28), clamp(-refl_ws.y * 4.0, 0.0, 1.0));
		float sun_glint = pow(max(dot(refl_ws, sun_dir), 0.0), 30.0) * (1.0 - env_wet * 0.75);
		float fres = omv2 * omv;
		alb = glass_color.rgb * mix(1.0, 0.84, env_wet);
		rough = mix(glass_roughness, 0.04, env_wet);
		metal = glass_metallic;
		spec = 0.82;
		float g_refl = 0.20 + 0.68 * fres;
		emit += sky_refl * g_refl * 0.78 + vec3(1.0, 0.90, 0.74) * sun_glint * 0.85;
	} else if (r < 0.25) {
		// TIRE
		alb = tire_color.rgb * grain_mod;
		rough = mix(tire_roughness, 0.62, env_wet);
		metal = 0.0;
		spec = 0.22;
	} else if (r < 0.35) {
		// RIM / WHEEL
		alb = rim_color.rgb * grain_mod;
		rough = mix(rim_roughness, 0.20, env_wet);
		metal = rim_metallic;
		spec = 0.55;
	} else if (r < 0.45) {
		// TRIM (bumpers, grille, mirrors, dark plastics)
		alb = trim_color.rgb * grain_mod;
		rough = mix(trim_roughness, 0.32, env_wet);
		metal = trim_metallic;
		spec = 0.35;
	} else if (r < 0.55) {
		// HEADLIGHT
		float on = max(night_amt, lights_state.x);
		alb = mix(vec3(0.76, 0.77, 0.72), headlight_color.rgb, 0.65 + 0.35 * on);
		rough = 0.16;
		metal = 0.05;
		emit = headlight_color.rgb * mix(emissive_day * 0.6, light_lvl, on);
	} else if (r < 0.65) {
		// TAILLIGHT / BRAKE
		float brake = lights_state.y;
		float on = max(night_amt * 0.65, brake);
		alb = mix(vec3(0.45, 0.05, 0.06), taillight_color.rgb, 0.55 + 0.45 * on);
		rough = 0.14;
		metal = 0.0;
		emit = taillight_color.rgb * (0.28 + night_amt * 1.1 + brake * 2.8);
	} else if (r < 0.75) {
		// REVERSE
		float rev = lights_state.z;
		alb = mix(vec3(0.72, 0.74, 0.76), reverse_color.rgb, rev);
		rough = 0.18;
		metal = 0.0;
		emit = reverse_color.rgb * (rev * 2.1);
	} else if (r < 0.85) {
		// BLINKER / HAZARD
		float blink = step(0.5, fract(env_time * 1.8)) * lights_state.w;
		alb = mix(vec3(0.68, 0.42, 0.08), blinker_color.rgb, blink);
		rough = 0.22;
		metal = 0.0;
		emit = blinker_color.rgb * (blink * 2.0);
	} else if (r < 0.925) {
		// SIREN_RED
		float pulse = step(0.5, fract(env_time * 3.4)) * siren_enabled;
		alb = mix(vec3(0.42, 0.06, 0.06), vec3(1.0, 0.10, 0.08), pulse);
		rough = 0.15;
		metal = 0.0;
		emit = vec3(1.0, 0.12, 0.08) * (pulse * 3.2);
	} else if (r < 0.975) {
		// SIREN_BLUE
		float pulse = (1.0 - step(0.5, fract(env_time * 3.4))) * siren_enabled;
		alb = mix(vec3(0.06, 0.14, 0.42), vec3(0.12, 0.45, 1.0), pulse);
		rough = 0.15;
		metal = 0.0;
		emit = vec3(0.12, 0.48, 1.0) * (pulse * 3.2);
	} else if (r < 1.1) {
		// ACCENT / LIVERY SECONDARY
		vec3 refl_ws = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, n_view), 0.0)).xyz);
		vec3 sky_lo = mix(vec3(0.86, 0.82, 0.76), vec3(0.64, 0.68, 0.74), env_wet * 0.75);
		vec3 sky_hi = mix(vec3(0.16, 0.40, 0.76), vec3(0.38, 0.44, 0.52), env_wet * 0.75);
		vec3 sky_refl = refl_ws.y > 0.0 ? mix(sky_lo, sky_hi, clamp(refl_ws.y * 1.6, 0.0, 1.0)) : mix(sky_lo, vec3(0.16, 0.20, 0.28), clamp(-refl_ws.y * 4.0, 0.0, 1.0));
		alb = adjust_sat(accent_color.rgb, color_saturation) * grain_mod * skirt_ao;
		alb *= mix(1.0, 0.86, env_wet * far_detail);
		rough = mix(body_roughness, max(0.08, body_roughness * 0.36), env_wet);
		metal = body_metallic;
		float coat_a = (0.02 + 0.22 * (omv2 * omv2)) * mix(1.0, 1.4, env_wet) * far_detail;
		emit += sky_refl * coat_a * 0.36 * skirt_ao;
	} else {
		// FIXED: painted in the vertices, one material for any colour.
		alb = COLOR.rgb * grain_mod * skirt_ao;
		alb *= mix(1.0, 0.86, env_wet * far_detail);
		rough = mix(0.42, 0.18, env_wet);
		metal = 0.08;
		spec = 0.5;
	}

	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = emit;
}
