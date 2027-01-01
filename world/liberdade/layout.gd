extends RefCounted
# Layout central da região da Liberdade (São Paulo — mapa real 3 km²):
# - Praça da Liberdade (blk[59], área 10.495 m²), alinhada exatamente ao centro
#   e ao anel radial gerado por world/roads/gardens.gd (middle=(739.87, 598.69),
#   place=12.89 m, ring=25.89 m, 8 caminhos radiais).
# - Corredor principal: Avenida da Liberdade (largura 15 m, calçada 4 m cada lado).
# - Rua icônica: Rua Galvão Bueno (largura 9 m, calçada 3 m cada lado).
# Mantém pista e faixas 100% livres de obstáculos; postes e pilares ficam na calçada.

const PLAZA_CENTER := Vector2(739.8713, 598.6906)
const PLAZA_PLACE_R := 12.8858
const PLAZA_RING_R := 25.8858
# Ângulos (rad) dos 8 caminhos radiais existentes em Praça da Liberdade (gardens.gd)
const PLAZA_WAY_ANGLES := [
	-2.1394, # way[0] (-0.5384, -0.8427)
	-1.3540, # way[1] ( 0.2152, -0.9766)
	-0.5686, # way[2] ( 0.8427, -0.5384)
	 0.2168, # way[3] ( 0.9766,  0.2152)
	 1.0022, # way[4] ( 0.5384,  0.8427)
	 1.7876, # way[5] (-0.2152,  0.9766)
	 2.5730, # way[6] (-0.8427,  0.5384)
	-2.9248, # way[7] (-0.9766, -0.2152) (oeste -> Rua Conselheiro Furtado)
]

# Polígono real da Praça da Liberdade (blk[59]) para limpar árvores/arbustos genéricos antigos
const PLAZA_POLY := [
	Vector2(694.5, 666.5),
	Vector2(785.3, 666.5),
	Vector2(771.3, 566.2),
	Vector2(769.3, 556.0),
	Vector2(764.6, 548.7),
	Vector2(757.2, 543.9),
	Vector2(746.6, 541.4),
	Vector2(699.8, 531.0),
	Vector2(694.5, 535.3),
]

# Cruzamentos reais ao longo da Av. da Liberdade e Galvão Bueno: [pos, raio_livre]
const JUNCTIONS := [
	[Vector2(560.0, 345.0), 14.0],
	[Vector2(685.0, 520.0), 15.0],
	[Vector2(795.0, 676.0), 13.0],
]

# Trechos retos da Avenida da Liberdade (network.res): [a, b, half_road, walk]
const AV_LIBERDADE := [
	[Vector2(560.0, 345.0), Vector2(578.6, 475.2), 7.5, 4.0],
	[Vector2(625.2, 520.0), Vector2(685.0, 520.0), 7.5, 4.0],
]

# Trechos retos da Rua Galvão Bueno (network.res): [a, b, half_road, walk]
const GALVAO_BUENO := [
	[Vector2(685.0, 520.0), Vector2(754.3, 535.4), 4.5, 3.0],
	[Vector2(778.6, 564.8), Vector2(795.0, 676.0), 4.5, 3.0],
]

# Posições dos 3 grandes Torii sobre vias e 1 Torii de pedestres na Praça:
# [pos_xz, forward_dir_xz, half_span, beam_h, is_street]
static func toriis() -> Array:
	var av0_dir := (Vector2(578.6, 475.2) - Vector2(560.0, 345.0)).normalized()
	var av1_dir := Vector2(1.0, 0.0)
	var gb1_dir := (Vector2(795.0, 676.0) - Vector2(778.6, 564.8)).normalized()
	var plaza_dir := Vector2.from_angle(PLAZA_WAY_ANGLES[7]) # aponta para oeste (Conselheiro Furtado)
	return [
		# Torii Norte (Av. da Liberdade)
		{"pos": Vector2(570.1, 416.0), "dir": av0_dir, "half_span": 8.6, "beam_h": 8.4, "scale": 1.0, "street": true, "plaque": "LIBERDADE"},
		# Torii Oeste (Av. da Liberdade, chegando na Praça / Galvão Bueno)
		{"pos": Vector2(655.0, 520.0), "dir": av1_dir, "half_span": 8.6, "beam_h": 8.4, "scale": 1.0, "street": true, "plaque": "LIBERDADE"},
		# Torii Galvão Bueno (lateral leste da Praça da Liberdade)
		{"pos": Vector2(786.8, 620.4), "dir": gb1_dir, "half_span": 5.65, "beam_h": 7.0, "scale": 0.82, "street": true, "plaque": "LIBERDADE"},
		# Torii da Praça (Entrada Oeste da Feirinha da Liberdade)
		{"pos": PLAZA_CENTER + plaza_dir * 38.0, "dir": -plaza_dir, "half_span": 3.85, "beam_h": 5.2, "scale": 0.64, "street": false, "plaque": "LIBERDADE"},
	]

