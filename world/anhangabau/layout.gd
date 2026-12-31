extends RefCounted
# Plano real do Novo Vale do Anhangabaú (Centro de São Paulo), alinhado sobre o
# Túnel São João Paulo II entre o Viaduto do Chá (sul) e a Av. São João (norte).
# Dados reais: ~12 m de desnível histórico sob o Viaduto do Chá (8,6 m de vão livre
# no mapa), postes monumentais de até 18 m (14,5 m proporcionais aqui), fonte seca
# interativa (850 jatos na reforma) e pista de skate em granito rosa.

# Faixa central do corredor: segue o eixo do vale levemente inclinado para noroeste,
# afastada da pista oeste e da Av. São João ao norte (z ≈ -138).
const Z_SOUTH := -12.0
const Z_NORTH := -122.0
const HALF_W := 26.0       # Esplanada total: 52 m de largura × 110 m de comprimento (~5.720 m²)
const PROMENADE_W := 13.0  # Tapete central claro de travertino: 26 m de largura
const LAMP_X := 14.2       # Colunata simétrica dos postes monumentais
const LAMP_H := 14.5       # Postes pretos altos com base chanfrada de concreto
const PLANTER_X := 22.0    # Canteiros tropicais nas duas bordas externas

# Retângulo folgado para suprimir árvores/arbustos antigos dentro do novo vale.
const CLEAR := Rect2(-334.0, -126.0, 62.0, 118.0)

# Centro X do vale em função de Z (segue a calha real sobre o túnel, deslocado +14 m
# a leste da pista lateral oeste para nunca invadir as faixas de carro).
static func axis_x(z: float) -> float:
	return lerpf(-287.0, -308.0, clampf(inverse_lerp(Z_SOUTH, Z_NORTH, z), 0.0, 1.0))

static func to_world(dx: float, z: float) -> Vector2:
	return Vector2(axis_x(z) + dx, z)

static func yaw() -> float:
	# Local +Z points south (Z_SOUTH - Z_NORTH) so local +X points east into the esplanade.
	return atan2(axis_x(Z_SOUTH) - axis_x(Z_NORTH), Z_SOUTH - Z_NORTH)

static func contains(at: Vector2) -> bool:
	if at.y < Z_NORTH - 4.0 or at.y > Z_SOUTH + 6.0:
		return false
	return absf(at.x - axis_x(at.y)) <= HALF_W + 4.5

# Posições dos postes monumentais (lado, z) em duas filas simétricas.
static func lampposts() -> Array:
	var out := []
	for k in 8:
		var z := lerpf(-22.0, -112.0, float(k) / 7.0)
		for s: float in [-1.0, 1.0]:
			out.append([to_world(s * LAMP_X, z), s])
	return out

# Bicos da fonte seca interativa (4 fileiras longas ao longo do eixo central).
static func fountain_jets() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in 22:
		var z := lerpf(-24.0, -108.0, float(k) / 21.0)
		for dx: float in [-5.2, -1.8, 1.8, 5.2]:
			out.append(to_world(dx, z))
	return out

# Pontos das palmeiras, árvores verdes, ipês roxos e bancos minimalistas.
static func trees_green() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in 11:
		var z := lerpf(-24.0, -114.0, float(k) / 10.0)
		for s: float in [-1.0, 1.0]:
			if s < 0.0 and z < -54.0 and z > -98.0:
				continue # Livre para a arquibancada/skate de granito rosa!
			out.append(to_world(s * PLANTER_X, z))
	return out

static func ipes_purple() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for z: float in [-34.0, -76.0, -104.0]:
		out.append(to_world(PLANTER_X + 0.8, z))
	out.append(to_world(-PLANTER_X - 0.8, -32.0))
	out.append(to_world(-PLANTER_X - 0.8, -110.0))
	return out

static func palms() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: float in [-1.0, 1.0]:
		for z: float in [-16.0, -40.0, -116.0]:
			out.append(to_world(s * (PLANTER_X - 3.6), z))
	return out

# Na calçada do Theatro, entre ele e a Rua Formosa.
static func theatre_palms() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for z: float in [-56.0, -50.0, -44.0, -26.0, -20.0, -14.0]:
		out.append(Vector2(-348.0, z))
	return out

# Blocos minimalistas de concreto claro para sentar ao longo da esplanada.
static func cubes() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for k in 7:
		var z := lerpf(-28.0, -108.0, float(k) / 6.0)
		for s: float in [-1.0, 1.0]:
			if s < 0.0 and z < -56.0 and z > -98.0:
				continue
			out.append(to_world(s * (LAMP_X + 2.8), z))
	return out

# Zona do skate e arquibancada em granito rosa (lado oeste, inspirada no Memorial do Vale).
const SKATE_Z0 := -94.0
const SKATE_Z1 := -56.0
const SKATE_DX_OUT := -25.2
const SKATE_DX_IN := -16.2
