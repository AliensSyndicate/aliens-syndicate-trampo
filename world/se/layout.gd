extends RefCounted
# Onde fica cada coisa da Praça da Sé real (centro em 490.2, 182.0 no mapa 3 km²).
# Um lugar só: square.gd desenha, gardens.gd e grounds.gd deixam as pessoas nos caminhos,
# e tools/flora.gd e tools/scenery.gd não plantam nada aqui dentro.

const CENTER := Vector2(490.5, 194.5)
# Bloco real da Praça da Sé (blk[68]: x 429..551, z 148..238).
const CLEAR := Rect2(436.0, 154.0, 108.0, 74.0)
const COMPASS := 12.0
# Raio dos degraus do marco zero.
const MONUMENT := 2.4
const PALM_X := 24.0
const BESIDE_X := 36.0

static func palms() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: float in [-1.0,1.0]:
		for k in 5:
			out.append(CENTER + Vector2(s*PALM_X, -20.0 + k*10.0))
		for z: float in [-15.0, 0.0, 15.0]:
			out.append(CENTER + Vector2(s*BESIDE_X, z))
	return out

# Canteiros de pedra, um em volta de cada palmeira da praça.
static func planters() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p in palms():
		out.append(Rect2(p.x-2.0, p.y-2.6, 4.0, 5.2))
	return out

static func lamps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: float in [-1.0,1.0]:
		for z: float in [-15.0, 0.0, 15.0]:
			out.append(CENTER + Vector2(s*PALM_X, z))
		out.append(CENTER + Vector2(s*14.0, -24.0))
	return out

static func jacarandas() -> Array[Vector2]:
	return [
		CENTER + Vector2(-42.0, -20.0), CENTER + Vector2(42.0, -20.0),
		CENTER + Vector2(-42.0, 20.0), CENTER + Vector2(42.0, 20.0),
	]

static func trees() -> Array[Vector2]:
	return [
		CENTER + Vector2(-44.0, 0.0), CENTER + Vector2(44.0, 0.0),
		CENTER + Vector2(-32.0, 24.0), CENTER + Vector2(32.0, 24.0),
	]

# Bancos, carrinhos e lixeiras: [x, z, para onde olham (x, z)].
static func benches() -> Array:
	var out := []
	for s: float in [-1.0,1.0]:
		for z: float in [-12.0, 12.0]:
			out.append([CENTER.x + s*18.0, CENTER.y + z, -s, 0.0])
		out.append([CENTER.x + s*30.0, CENTER.y + 18.0, s, 0.0])
	return out

static func bins() -> Array:
	var out := []
	for s: float in [-1.0,1.0]:
		for z: float in [-8.0, 8.0]:
			out.append([CENTER.x + s*18.2, CENTER.y + z, -s, 0.0])
	return out

static func carts() -> Array:
	return [
		[CENTER.x - 15.0, CENTER.y + 20.0, 1.0, -0.3],
		[CENTER.x + 15.0, CENTER.y + 20.0, -1.0, -0.3],
		[CENTER.x - 28.0, CENTER.y - 20.0, 1.0, 0.2],
	]

# Metros para dentro de um canteiro ou do marco zero; negativo fora deles.
static func bed(at: Vector2) -> float:
	var best := MONUMENT - at.distance_to(CENTER)
	for r in planters():
		best = maxf(best,minf(minf(at.x-r.position.x,r.end.x-at.x),minf(at.y-r.position.y,r.end.y-at.y)))
	return clampf(best,-4.0,4.0)
