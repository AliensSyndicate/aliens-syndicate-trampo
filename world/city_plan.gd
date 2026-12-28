extends RefCounted
# Plano do Centro de São Paulo: 2.000 x 2.000 m, 1 unidade = 1 m, X para a direita,
# Z para baixo, Y para cima. Um só referencial para tudo; está descrito em
# roads/atlas.gd, com a origem dos dados. A Avenida Paulista é a margem sul.
const HALF := 1000.0
const SECTOR := 200.0
const COUNT := 10
const Relief = preload("city_relief.gd")

# Tudo o que se pode alcançar com o carro. O circuito periférico passa por dentro e
# é fechado por fora por uma fila contínua de prédios.
const PLAYABLE_BOUNDS := Rect2(-944,-944,1888,1892)
const SCENIC_OUTER := 1600.0

# 14 bairros nas suas posições reais.
const DISTRICTS := {
	"Centro Histórico":Vector2(176,-336),
	"Sé":Vector2(295,-251),
	"São Bento":Vector2(54,-512),
	"República":Vector2(-274,-246),
	"Rua 25 de Março":Vector2(82,-618),
	"Parque Dom Pedro II":Vector2(313,-506),
	"Vale do Anhangabaú":Vector2(29,-330),
	"Praça da Bandeira":Vector2(40,-195),
	"Consolação":Vector2(-295,562),
	"Bela Vista":Vector2(12,496),
	"Bixiga":Vector2(271,481),
	"Liberdade":Vector2(486,-73),
	"Avenida Paulista":Vector2(-6,910),
	"Luz":Vector2(-307,-802),
}

# 57 marcos, eixos e estações de metrô nas suas posições reais, no quarteirão certo:
# [nome, tipo, x, z, largura, comprimento].
const PLACES := [
	["Impostômetro","site",142,-422,18,16],
	["Rua 25 de Março","axis",73,-614,12,180],
	["Ladeira Porto Geral","axis",126,-540,90,12],
	["Praça da Sé","park",331,-259,70,50],
	["Catedral da Sé","site",329,-209,36,36],
	["Viaduto do Chá","axis",49,-266,110,14],
	["Vale do Anhangabaú","park",29,-330,42,84],
	["Theatro Municipal","site",-38,-294,35,30],
	["Mosteiro de São Bento","site",78,-520,51,51],
	["Terminal Parque Dom Pedro II","site",313,-502,85,60],
	["Mercado Municipal","site",146,-743,68,60],
	["Pátio do Colégio","site",290,-383,65,55],
	["Edifício Martinelli","site",95,-378,37,37],
	["Edifício Altino Arantes","site",90,-425,44,48],
	["Viaduto Santa Ifigênia","axis",-29,-480,110,14],
	["Largo São Francisco","park",154,-151,39,35],
	["Praça do Patriarca","park",115,-307,39,35],
	["Galeria do Rock","site",-124,-342,34,34],
	["Praça Ramos de Azevedo","park",-40,-320,35,17],
	["Praça da República","park",-278,-246,45,39],
	["Edifício Copan","site",-216,-42,48,34],
	["Edifício Itália","site",-214,-82,48,38],
	["Avenida São João","axis",-251,-355,360,16],
	["Avenida Ipiranga","axis",-237,-288,320,16],
	["Ipiranga × São João","axis",-223,-362,20,20],
	["Avenida São Luís","axis",-153,-90,180,14],
	["Praça Roosevelt","park",-225,164,60,47],
	["Praça da Bandeira","park",74,-200,36,44],
	["Terminal Bandeira","site",82,-146,44,34],
	["Avenida Prestes Maia","axis",-77,-646,18,220],
	["Túnel São João Paulo II","axis",17,-350,18,160],
	["Rua da Consolação","axis",-476,502,18,450],
	["Rua Augusta","axis",-366,683,14,420],
	["Avenida Brigadeiro Luís Antônio","axis",321,458,16,420],
	["Avenida Nove de Julho","axis",-97,577,20,420],
	["Praça da Liberdade","park",466,-53,65,55],
	["Rua Galvão Bueno","axis",556,98,12,240],
	["Rua Treze de Maio","axis",335,612,12,260],
	["Praça Dom Orione","park",271,481,58,55],
	["Escadaria do Bixiga","site",139,459,22,52],
	["Ligação Leste-Oeste","axis",-230,116,680,18],
	["Avenida Paulista","axis",-5,931,620,24],
	["MASP","site",-115,887,72,44],
	["Mirante 9 de Julho","park",-150,850,51,22],
	["Túnel Nove de Julho","axis",-58,869,18,140],
	["Parque Trianon","park",-114,961,60,28],
	["Edifício da FIESP","site",30,961,44,28],
	["Conjunto Nacional","site",-335,961,60,28],
	["Estação da Luz","site",-315,-818,75,70],
	["Pinacoteca","site",-303,-878,55,48],
	["Metrô Consolação","metro",-417,905,8,5],
	["Metrô Brigadeiro","metro",430,908,8,5],
	["Metrô Sé","metro",306,-290,8,6],
	["Metrô São Bento","metro",68,-482,8,6],
	["Metrô República","metro",-229,-196,8,6],
	["Metrô Anhangabaú","metro",4,-159,8,6],
	["Metrô Trianon-MASP","metro",36,941,8,5],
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
