extends RefCounted
# Plano do Parque Ibirapuera reduzido: as três quadras do canto leste viradas numa só.
# Quem pinta o chão (roads/gardens.gd), quem espalha as pessoas (grounds.gd), as árvores
# (scenery.gd) e o desenho do parque (park.gd) leem daqui.
# Norte é -Z. De cima para baixo: auditório e Oca, marquise, lago, obelisco.

const TITLE := "Parque Ibirapuera"
# Um ponto que só o parque contém.
const MIDDLE := Vector2(608,300)
# Folga à volta de tudo que está no parque, para descartar de longe.
const BOX := Rect2(525,20,170,570)

const LAKE := Vector2(610,322)
const LAKE_RADII := Vector2(40,66)
# Distância da ciclovia à margem.
const CYCLE := 8.0
const CYCLE_WIDTH := 4.0

const AUDITORIO := Rect2(632,80,30,38)
const OCA := Vector2(580,100)
const OCA_RADIUS := 23.0
const OBELISCO := Vector2(612,488)
const OBELISCO_PLACE := 17.0
# Linha do meio da marquise e sua largura.
const MARQUISE := [Vector2(552,178),Vector2(574,166),Vector2(596,176),Vector2(616,196),Vector2(640,204),Vector2(668,192)]
const MARQUISE_WIDTH := 16.0
const MARQUISE_HIGH := 7.0

# Alamedas: [meia largura, pontos].
const PATHS := [
	[7.0,[Vector2(610,36),Vector2(610,130),Vector2(610,192),Vector2(610,246)]],
	[5.0,[Vector2(538,140),Vector2(610,140),Vector2(682,140)]],
	[4.0,[Vector2(647,118),Vector2(647,140)]],
	[4.0,[Vector2(580,123),Vector2(580,140)]],
	[5.0,[Vector2(536,250),Vector2(575,246),Vector2(610,246),Vector2(682,250)]],
	[6.0,[Vector2(610,398),Vector2(612,470)]],
	[5.0,[Vector2(538,418),Vector2(610,418),Vector2(682,418)]],
	[4.0,[Vector2(612,505),Vector2(612,566)]],
	[4.0,[Vector2(556,488),Vector2(682,488)]],
]

# Grade do parque: tanto de grade e tanto de portão aberto, em metros.
const FENCE_RUN := 22.0
const GATE := 14.0
const FENCE_IN := 0.9

# Margem do lago; `out` metros para fora dela.
static func shore(out := 0.0,many := 64) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in many:
		var a := TAU*i/many
		var wave := 1.0+0.07*sin(3*a+0.6)+0.04*cos(5*a)
		line.append(LAKE+Vector2(cos(a)*(LAKE_RADII.x*wave+out),sin(a)*(LAKE_RADII.y*wave+out)))
	return line

static func to_line(at: Vector2,line: Array,closed := false) -> float:
	var best := INF
	for i in line.size()-(0 if closed else 1):
		best = minf(best,Geometry2D.get_closest_point_to_segment(at,line[i],line[(i+1)%line.size()]).distance_to(at))
	return best

# Metros para dentro da grama; negativo sobre piso, água ou construção.
static func grass(at: Vector2) -> float:
	var ring := Array(shore(CYCLE,48))
	var deep := to_line(at,ring,true)-CYCLE_WIDTH
	if Geometry2D.is_point_in_polygon(at,PackedVector2Array(ring)):
		# Entre a ciclovia e a água há grama; dentro d'água não.
		deep = minf(deep,to_line(at,Array(shore(2.0,48)),true))
		if Geometry2D.is_point_in_polygon(at,shore(2.0,48)):
			deep = -4.0
	for path: Array in PATHS:
		deep = minf(deep,to_line(at,path[1])-path[0])
	deep = minf(deep,to_line(at,MARQUISE)-MARQUISE_WIDTH/2)
	deep = minf(deep,at.distance_to(OBELISCO)-OBELISCO_PLACE)
	deep = minf(deep,at.distance_to(OCA)-OCA_RADIUS-4)
	deep = minf(deep,at.distance_to(at.clamp(AUDITORIO.position,AUDITORIO.end+Vector2(0,12)))-2)
	return deep

# Uma pessoa não atravessa o lago nem as construções.
static func blocks_walk(from: Vector2,to: Vector2) -> bool:
	if not BOX.has_point(from) and not BOX.has_point(to):
		return false
	var steps := ceili(from.distance_to(to))+1
	var water := shore(1.0,48)
	for i in steps+1:
		var p := from.lerp(to,float(i)/steps)
		if Geometry2D.is_point_in_polygon(p,water) or p.distance_to(OCA)<OCA_RADIUS+1 or AUDITORIO.grow(1).has_point(p) or p.distance_to(OBELISCO)<5:
			return true
	return false

# Pontos por onde as pessoas passeiam.
static func walks(step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var lines := PATHS.map(func(p): return p[1])
	var ring := Array(shore(CYCLE+4.0,48))
	ring.append(ring[0])
	lines.append(ring)
	lines.append(MARQUISE)
	for line: Array in lines:
		var left := 0.0
		for i in line.size()-1:
			var length: float = line[i].distance_to(line[i+1])
			while left<length:
				out.append(line[i].lerp(line[i+1],left/length))
				left += step
			left -= length
	return out

# [x, z, giro, tamanho, tipo] das árvores; tipo como em scenery.gd: verde, roxa, palmeira.
static func trees(outline: PackedVector2Array) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = 1954
	var out := []
	var x := BOX.position.x
	while x<BOX.end.x:
		var z := BOX.position.y
		while z<BOX.end.y:
			var at := Vector2(x+random.randf_range(-3,3),z+random.randf_range(-3,3))
			var luck := random.randf()
			var yaw := random.randf()*TAU
			var size := random.randf_range(0.8,1.1)
			z += 11.0
			if luck>0.85 or grass(at)<2.5 or not Geometry2D.is_point_in_polygon(at,outline) or to_line(at,Array(outline),true)<4.0:
				continue
			# Roxas os jacarandás, palmeiras perto da água.
			var kind := 1 if random.randf()<0.22 else 0
			if to_line(at,Array(shore(0,32)),true)<18 and random.randf()<0.45:
				kind = 2
			out.append([at.x,at.y,yaw,size,kind])
		x += 11.0
	return out

# O contorno da quadra do parque na malha.
static func outline(net: Resource) -> PackedVector2Array:
	for b: Dictionary in net.blocks:
		if b.kind=="parque" and Geometry2D.is_point_in_polygon(MIDDLE,b.outline):
			return b.outline
	return PackedVector2Array()
