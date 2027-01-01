extends RefCounted
# Plano real do Novo Vale do Anhangabaú (alinhado aos eixos reais de planta_local.json,
# trechos.csv, fotos 006/007/008/009/013/028/030/068 e Google Street View):
# - Entre Av. São João (norte, z=-59) e Viaduto do Chá (sul, (-167,213)->(-9,191))
# - Entre Rua Formosa (oeste) e Rua Líbero Badaró (leste), acima do Túnel São João Paulo II
# - Theatro Municipal (-251.6, 140.2) olhando para a Praça Ramos de Azevedo e o vale.

const Z_SOUTH := 180.0
const Z_NORTH := -30.0
const HALF_W := 24.0       # Esplanada ampla: 48 m × 210 m alinhada ao corredor real
const PROMENADE_W := 12.0  # Tapete central claro de travertino: 24 m de largura
const LAMP_X := 13.8       # Colunata simétrica dos postes monumentais
const LAMP_H := 14.5       # Postes pretos altos com base chanfrada de concreto
const PLANTER_X := 20.5    # Canteiros tropicais nas duas bordas externas

# Retângulo folgado para suprimir árvores/arbustos antigos dentro do novo vale.
const CLEAR := Rect2(-148.0, -36.0, 114.0, 224.0)

# Centro X do vale em função de Z (segue exatamente o eixo real sobre o Túnel São João Paulo II,
# entre Rua Formosa a oeste e Rua Líbero Badaró a leste).
static func axis_x(z: float) -> float:
	return lerpf(-72.0, -112.0, clampf(inverse_lerp(Z_SOUTH, Z_NORTH, z), 0.0, 1.0))

static func to_world(dx: float, z: float) -> Vector2:
	return Vector2(axis_x(z) + dx, z)

static func yaw() -> float:
	return atan2(axis_x(Z_SOUTH) - axis_x(Z_NORTH), Z_SOUTH - Z_NORTH)

static func contains(at: Vector2) -> bool:
	if at.y < Z_NORTH - 4.0 or at.y > Z_SOUTH + 6.0:
		return false
	return absf(at.x - axis_x(at.y)) <= HALF_W + 4.5

# Posições dos postes monumentais (lado, z) em duas filas simétricas.
static func lampposts() -> Array:
	var out := []
	for k in 10:
		var z := lerpf(168.0, -18.0, float(k) / 9.0)
		for s: float in [-1.0, 1.0]:
			out.append([to_world(s * LAMP_X, z), s])
	return out

# Bicos da fonte seca interativa (4 fileiras longas ao longo do eixo central).
static func fountain_jets() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in 24:
		var z := lerpf(155.0, -12.0, float(k) / 23.0)
		for dx: float in [-4.8, -1.6, 1.6, 4.8]:
			out.append(to_world(dx, z))
	return out

# Pontos das palmeiras, árvores verdes, ipês roxos e bancos minimalistas.
static func trees_green() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in 12:
		var z := lerpf(162.0, -18.0, float(k) / 11.0)
		for s: float in [-1.0, 1.0]:
			if s < 0.0 and z < 110.0 and z > 62.0:
				continue # Livre para a arquibancada/skate de granito rosa!
			out.append(to_world(s * PLANTER_X, z))
	return out

static func ipes_purple() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for z: float in [140.0, 42.0, -8.0]:
		out.append(to_world(PLANTER_X + 0.8, z))
	out.append(to_world(-PLANTER_X - 0.8, 138.0))
	out.append(to_world(-PLANTER_X - 0.8, 8.0))
	return out

static func palms() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: float in [-1.0, 1.0]:
		for z: float in [172.0, 118.0, -20.0]:
			out.append(to_world(s * (PLANTER_X - 3.4), z))
	return out

# Palmeiras imperiais na frente do Theatro Municipal (-251.6, 140.2), voltadas para a Praça Ramos.
static func theatre_palms() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for z: float in [124.0, 132.0, 140.0, 148.0, 156.0]:
		out.append(Vector2(-225.0, z))
	return out

# Blocos minimalistas de concreto claro para sentar ao longo da esplanada.
static func cubes() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in 9:
		var z := lerpf(160.0, -12.0, float(k) / 8.0)
		for s: float in [-1.0, 1.0]:
			if s < 0.0 and z < 110.0 and z > 62.0:
				continue
			out.append(to_world(s * (LAMP_X + 2.6), z))
	return out

# Zona do skate e arquibancada em granito rosa (lado oeste).
const SKATE_Z0 := 66.0
const SKATE_Z1 := 106.0
const SKATE_DX_OUT := -23.5
const SKATE_DX_IN := -15.0
