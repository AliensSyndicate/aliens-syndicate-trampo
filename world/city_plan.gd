extends RefCounted
# Plano do Centro de São Paulo: 2 km2 num quadrado de 1.414,21 m de lado, 1 unidade
# = 1 m, X para a direita, Z para baixo, Y para cima. A origem é o meio da Praça da
# Sé, que é também o centro exato do quadrado. Um só referencial para tudo; está
# descrito em roads/atlas.gd, com a origem dos dados. A Avenida Paulista é a margem sul.
const HALF := 707.10678
# Os setores formam uma grade de 8 x 8, maior que o quadrado: a fila de prédios que
# fecha a cidade fica do lado de fora do limite.
const SECTOR := 200.0
const COUNT := 8
const GRID := 800.0
const Relief = preload("city_relief.gd")

# Tudo o que se pode alcançar com o carro. O circuito periférico passa por dentro, a
# calçada de fora termina no limite e uma fila contínua de prédios fecha o resto.
const PLAYABLE_BOUNDS := Rect2(-HALF,-HALF,HALF*2,HALF*2)
# Daqui para dentro, até o limite acima, é só paisagem: ninguém chega lá.
const SCENIC_OUTER := 1300.0
# A área livre da Praça da Sé, para a largada circular dos dez carros.
const START_AREA := Rect2(-40,-38,80,76)

# 14 bairros, nas posições que têm entre si.
const DISTRICTS := {
	"Centro Histórico":Vector2(-155,-77),
	"Sé":Vector2(0,0),
	"São Bento":Vector2(-277,-253),
	"República":Vector2(-605,13),
	"Rua 25 de Março":Vector2(-249,-359),
	"Parque Dom Pedro II":Vector2(-18,-247),
	"Vale do Anhangabaú":Vector2(-302,-71),
	"Praça da Bandeira":Vector2(-291,64),
	"Consolação":Vector2(-600,440),
	"Bela Vista":Vector2(-255,540),
	"Bixiga":Vector2(-20,520),
	"Liberdade":Vector2(155,186),
	"Avenida Paulista":Vector2(0,680),
	"Luz":Vector2(-638,-543),
}

# 58 marcos, eixos e estações de metrô, no quarteirão certo:
# [nome, tipo, x, z, largura, comprimento].
const PLACES := [
	["Impostômetro","site",-189,-163,18,16],
	["Rua 25 de Março","axis",-258,-355,12,180],
	["Ladeira Porto Geral","axis",-205,-281,90,12],
	["Praça da Sé","park",0,0,80,76],
	["Catedral da Sé","site",0,62,36,40],
	["Viaduto do Chá","axis",-317,-6,110,14],
	["Shopping Light","site",-359,27,23,32],
	["Vale do Anhangabaú","park",-302,-71,42,84],
	["Theatro Municipal","site",-369,-35,35,30],
	["Mosteiro de São Bento","site",-253,-261,51,51],
	["Terminal Parque Dom Pedro II","site",-18,-243,85,60],
	["Mercado Municipal","site",-185,-484,68,60],
	["Pátio do Colégio","site",-41,-124,65,55],
	["Edifício Martinelli","site",-236,-119,37,37],
	["Edifício Altino Arantes","site",-241,-166,44,48],
	["Viaduto Santa Ifigênia","axis",-360,-221,110,14],
	["Largo São Francisco","park",-177,108,39,35],
	["Praça do Patriarca","park",-216,-48,39,35],
	["Galeria do Rock","site",-455,-83,34,34],
	["Praça Ramos de Azevedo","park",-371,-61,35,17],
	["Praça da República","park",-635,45,64,60],
	["Edifício Copan","site",-547,217,48,34],
	["Edifício Itália","site",-545,177,48,38],
	["Avenida São João","axis",-487,-110,400,16],
	["Avenida Ipiranga","axis",-568,-29,320,16],
	["Ipiranga × São João","axis",-554,-103,20,20],
	["Avenida São Luís","axis",-484,163,180,14],
	["Praça Roosevelt","park",-606,366,60,47],
	["Praça da Bandeira","park",-257,59,36,44],
	["Terminal Bandeira","site",-250,105,48,38],
	["Avenida Prestes Maia","axis",-408,-387,18,220],
	["Túnel São João Paulo II","axis",-314,-91,18,160],
	["Rua da Consolação","axis",-589,291,18,300],
	["Rua Augusta","axis",-560,464,14,300],
	["Avenida Brigadeiro Luís Antônio","axis",-32,410,16,420],
	["Avenida Nove de Julho","axis",-372,290,20,300],
	["Praça da Liberdade","park",135,206,65,55],
	["Rua Galvão Bueno","axis",265,349,12,240],
	["Rua Treze de Maio","axis",178,558,12,260],
	["Praça Dom Orione","park",-152,539,58,55],
	["Escadaria do Bixiga","site",-48,539,22,52],
	["Ligação Leste-Oeste","axis",-170,340,680,18],
	["Avenida Paulista","axis",0,690,1000,24],
	["MASP","site",-395,646,72,44],
	["Mirante 9 de Julho","park",-430,612,51,22],
	["Túnel Nove de Julho","axis",-388,555,18,140],
	["Parque Trianon","park",-394,722,60,28],
	["Parque Ibirapuera","park",608,300,110,300],
	["Edifício da FIESP","site",-250,722,44,28],
	["Méqui 1000","site",-500,722,48,28],
	["Edifício Gazeta","site",50,648,56,36],
	["Conjunto Nacional","site",-615,722,60,28],
	["Estação da Luz","site",-634,-568,100,72],
	["Pinacoteca","site",-645,-638,55,48],
	["Metrô Consolação","metro",-640,664,8,5],
	["Metrô Brigadeiro","metro",130,664,8,5],
	["Metrô Sé","metro",-28,-41.5,8,6],
	["Metrô São Bento","metro",-263,-223,8,6],
	["Metrô República","metro",-560,63,8,6],
	["Metrô Anhangabaú","metro",-327,100,8,6],
	["Metrô Trianon-MASP","metro",-244,700,8,5],
]