# Lago de carpas + ponte vermelha arqueada (Taiko-bashi) no quadrante sul amplo
static func pond_center() -> Vector2:
	var mid_ang := (PLAZA_WAY_ANGLES[4] + PLAZA_WAY_ANGLES[5]) * 0.5
	return PLAZA_CENTER + Vector2.from_angle(mid_ang) * 43.0

static func pond_angle() -> float:
	return (PLAZA_WAY_ANGLES[4] + PLAZA_WAY_ANGLES[5]) * 0.5 + PI * 0.5

# Pavilhão japonês (Azumaya) no gramado norte da praça
static func pavilion_center() -> Vector2:
	var mid_ang := (PLAZA_WAY_ANGLES[0] + PLAZA_WAY_ANGLES[1]) * 0.5
	return PLAZA_CENTER + Vector2.from_angle(mid_ang) * 41.0

static func near_junction(p: Vector2, pad := 0.0) -> bool:
	for j: Array in JUNCTIONS:
		if p.distance_to(j[0]) < float(j[1]) + pad:
			return true
	return false

static func near_torii(p: Vector2, pad := 7.0) -> bool:
	for t: Dictionary in toriis():
		if p.distance_to(t.pos) < float(t.half_span) + pad:
			return true
	return false

# Retorna se um ponto (x, z) cai dentro da área renovada da Praça da Liberdade
# para ocultar árvores/arbustos genéricos antigos que atravessariam barracas ou lago.
static func clears_flora(at: Vector2) -> bool:
	if at.x < 690.0 or at.x > 790.0 or at.y < 527.0 or at.y > 671.0:
		return false
	return Geometry2D.is_point_in_polygon(at, PackedVector2Array(PLAZA_POLY))

# Também limpa árvores genéricas de calçada exatamente nos locais dos Torii.
static func clears_torii(at: Vector2) -> bool:
	for t: Dictionary in toriis():
		if bool(t.street) and at.distance_to(t.pos) < float(t.half_span) + 4.5:
			return true
	return false

static func clears_any(at: Vector2) -> bool:
	return clears_flora(at) or clears_torii(at)

# Barracas gastronômicas da Feirinha da Liberdade nos 8 quadrantes entre o círculo
# central (r=16 m) e o anel externo (r=29 m), viradas para o centro da feira.
static func food_stalls() -> Array:
	var menu := [
		{"key": "yakisoba", "jp": "やきそば", "pt": "YAKISOBA", "color": Color("1c3b72")},
		{"key": "takoyaki", "jp": "たこ焼き", "pt": "TAKOYAKI", "color": Color("1b435c")},
		{"key": "ramen",    "jp": "ラーメン", "pt": "RAMEN",    "color": Color("2a2b60")},
		{"key": "gyoza",    "jp": "ギョーザ", "pt": "GYOZA",    "color": Color("1d3f6b")},
		{"key": "taiyaki",  "jp": "たい焼き", "pt": "TAIYAKI",  "color": Color("5c1f35")},
		{"key": "matcha",   "jp": "抹茶・茶", "pt": "MATCHA",   "color": Color("204d34")},
		{"key": "tempura",  "jp": "てんぷら", "pt": "TEMPURA",  "color": Color("253766")},
		{"key": "kakigori", "jp": "かき氷",   "pt": "KAKIGORI", "color": Color("1c4a6e")},
	]
	var out := []
	for i in 8:
		var a0: float = PLAZA_WAY_ANGLES[i]
		var a1: float = PLAZA_WAY_ANGLES[(i + 1) % 8]
		if a1 < a0:
			a1 += TAU
		var mid := (a0 + a1) * 0.5
		var dir := Vector2.from_angle(mid)
		var pos := PLAZA_CENTER + dir * 19.3
		out.append({
			"pos": pos,
			"inward": -dir,
			"yaw": atan2(-dir.x, -dir.y),
			"menu": menu[i],
			"index": i,
		})
	return out

