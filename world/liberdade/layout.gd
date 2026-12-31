extends RefCounted
# Layout central da região da Liberdade (São Paulo):
# - Praça da Liberdade (blk[75], área 17.392 m²), alinhada exatamente ao centro
#   e ao anel radial gerado por world/roads/gardens.gd (middle=(122.05, 199.78),
#   place=16 m, ring=29 m, 8 caminhos radiais).
# - Corredor principal: Avenida da Liberdade (largura 14 m, calçada 4 m cada lado).
# - Rua icônica: Rua Galvão Bueno (largura 9 m, calçada 3 m cada lado).
# Mantém pista e faixas 100% livres de obstáculos; postes e pilares ficam na calçada.

const PLAZA_CENTER := Vector2(122.05, 199.78)
const PLAZA_PLACE_R := 16.0
const PLAZA_RING_R := 29.0
# Ângulos (rad) dos 8 caminhos radiais existentes em Praça da Liberdade (gardens.gd)
const PLAZA_WAY_ANGLES := [
	-2.3056, # way[0] -132.1° (noroeste)
	-1.5202, # way[1]  -87.1° (norte)
	-0.7348, # way[2]  -42.1° (nordeste)
	 0.0506, # way[3]    2.9° (leste)
	 0.8360, # way[4]   47.9° (sudeste)
	 1.6214, # way[5]   92.9° (sul)
	 2.4068, # way[6]  137.9° (sudoeste)
	-3.0910, # way[7] -177.1° (oeste -> Av. da Liberdade)
]

# Polígono aproximado da Praça da Liberdade para limpar árvores/arbustos genéricos antigos
const PLAZA_POLY := [
	Vector2(111.0, 299.0),
	Vector2(211.0, 223.0),
	Vector2(190.0, 192.0),
	Vector2(138.0, 141.0),
	Vector2(70.0, 96.0),
	Vector2(33.0, 104.0),
	Vector2(68.0, 215.0),
]

# Cruzamentos ao longo da Av. da Liberdade e Galvão Bueno: [pos, raio_livre]
const JUNCTIONS := [
	[Vector2(17.0, 93.0), 15.0],
	[Vector2(114.0, 321.0), 17.0],
	[Vector2(165.0, 385.0), 13.0],
	[Vector2(245.0, 445.0), 13.0],
	[Vector2(340.0, 500.0), 15.0],
	[Vector2(174.0, 267.0), 13.5],
	[Vector2(225.0, 325.0), 12.0],
	[Vector2(285.0, 372.0), 12.0],
]

# Trechos da Avenida da Liberdade: [a, b, half_road, walk]
# O trecho principal (0) tem pequena curva perto de z=216 -> dividido em 2 retas precisas!
const AV_LIBERDADE := [
	[Vector2(17.0, 93.0), Vector2(58.5, 216.5), 7.0, 4.0],
	[Vector2(58.5, 216.5), Vector2(114.0, 321.0), 7.0, 4.0],
	[Vector2(114.0, 321.0), Vector2(165.0, 385.0), 7.0, 4.0],
	[Vector2(165.0, 385.0), Vector2(245.0, 445.0), 7.0, 4.0],
	[Vector2(245.0, 445.0), Vector2(340.0, 500.0), 7.0, 4.0],
]

# Trechos da Rua Galvão Bueno: [a, b, half_road, walk]
const GALVAO_BUENO := [
	[Vector2(174.0, 267.0), Vector2(225.0, 325.0), 4.5, 3.0],
	[Vector2(225.0, 325.0), Vector2(285.0, 372.0), 4.5, 3.0],
	[Vector2(285.0, 372.0), Vector2(335.0, 430.0), 4.5, 3.0],
]

# Posições dos 3 grandes Torii sobre vias e 1 Torii de pedestres na Praça:
# [pos_xz, forward_dir_xz, half_span, beam_h, is_street]
static func toriis() -> Array:
	var av0_dir := (Vector2(58.5, 216.5) - Vector2(17.0, 93.0)).normalized()
	var av1_dir := (Vector2(114.0, 321.0) - Vector2(58.5, 216.5)).normalized()
	var gb0_dir := (Vector2(225.0, 325.0) - Vector2(174.0, 267.0)).normalized()
	var plaza_dir := Vector2.from_angle(PLAZA_WAY_ANGLES[7]) # aponta para oeste (Av. da Liberdade)
	return [
		# Torii Norte (Av. da Liberdade): enquadra a Catedral da Sé ao olhar para o norte!
		{"pos": Vector2(46.2, 179.9), "dir": av0_dir, "half_span": 8.35, "beam_h": 8.4, "scale": 1.0, "street": true, "plaque": "LIBERDADE"},
		# Torii Sul (Av. da Liberdade): marco de entrada vindo da Radial / Paulista
		{"pos": Vector2(91.3, 279.4), "dir": av1_dir, "half_span": 8.35, "beam_h": 8.4, "scale": 1.0, "street": true, "plaque": "LIBERDADE"},
		# Torii Galvão Bueno: escala de rua fiel às referências 2 e 3
		{"pos": Vector2(197.5, 293.8), "dir": gb0_dir, "half_span": 5.65, "beam_h": 7.0, "scale": 0.82, "street": true, "plaque": "LIBERDADE"},
		# Torii da Praça (Entrada Oeste da Feirinha da Liberdade)
		{"pos": PLAZA_CENTER + plaza_dir * 45.0, "dir": -plaza_dir, "half_span": 3.85, "beam_h": 5.2, "scale": 0.64, "street": false, "plaque": "LIBERDADE"},
	]

# Lago de carpas + ponte vermelha arqueada (Taiko-bashi) no quadrante sul-sudoeste amplo
static func pond_center() -> Vector2:
	var mid_ang := (PLAZA_WAY_ANGLES[5] + PLAZA_WAY_ANGLES[6]) * 0.5 # ~115.4°
	return PLAZA_CENTER + Vector2.from_angle(mid_ang) * 46.0

static func pond_angle() -> float:
	return (PLAZA_WAY_ANGLES[5] + PLAZA_WAY_ANGLES[6]) * 0.5 + PI * 0.5

# Pavilhão japonês (Azumaya) no amplo gramado norte da praça
static func pavilion_center() -> Vector2:
	var mid_ang := (PLAZA_WAY_ANGLES[0] + PLAZA_WAY_ANGLES[1]) * 0.5 # ~-109.6°
	return PLAZA_CENTER + Vector2.from_angle(mid_ang) * 45.0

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
	if at.x < 30.0 or at.x > 216.0 or at.y < 93.0 or at.y > 304.0:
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
		var pos := PLAZA_CENTER + dir * 22.3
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
		var r := 34.8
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
					if seg_i == 0 and side < 0.0 and p.distance_to(PLAZA_CENTER + Vector2.from_angle(PLAZA_WAY_ANGLES[7]) * 45.0) < 6.0:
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
	for dist: float in [33.0, 41.0, 52.0]:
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
