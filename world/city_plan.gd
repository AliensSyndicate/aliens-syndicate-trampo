extends RefCounted
# Plano de implantação métrico OFICIAL do Centro de São Paulo (Norte = -Z, Leste = +X).
# Coordenadas projetadas diretamente do OpenStreetMap (ODbL) no recorte:
#   lat: -23.5692 .. -23.5328 | lon: -46.6625 .. -46.6260
# Condensado em [-944..944] dentro do mapa jogável de 2.000 x 2.000 m (4 km²).
const HALF := 1000.0
const SECTOR := 200.0
const COUNT := 10
const Relief = preload("city_relief.gd")
const SPData = preload("sp_osm_data.gd")

const PERIM_WEST := -944
const PERIM_EAST := 944
const PERIM_NORTH := -944
const PERIM_SOUTH := 944
const PLAYABLE_BOUNDS := Rect2(-952,-952,1904,1904)
const SCENIC_OUTER := 1600.0

# 14 bairros oficiais nas suas coordenadas reais do OpenStreetMap.
const DISTRICTS := {
	"Centro Histórico":Vector2(504.3,-176.4),
	"Sé":Vector2(535.4,-36.3),
	"São Bento":Vector2(535.4,-383.8),
	"República":Vector2(90.5,-409.8),
	"Rua 25 de Março":Vector2(633.6,-440.9),
	"Parque Dom Pedro II":Vector2(731.9,-207.5),
	"Vale do Anhangabaú":Vector2(385.4,-269.7),
	"Praça da Bandeira":Vector2(297.4,-166.0),
	"Consolação":Vector2(-504.3,155.6),
	"Bela Vista":Vector2(-219.8,311.2),
	"Bixiga":Vector2(-7.8,472.0),
	"Liberdade":Vector2(556.1,217.8),
	"Avenida Paulista":Vector2(-530.2,596.5),
	"Luz":Vector2(462.9,-829.9),
}

# 57 marcos, eixos e estações de metrô oficiais nas suas coordenadas reais.
const PLACES := [
	["Impostômetro","site",566.4,-290.5,18,16],
	["Rua 25 de Março","axis",633.6,-440.9,12,180],
	["Ladeira Porto Geral","axis",654.3,-332.0,90,12],
	["Praça da Sé","park",535.4,-36.3,70,50],
	["Catedral da Sé","site",525.0,10.4,60,60],
	["Viaduto do Chá","axis",359.5,-212.7,110,14],
	["Vale do Anhangabaú","park",385.4,-269.7,60,120],
	["Theatro Municipal","site",292.3,-295.6,58,50],
	["Mosteiro de São Bento","site",535.4,-383.8,60,60],
	["Terminal Parque Dom Pedro II","site",731.9,-207.5,85,60],
	["Mercado Municipal","site",778.5,-482.4,80,70],
	["Pátio do Colégio","site",607.8,-150.4,65,55],
	["Edifício Martinelli","site",473.3,-290.5,44,44],
	["Edifício Altino Arantes","site",525.0,-274.9,44,48],
	["Viaduto Santa Ifigênia","axis",457.8,-420.1,110,14],
	["Largo São Francisco","park",375.0,-67.4,55,50],
	["Praça do Patriarca","park",421.6,-181.5,55,50],
	["Galeria do Rock","site",281.9,-373.5,48,48],
	["Praça Ramos de Azevedo","park",333.6,-269.7,50,24],
	["Praça da República","park",90.5,-409.8,75,65],
	["Edifício Copan","site",-7.8,-228.2,68,48],
	["Edifício Itália","site",38.8,-290.5,48,38],
	["Avenida São João","axis",168.1,-440.9,360,16],
	["Avenida Ipiranga","axis",178.5,-389.0,320,16],
	["Ipiranga × São João","axis",219.8,-409.8,20,20],
	["Avenida São Luís","axis",90.5,-217.8,180,14],
	["Praça Roosevelt","park",-121.6,-119.3,70,55],
	["Praça da Bandeira","park",297.4,-166.0,60,60],
	["Terminal Bandeira","site",266.4,-98.5,60,55],
	["Avenida Prestes Maia","axis",457.8,-570.5,18,220],
	["Túnel São João Paulo II","axis",400.9,-285.3,18,160],
	["Rua da Consolação","axis",-504.3,129.7,18,450],
	["Rua Augusta","axis",-633.6,207.5,14,420],
	["Avenida Brigadeiro Luís Antônio","axis",12.9,466.8,16,420],
	["Avenida Nove de Julho","axis",-375.0,285.3,20,420],
	["Praça da Liberdade","park",556.1,217.8,65,55],
	["Rua Galvão Bueno","axis",504.3,389.0,12,240],
	["Rua Treze de Maio","axis",-116.4,544.6,12,260],
	["Praça Dom Orione","park",-7.8,472.0,58,55],
	["Escadaria do Bixiga","site",-69.8,373.5,22,52],
	["Ligação Leste-Oeste","axis",168.1,93.4,680,18],
	["Avenida Paulista","axis",-530.2,596.5,620,24],
	["MASP","site",-597.4,523.9,72,44],
	["Mirante 9 de Julho","park",-581.9,492.7,60,26],
	["Túnel Nove de Julho","axis",-649.2,570.5,18,140],
	["Parque Trianon","park",-669.9,580.9,72,56],
	["Edifício da FIESP","site",-540.5,658.7,50,50],
	["Conjunto Nacional","site",-825.0,409.8,68,62],
	["Estação da Luz","site",462.9,-829.9,75,70],
	["Pinacoteca","site",545.7,-861.0,65,56],
	["Metrô Consolação","metro",-861.2,337.1,12,8],
	["Metrô Brigadeiro","metro",-194.0,886.9,12,8],
	["Metrô Sé","metro",566.4,-51.9,12,8],
	["Metrô São Bento","metro",525.0,-352.7,12,8],
	["Metrô República","metro",85.3,-357.9,12,8],
	["Metrô Anhangabaú","metro",240.5,-166.0,12,8],
	["Metrô Trianon-MASP","metro",-525.0,643.2,12,8],
]

static func sector(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori((p.x+HALF)/SECTOR),0,COUNT-1),
		clampi(floori((p.z+HALF)/SECTOR),0,COUNT-1))

static func bounds(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell)*SECTOR-Vector2.ONE*HALF,Vector2.ONE*SECTOR)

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

static func along_level(x: float,z: float,level: int) -> Vector3:
	return Vector3(x,Relief.point_level(x,z,level),z)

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