# Landmarks that a car drives into: where they look, and how many metres of the lot from
# there on are open ground. Pillars, kiosks and monuments stand on it.
# Where people walk on a lot whose station or building is drawn and made solid by the game.
const FORECOURTS := {"Estação da Luz":Rect2(-682,-542,96,9.5)}
# What the game draws itself on those lots: nothing is planted on it.
const DRAWN := [Rect2(-684,-605,101,63)]
const OPEN_SITES := {
	"Estação da Luz":[Vector2.DOWN,INF],
	"MASP":[Vector2.DOWN,INF],
	"Terminal Parque Dom Pedro II":[Vector2.DOWN,INF],
	"Terminal Bandeira":[Vector2.DOWN,INF],
	"Escadaria do Bixiga":[Vector2.DOWN,INF],
	"Pátio do Colégio":[Vector2.LEFT,16.0],
}

# The lot of a landmark: what is built, and what is open in front of it. Either may be empty.
static func halves(place: Array) -> Array[Rect2]:
	var size := Vector2(place[4],place[5])
	var lot := Rect2(Vector2(place[2],place[3])-size/2,size)
	if not place[0] in OPEN_SITES:
		return [lot,Rect2()]
	var way: Vector2 = OPEN_SITES[place[0]][0]
	var deep: float = OPEN_SITES[place[0]][1]
	if deep>=absf(size.dot(way)):
		return [Rect2(),lot]
	var side := SIDE_LEFT if way.x<0 else SIDE_RIGHT if way.x>0 else SIDE_TOP if way.y<0 else SIDE_BOTTOM
	var built := lot.grow_side(side,-deep)
	return [built,lot.grow_side((side+2)%4 as Side,deep-absf(size.dot(way)))]

# As people say them, instead of how the city writes them.
const SAID := {"Rua Vinte e Cinco de Março":"Rua 25 de Março","Avenida Vinte e Três de Maio":"Avenida 23 de Maio",
	"Rua Vinte e Quatro de Maio":"Rua 24 de Maio","Avenida Radial Leste-Oeste":"Radial Leste-Oeste"}

static func said(street: String) -> String:
	return SAID.get(street,street)

static func sector(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((p.x+GRID)/SECTOR),0,COUNT-1),
		clampi(floori((p.z+GRID)/SECTOR),0,COUNT-1))

static func bounds(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell)*SECTOR-Vector2.ONE*GRID,Vector2.ONE*SECTOR)

static func nearby(players: PackedVector3Array,margin: float) -> Dictionary:
	var found := {}
	for player in players:
		var low := sector(player-Vector3.ONE*margin)
		var high := sector(player+Vector3.ONE*margin)
		for x in range(low.x,high.x+1):
			for z in range(low.y,high.y+1):
				found[Vector2i(x,z)] = true
	return found

static func point(x: float,z: float) -> Vector3:
	return Vector3(x,Relief.terrain(x,z),z)

static func nearest_district(p: Vector3) -> String:
	var best := ""
	var best_d2 := INF
	for title: String in DISTRICTS:
		var c: Vector2 = DISTRICTS[title]
		var world_c := point(c.x,c.y)
		var d2 := Vector2(p.x-world_c.x,p.z-world_c.z).length_squared()
		if d2<best_d2:
			best_d2 = d2
			best = title
	return best
