extends RefCounted
# Onde fica cada coisa da Praça da Sé, conforme as referências de 2026-12-31. Um lugar
# só: square.gd desenha, gardens.gd e grounds.gd deixam as pessoas nos caminhos, e
# tools/flora.gd e tools/scenery.gd não plantam nada aqui dentro.

# O que as ferramentas de vegetação deixam livre.
const CLEAR := Rect2(-46,-58,96,146)
const COMPASS := 12.0
# Raio dos degraus do marco zero.
const MONUMENT := 2.4
const PALM_X := 21.0
const BESIDE_X := 24.0

static func palms() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: float in [-1.0,1.0]:
		for k in 9:
			out.append(Vector2(s*PALM_X,-44.0+k*9.5))
		for z: float in [45.0,55.0,65.0,75.0]:
			out.append(Vector2(s*BESIDE_X,z))
	return out

# Canteiros de pedra, um em volta de cada palmeira da praça.
static func planters() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p in palms():
		if p.y<40:
			out.append(Rect2(p.x-2.2,p.y-3.0,4.4,6.0))
		else:
			out.append(Rect2(p.x-1.6,p.y-3.6,3.2,7.2))
	return out

static func lamps() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s: float in [-1.0,1.0]:
		for z: float in [-39.25,-20.25,-1.25,17.75,36.75]:
			out.append(Vector2(s*PALM_X,z))
		out.append(Vector2(s*20.5,60.0))
		out.append(Vector2(s*13.0,-47.0))
	return out

static func jacarandas() -> Array[Vector2]:
	return [Vector2(-31,-40),Vector2(31,-40),Vector2(-31,2),Vector2(31,6),Vector2(-29,62),Vector2(31,58)]

static func trees() -> Array[Vector2]:
	return [Vector2(-31,-20),Vector2(31,-19),Vector2(-30,24),Vector2(31,28),Vector2(-29,44),Vector2(31,42),Vector2(-27,77),Vector2(31,75)]

# Bancos, carrinhos e lixeiras: [x, z, para onde olham (x, z)].
static func benches() -> Array:
	var out := []
	for s: float in [-1.0,1.0]:
		for z: float in [-34.5,-25.0,22.0,31.5]:
			out.append([s*18.0,z,-s,0.0])
		# Ao lado da catedral.
		for z: float in [60.0,70.0]:
			out.append([s*21.0,z,s,0.0])
	return out

static func bins() -> Array:
	var out := []
	for s: float in [-1.0,1.0]:
		for z: float in [-31.8,24.7]:
			out.append([s*18.2,z,-s,0.0])
	return out

static func carts() -> Array:
	return [[-15.0,28.0,1.0,-0.3],[15.0,25.0,-1.0,-0.3],[-26.0,-31.0,1.0,0.2]]

# Metros para dentro de um canteiro ou do marco zero; negativo fora deles.
static func bed(at: Vector2) -> float:
	var best := MONUMENT-at.length()
	for r in planters():
		best = maxf(best,minf(minf(at.x-r.position.x,r.end.x-at.x),minf(at.y-r.position.y,r.end.y-at.y)))
	return clampf(best,-4.0,4.0)
