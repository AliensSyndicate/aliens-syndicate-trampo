extends RefCounted
# Plano real do Centro de São Paulo e Avenida Paulista: 3 km² num quadrado de
# 1.732,05 m de lado, 1 unidade = 1 m, X para a direita, Z para baixo, Y para cima.
# Origem no centro exato do quadrado; deslocamento (-866.0254, -866.0254) em relação
# às coordenadas locais de docs/TRAMPO_Dados.zip. O norte aponta para cima e à esquerda
# (giro de 47° no Centro em escala 1:1; giro de 42° na Paulista em escala 61%).
# Limite sul: Alameda Santos.
const HALF := 866.0254
# Os setores formam uma grade de 10 x 10 (200 m cada), cobrindo ±1000 m com folga
# para a fila de prédios que fecha a cidade além do limite.
const SECTOR := 200.0
const COUNT := 10
const GRID := 1000.0
const Relief = preload("city_relief.gd")

# Tudo o que se pode alcançar com o carro.
const PLAYABLE_BOUNDS := Rect2(-HALF,-HALF,HALF*2,HALF*2)
# Daqui para dentro, até o limite acima, é só paisagem: ninguém chega lá.
const SCENIC_OUTER := 1500.0
# Área livre da Praça da Sé real (doc 1356.3, 1048.0 -> game 490.2, 182.0).
const START_CENTER := Vector2(490.5, 194.5)
const START_AREA := Rect2(450.5, 156.5, 80.0, 76.0)

# Bairros reais dentro dos 3 km² (sem Luz e sem Bixiga/Ibirapuera, que ficam fora).
const DISTRICTS := {
	"Mercado Municipal":Vector2(97.4,-791.7),
	"Rua 25 de Março":Vector2(105.4,-352.7),
	"Parque Dom Pedro II":Vector2(566.6,-273.4),
	"São Bento":Vector2(-31.5,-257.2),
	"Santa Ifigênia":Vector2(-234.0,-265.8),
	"Centro Histórico":Vector2(140.0,-40.0),
	"Vale do Anhangabaú":Vector2(-139.2,32.0),
	"Sé":Vector2(490.2,182.0),
	"República":Vector2(-678.7,324.8),
	"Praça da Bandeira":Vector2(37.6,567.0),
	"Liberdade":Vector2(750.3,666.9),
	"Avenida Paulista":Vector2(154.5,769.1),
}

# Marcos reais, eixos e estações de metrô dentro dos 3 km²:
# [nome, tipo, x, z, largura, comprimento].
# Coordenadas obtidas de docs/TRAMPO_Dados.zip (marcos.csv e projeção azimutal
# equidistante oficial do LEIA-ME.txt), centradas em (-866.0254, -866.0254).
const PLACES := [
	# --- 15 marcos oficiais de marcos.csv ---
	["Mercado Municipal","site",97.4,-791.7,68,60],
	["Rua 25 de Março","axis",105.4,-352.7,12,240],
	["Ladeira Porto Geral","axis",74.3,-291.1,14,130],
	["Praça da Sé","park",490.5,194.5,80,76],
	["Praça da Liberdade","park",745.0,636.4,65,55],
	["Vale do Anhangabaú","park",-142.9,-5.5,46,110],
	["Prefeitura • Matarazzo","site",28.6,243.7,48,42],
	["Viaduto do Chá","axis",-77.5,201.3,180,14],
	["Viaduto Santa Ifigênia","axis",-234.0,-265.8,220,12],
	["Praça da República","park",-679.0,348.5,90,90],
	["Terminal Bandeira","site",37.6,567.0,56,42],
	["Galeria do Rock","site",-397.0,74.5,38,38],
	["Theatro Municipal","site",-250.1,155.4,44,38],
	["Avenida Paulista","axis",154.5,769.1,1400,24],
	["MASP","site",-151.5,725.5,72,44],
	["Mirante do MASP","park",-151.5,695.5,68,17],
	# --- Referências arquitetônicas adicionais dentro do recorte ---
	["Catedral da Sé","site",522.5,276.5,42,48],
	["Pátio do Colégio","site",263.8,1.8,65,55],
	["Mosteiro de São Bento","site",-8.0,-270.3,52,52],
	["Edifício Martinelli","site",-32.6,-80.5,40,40],
	["Edifício Altino Arantes","site",53.8,-109.4,44,48],
	["Impostômetro","site",120.3,-83.7,18,16],
	["Praça do Patriarca","park",105.2,181.4,42,36],
	["Shopping Light","site",-71.0,261.3,36,42],
	["Largo São Francisco","park",197.8,361.3,42,36],
	["Praça Ramos de Azevedo","park",-184.2,155.0,44,28],
	["Terminal Parque Dom Pedro II","site",572.7,-261.5,85,60],
	["Edifício Copan","site",-557.0,644.1,54,36],
	["Edifício Itália","site",-578.0,555.1,48,38],
	# --- Paulista (escala 61%, até Alameda Santos) ---
	["Edifício da FIESP","site",-15.5,735.5,44,28],
	["Méqui 1000","site",-344.3,733.5,40,24],
	["Edifício Gazeta","site",357.7,740.5,48,28],
	["Conjunto Nacional","site",-536.6,795.6,52,26],
	["Parque Trianon","park",-185.7,818.0,60,30],
	# --- Eixos principais ---
	["Avenida do Estado","axis",450.0,-550.0,22,500],
	["Avenida Prestes Maia","axis",-300.0,-450.0,20,400],
	["Avenida São João","axis",-410.0,15.0,400,16],
	["Avenida Ipiranga","axis",-610.0,120.0,18,600],
	["Avenida São Luís","axis",-470.0,560.0,220,14],
	["Avenida Nove de Julho","axis",-105.0,500.0,18,400],
	["Avenida Brigadeiro Luís Antônio","axis",380.0,640.0,16,300],
	["Avenida Vinte e Três de Maio","axis",320.0,580.0,21,400],
	["Avenida da Liberdade","axis",660.0,520.0,16,350],
	["Avenida Rangel Pestana","axis",720.0,-320.0,16,400],
	["Alameda Santos","axis",0.0,850.0,1400,10],
	# --- Estações de metrô dentro dos 3 km² ---
	["Metrô Sé","metro",462.8,156.3,8,6],
	["Metrô São Bento","metro",-11.8,-215.0,8,6],
	["Metrô República","metro",-613.4,344.1,8,6],
	["Metrô Anhangabaú","metro",-71.3,363.6,8,6],
	["Metrô Consolação","metro",-537.7,775.9,8,5],
	["Metrô Trianon-MASP","metro",2.7,789.4,8,5],
	["Metrô Brigadeiro","metro",534.6,737.7,8,5],
]

const FORECOURTS := {}
const DRAWN := []
const OPEN_SITES := {
	"MASP":[Vector2.DOWN,INF],
	"Terminal Parque Dom Pedro II":[Vector2.DOWN,INF],
	"Terminal Bandeira":[Vector2.DOWN,INF],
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
	"Rua Vinte e Quatro de Maio":"Rua 24 de Maio","Avenida Radial Leste-Oeste":"Radial Leste-Oeste",
	"Rua 13 de Maio":"Rua Treze de Maio"}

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