# Barracas artesanais com guarda-sóis coloridos no anel externo (r=34.5 m),
# desviando do lago de carpas e da entrada principal oeste.
static func umbrella_stalls() -> Array:
	var styles := [
		["rainbow", Color("d6322d")],
		["yellow",  Color("f0bd24")],
		["blue",    Color("2268b8")],
		["purple",  Color("7e3da8")],
		["coral",   Color("e85c45")],
		["teal",    Color("1e8c82")],
	]
	var out := []
	var slot := 0
	for i in 8:
		# pula a entrada oeste (entre way[6] e way[7] ou próximo ao lago)
		var a0: float = PLAZA_WAY_ANGLES[i]
		var a1: float = PLAZA_WAY_ANGLES[(i + 1) % 8]
		if a1 < a0:
			a1 += TAU
		var mid := (a0 + a1) * 0.5
		var dir := Vector2.from_angle(mid)
		var r := 31.0
		var pos := PLAZA_CENTER + dir * r
		if pos.distance_to(pond_center()) < 16.0:
			continue
		if not Geometry2D.is_point_in_polygon(pos, PackedVector2Array(PLAZA_POLY)):
			continue
		out.append({
			"pos": pos,
			"dir": dir,
			"style": styles[slot % styles.size()][0],
			"accent": styles[slot % styles.size()][1],
			"kind": slot % 3, # 0=daruma, 1=maneki-neko, 2=kimono
			"index": slot,
		})
		slot += 1
	return out

# Postes Suzuranto (vermelhos com travessa em torii e 3 lanternas creme):
# retorna [{pos, inward, scale, banner_kind}] onde inward aponta para o meio da pista.
static func suzurantos() -> Array:
	var out := []
	var idx := 0
	# Avenida da Liberdade (ambos os lados, com foco no trecho principal e continuação)
	for seg_i in AV_LIBERDADE.size():
		var seg: Array = AV_LIBERDADE[seg_i]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half_w: float = seg[2]
		var walk: float = seg[3]
		var length := a.distance_to(b)
		var fwd := (b - a) / length
		var right := Vector2(-fwd.y, fwd.x) # lado oeste (calçada das lojas)
		var step := 22.0 if seg_i <= 1 else 28.0
		var d := 14.0
		while d < length - 8.0:
			var center := a + fwd * d
			if not near_junction(center, 1.0):
				for side: float in [-1.0, 1.0]:
					var p := center + right * side * (half_w + 0.95)
					# Evita sobrepor os pilares dos Torii
					if near_torii(p, -0.5):
						continue
					# Se cair bem em cima de calçada da praça, mantém a margem livre
					if seg_i == 1 and side < 0.0 and p.distance_to(PLAZA_CENTER + Vector2.from_angle(PLAZA_WAY_ANGLES[7]) * 38.0) < 6.0:
						continue
					var banner := (idx % 3) if seg_i <= 1 else -1 # 0=sakura, 1=bamboo, 2=none
					out.append({
						"pos": p,
						"inward": -right * side,
						"scale": 1.0,
						"banner": banner if banner < 2 else -1,
						"index": idx,
						"street": true,
					})
					idx += 1
			d += step

	# Rua Galvão Bueno (ambos os lados, mais denso e com bandeiras nobori alternadas!)
	for seg_i in GALVAO_BUENO.size():
		var seg: Array = GALVAO_BUENO[seg_i]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half_w: float = seg[2]
		var length := a.distance_to(b)
		var fwd := (b - a) / length
		var right := Vector2(-fwd.y, fwd.x)
		var step := 17.5
		var d := 11.0
		while d < length - 7.0:
			var center := a + fwd * d
			if not near_junction(center, 1.0):
				for side: float in [-1.0, 1.0]:
					var p := center + right * side * (half_w + 0.72)
					if near_torii(p, -0.5):
						continue
					out.append({
						"pos": p,
						"inward": -right * side,
						"scale": 0.9,
						"banner": (idx % 2), # alterna sakura / bamboo
						"index": idx,
						"street": true,
					})
					idx += 1
			d += step

	# Suzurantos ornamentais no eixo de entrada oeste da Praça da Liberdade
	var entry_dir := Vector2.from_angle(PLAZA_WAY_ANGLES[7])
	var entry_side := Vector2(-entry_dir.y, entry_dir.x)
	for dist: float in [28.0, 34.0, 42.0]:
		for side: float in [-1.0, 1.0]:
			var p := PLAZA_CENTER + entry_dir * dist + entry_side * side * 4.4
			if Geometry2D.is_point_in_polygon(p, PackedVector2Array(PLAZA_POLY)):
				out.append({
					"pos": p,
					"inward": -entry_side * side,
					"scale": 0.88,
					"banner": idx % 2,
					"index": idx,
					"street": false,
				})
				idx += 1
	return out
