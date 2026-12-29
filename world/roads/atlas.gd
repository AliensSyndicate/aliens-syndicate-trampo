extends RefCounted
# The streets of the game, before there is any geometry: the only thing that is
# written by hand. planner.gd turns it into the graph.
#
# Real layout: © OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright),
# read on 2026-12-28. Heights: Open-Meteo Elevation API (Copernicus DEM GLO-90).
#
# Frame: 1 unit = 1 m, X to the right, Z down, Y up, and the middle of the Praça da Sé
# at (0,0). The playable square has 2 km2: 1414.21 m by 1414.21 m, see city_plan.gd.
# Avenida Paulista lies along the south side.
#
# The Centro, from the Luz to the Liberdade, has the real layout, turned 42.72 degrees
# and with every distance reduced to 0.48, so angles and directions stay real. Whole
# rows of blocks were left out between it and the Paulista, which is why the streets
# that climb from one to the other are shorter than they would be. Nothing was scaled:
# asphalt, sidewalks and blocks have the sizes they always had. dem.gd knows from which
# part of the real hill each place comes.
#
# The ring is straight, and its outer sidewalk ends exactly on the limit of the map.
const LIMIT := 707.10678
const RING := LIMIT-11.0
const PAULISTA := LIMIT-17.0

# Label, lanes, width of the asphalt, sidewalk, steepest slope, radius of bends and
# radius of the crests and dips that a car takes at full speed.
const KINDS := {
	"main":["avenida principal",4,14.0,4.0,0.06,45.0,420.0],
	"secondary":["avenida secundária",4,12.0,3.5,0.08,35.0,320.0],
	"cross":["transversal",2,9.0,3.0,0.10,28.0,240.0],
	"local":["rua local",2,8.0,3.0,0.10,24.0,200.0],
	"residential":["rua residencial",2,7.5,3.0,0.10,24.0,200.0],
	"shopping":["rua comercial",2,7.0,3.5,0.10,22.0,200.0],
	"shortcut":["atalho",2,7.0,3.0,0.10,22.0,200.0],
	"ring":["via periférica",4,14.0,4.0,0.06,60.0,420.0],
	"ramp":["alça de acesso",4,14.0,2.5,0.10,60.0,220.0],
	"tunnel":["túnel",4,14.0,0.0,0.08,80.0,300.0],
	"viaduct":["viaduto",4,14.0,0.0,0.08,60.0,300.0],
}

# [name, kind, points, exceptions to the kind]. Where two of them cross there is a
# junction; one that ends beside another ends on it. "oneway" goes from the first
# point to the last. "grade" is for the slopes the Centro is known for.
const STREETS := [
	# --- the ring, clockwise from the south-west corner ----------------------------
	["Rua da Consolação","ring",[Vector2(-RING,PAULISTA),Vector2(-RING,360)],{"grade":0.085}],
	["Rua Amaral Gurgel","ring",[Vector2(-RING,360),Vector2(-RING,-70)],{"grade":0.085}],
	["Avenida Duque de Caxias","ring",[Vector2(-RING,-70),Vector2(-RING,-RING)],{}],
	["Rua Três Rios","ring",[Vector2(-RING,-RING),Vector2(-605,-RING)],{}],
	["Rua São Caetano","ring",[Vector2(-605,-RING),Vector2(-186,-RING)],{}],
	["Rua Piratininga","ring",[Vector2(-186,-RING),Vector2(RING,-RING)],{}],
	["Rua Bresser","ring",[Vector2(RING,-RING),Vector2(RING,-165)],{}],
	["Rua Otto de Alencar","ring",[Vector2(RING,-165),Vector2(RING,285)],{"grade":0.08}],
	["Rua Pires da Mota","ring",[Vector2(RING,285),Vector2(RING,PAULISTA)],{"grade":0.1}],
	["Avenida Paulista","main",[Vector2(RING,PAULISTA),Vector2(-RING,PAULISTA)],{"width":22.0,"lanes":6,"walk":6.0}],
	# --- from the Paulista down to the Centro --------------------------------------
	["Rua da Consolação","main",[Vector2(-RING,360),Vector2(-589,291),Vector2(-438,207)],{"width":17.5,"lanes":5,"grade":0.085}],
	["Rua Coronel Xavier de Toledo","secondary",[Vector2(-438,207),Vector2(-383,109),Vector2(-381,53),Vector2(-393,-3)],{}],
	["Rua Conselheiro Crispiniano","secondary",[Vector2(-393,-3),Vector2(-407,-63),Vector2(-433,-119),Vector2(-434,-169)],{}],
	["Rua Augusta","secondary",[Vector2(-600,PAULISTA),Vector2(-598,592),Vector2(-580,505),Vector2(-541,422),Vector2(-500,340)],{"grade":0.09}],
	["Rua Martins Fontes","secondary",[Vector2(-500,340),Vector2(-445,280),Vector2(-438,207)],{}],
	["Rua Frei Caneca","local",[Vector2(-515,PAULISTA),Vector2(-512,592),Vector2(-489,505),Vector2(-475,415)],{}],
	["Avenida Nove de Julho","main",[Vector2(-392,470),Vector2(-407,405),Vector2(-400,340),Vector2(-349,239),Vector2(-291,139)],{"width":17.5,"lanes":5}],
	["Rua Itapeva","residential",[Vector2(-302,PAULISTA),Vector2(-302,592),Vector2(-302,482)],{}],
	["Rua Santo Antônio","local",[Vector2(-302,482),Vector2(-300,410),Vector2(-293,298)],{}],
	["Rua Pamplona","residential",[Vector2(-205,PAULISTA),Vector2(-205,592),Vector2(-205,488)],{}],
	["Rua Humaitá","local",[Vector2(-205,488),Vector2(-183,418),Vector2(-164,380),Vector2(-160,345)],{}],
	["Rua da Abolição","local",[Vector2(-160,345),Vector2(-180,300),Vector2(-223,265)],{}],
	["Alameda Campinas","residential",[Vector2(-100,592),Vector2(-100,486)],{}],
	["Alameda Joaquim Eugênio de Lima","local",[Vector2(10,PAULISTA),Vector2(8,640),Vector2(5,592)],{}],
	["Avenida Brigadeiro Luís Antônio","main",[Vector2(100,PAULISTA),Vector2(85,592),Vector2(5,480),Vector2(-32,410),Vector2(-66,310),Vector2(-93,231),Vector2(-121,165),Vector2(-149,81)],{"grade":0.08}],
	["Rua Treze de Maio","secondary",[Vector2(335,PAULISTA),Vector2(285,637),Vector2(205,592),Vector2(150,525),Vector2(80,484),Vector2(5,480)],{}],
	["Avenida Vinte e Três de Maio","main",[Vector2(-291,139),Vector2(-209,147),Vector2(-121,165),Vector2(-75,175),Vector2(-35,211),Vector2(5,290),Vector2(45,370),Vector2(115,437),Vector2(205,500),Vector2(305,560),Vector2(410,602),Vector2(482,630),Vector2(512,PAULISTA)],{"width":21.0,"lanes":6,"grade":0.07}],
	["Avenida da Liberdade","main",[Vector2(17,93),Vector2(61,224),Vector2(114,321),Vector2(165,385),Vector2(245,445),Vector2(340,500)],{}],
	["Rua Vergueiro","main",[Vector2(340,500),Vector2(450,548),Vector2(570,588),Vector2(RING,598)],{"grade":0.07}],
	["Rua Galvão Bueno","cross",[Vector2(174,267),Vector2(225,325),Vector2(285,372),Vector2(335,430),Vector2(340,500)],{"grade":0.11}],
	["Rua Conselheiro Furtado","secondary",[Vector2(72,88),Vector2(139,137),Vector2(229,221),Vector2(281,279),Vector2(341,339),Vector2(411,395),Vector2(520,448),Vector2(RING,490)],{}],
	["Rua Tamandaré","cross",[Vector2(407,287),Vector2(411,395),Vector2(430,470),Vector2(450,548)],{}],
	["Rua Castro Alves","residential",[Vector2(520,448),Vector2(545,520),Vector2(570,588)],{}],
	# --- across, from the Paulista to the north ------------------------------------
	["Rua Antônio Carlos","cross",[Vector2(-RING,592),Vector2(-598,592),Vector2(-512,592),Vector2(-302,592)],{}],
	["Rua São Carlos do Pinhal","cross",[Vector2(-302,592),Vector2(-205,592),Vector2(-100,592),Vector2(5,592),Vector2(85,592)],{}],
	["Rua Cincinato Braga","cross",[Vector2(85,592),Vector2(205,592)],{}],
	["Rua Paim","local",[Vector2(-RING,515),Vector2(-580,511),Vector2(-489,505),Vector2(-392,470)],{}],
	["Rua Rui Barbosa","secondary",[Vector2(-392,470),Vector2(-302,482),Vector2(-205,488),Vector2(-100,486),Vector2(5,480)],{}],
	["Rua Caio Prado","cross",[Vector2(-RING,430),Vector2(-541,422),Vector2(-475,415),Vector2(-407,405)],{}],
	["Rua Conselheiro Carrão","residential",[Vector2(-407,405),Vector2(-300,410),Vector2(-183,418),Vector2(-32,410)],{}],
	["Rua Pedroso","secondary",[Vector2(205,592),Vector2(238,535),Vector2(242,495),Vector2(245,445)],{"grade":0.09}],
	["Rua Barão de Iguape","local",[Vector2(165,385),Vector2(225,325),Vector2(281,279),Vector2(391,161)],{}],
	["Rua São Joaquim","secondary",[Vector2(245,445),Vector2(285,372),Vector2(341,339)],{"grade":0.09}],
	["Rua do Lavapés","secondary",[Vector2(407,287),Vector2(525,277),Vector2(RING,285)],{}],
	["Rua Maria Paula","main",[Vector2(-293,298),Vector2(-223,265),Vector2(-93,231)],{}],
	# --- the axis from west to east ------------------------------------------------
	["Rua João Guimarães Rosa","main",[Vector2(-589,291),Vector2(-500,340)],{}],
	["Rua Jaceguai","main",[Vector2(-160,345),Vector2(-66,310)],{}],
	["Avenida Radial Leste-Oeste","main",[Vector2(114,321),Vector2(174,267),Vector2(229,221),Vector2(289,169),Vector2(359,89),Vector2(383,-3),Vector2(371,-76),Vector2(333,-131),Vector2(317,-173)],{"grade":0.07}],
	["Avenida Alcântara Machado","main",[Vector2(317,-173),Vector2(324,-241),Vector2(409,-313),Vector2(560,-385),Vector2(RING,-430)],{}],
	# --- República and the Luz -----------------------------------------------------
	["Avenida Vieira de Carvalho","cross",[Vector2(-RING,-10),Vector2(-568,-35)],{}],
	["Avenida São Luís","main",[Vector2(-RING,112),Vector2(-581,114),Vector2(-506,151),Vector2(-438,207)],{}],
	["Avenida Ipiranga","main",[Vector2(-589,291),Vector2(-581,114),Vector2(-568,-35),Vector2(-554,-103),Vector2(-541,-188),Vector2(-557,-306),Vector2(-579,-381)],{}],
	["Rua Vinte e Quatro de Maio","shopping",[Vector2(-568,-35),Vector2(-485,-49),Vector2(-407,-63)],{"oneway":true}],
	["Rua Sete de Abril","shopping",[Vector2(-381,53),Vector2(-481,53),Vector2(-576,49)],{"oneway":true}],
	["Rua Dom José de Barros","shopping",[Vector2(-481,53),Vector2(-485,-49),Vector2(-491,-112)],{}],
	["Avenida São João","main",[Vector2(-RING,-70),Vector2(-628,-85),Vector2(-554,-103),Vector2(-433,-119),Vector2(-349,-133),Vector2(-277,-143)],{"grade":0.1}],
	["Avenida Rio Branco","main",[Vector2(-RING,-225),Vector2(-624,-205),Vector2(-541,-188),Vector2(-434,-169)],{}],
	["Rua do Seminário","cross",[Vector2(-434,-169),Vector2(-393,-207)],{}],
	["Rua Antônio de Godói","cross",[Vector2(-434,-169),Vector2(-449,-233)],{}],
	["Rua Aurora","shopping",[Vector2(-620,-305),Vector2(-624,-205),Vector2(-628,-85)],{"oneway":true}],
	["Rua dos Gusmões","local",[Vector2(-RING,-300),Vector2(-620,-305),Vector2(-557,-306)],{}],
	["Rua General Couto de Magalhães","local",[Vector2(-579,-381),Vector2(-RING,-415)],{}],
	["Rua Mauá","secondary",[Vector2(-RING,-497),Vector2(-599,-516),Vector2(-527,-533)],{}],
	# --- the valley and the way to the north ---------------------------------------
	["Rua Quirino de Andrade","cross",[Vector2(-383,109),Vector2(-341,119),Vector2(-291,139)],{}],
	["Rua Formosa","local",[Vector2(-341,119),Vector2(-337,-3),Vector2(-349,-133)],{}],
	["Rua Brigadeiro Tobias","local",[Vector2(-349,-133),Vector2(-393,-207),Vector2(-429,-303)],{}],
	["Rua Riskallah Jorge","shortcut",[Vector2(-481,-298),Vector2(-429,-303),Vector2(-369,-297),Vector2(-303,-303)],{}],
	["Avenida Prestes Maia","main",[Vector2(-369,-297),Vector2(-383,-353),Vector2(-439,-429),Vector2(-527,-533),Vector2(-569,-603),Vector2(-605,-RING)],{"width":17.5,"lanes":5}],
	["Avenida Senador Queirós","main",[Vector2(-579,-381),Vector2(-517,-391),Vector2(-439,-429),Vector2(-397,-457),Vector2(-317,-503),Vector2(-255,-531)],{}],
	["Avenida Cásper Líbero","secondary",[Vector2(-449,-233),Vector2(-497,-331),Vector2(-517,-391),Vector2(-557,-461),Vector2(-599,-516)],{}],
	["Rua Florêncio de Abreu","secondary",[Vector2(-283,-211),Vector2(-303,-303),Vector2(-345,-386),Vector2(-397,-457),Vector2(-459,-537),Vector2(-505,-RING)],{}],
	["Rua Paula Sousa","local",[Vector2(-459,-537),Vector2(-371,-589),Vector2(-263,-597)],{}],
	# --- the old town --------------------------------------------------------------
	["Rua Líbero Badaró","secondary",[Vector2(-283,-211),Vector2(-277,-143),Vector2(-241,-9),Vector2(-219,69)],{}],
	["Rua São Francisco","cross",[Vector2(-219,69),Vector2(-209,147)],{}],
	["Rua Boa Vista","secondary",[Vector2(-283,-211),Vector2(-211,-207),Vector2(-151,-161),Vector2(-93,-107),Vector2(-62,-53)],{}],
	["Rua São Bento","shopping",[Vector2(-211,-207),Vector2(-209,-149),Vector2(-179,-25),Vector2(-149,81)],{}],
	["Rua XV de Novembro","shopping",[Vector2(-209,-149),Vector2(-163,-123),Vector2(-126,-73),Vector2(-98,-58),Vector2(-62,-53)],{"oneway":true}],
	["Rua Direita","shopping",[Vector2(-58,3),Vector2(-179,-25),Vector2(-241,-9)],{"oneway":true}],
	["Rua Benjamin Constant","shopping",[Vector2(-149,81),Vector2(-58,3)],{}],
	["Rua Riachuelo","cross",[Vector2(-219,69),Vector2(-149,81),Vector2(-80,98),Vector2(-38,98)],{}],
	["Praça da Sé","secondary",[Vector2(-62,-53),Vector2(-58,3),Vector2(-38,98)],{}],
	["Praça Doutor João Mendes","secondary",[Vector2(-38,98),Vector2(17,93),Vector2(72,88)],{}],
	["Rua Roberto Simonsen","cross",[Vector2(-62,-53),Vector2(52,-53)],{}],
	["Praça Clóvis Beviláqua","secondary",[Vector2(72,88),Vector2(52,-53)],{}],
	["Avenida Rangel Pestana","main",[Vector2(52,-53),Vector2(79,-169),Vector2(117,-261),Vector2(174,-381),Vector2(221,-519),Vector2(280,-RING)],{"grade":0.075}],
	["Ladeira Porto Geral","shopping",[Vector2(-211,-207),Vector2(-205,-281)],{"grade":0.15}],
	["Ladeira General Carneiro","shopping",[Vector2(-93,-107),Vector2(-81,-155),Vector2(-109,-215)],{"grade":0.12}],
	["Rua Vinte e Cinco de Março","cross",[Vector2(-317,-503),Vector2(-269,-381),Vector2(-239,-307),Vector2(-205,-281),Vector2(-153,-235),Vector2(-109,-215),Vector2(-1,-185),Vector2(79,-169),Vector2(143,-153),Vector2(267,-129)],{}],
	["Rua da Cantareira","cross",[Vector2(-275,-RING),Vector2(-263,-597),Vector2(-255,-531),Vector2(-233,-441),Vector2(-181,-349),Vector2(-125,-297),Vector2(-109,-215)],{}],
	["Rua Silveira Martins","local",[Vector2(165,-15),Vector2(143,-153)],{}],
	["Rua Tabatinguera","cross",[Vector2(72,88),Vector2(165,-15),Vector2(219,-76),Vector2(267,-129)],{}],
	["Rua dos Estudantes","local",[Vector2(139,137),Vector2(229,79),Vector2(313,3)],{}],
	# --- the low districts in the east ---------------------------------------------
	["Avenida Mercúrio","main",[Vector2(-255,-531),Vector2(-143,-533),Vector2(-69,-525),Vector2(11,-483),Vector2(71,-435),Vector2(174,-381)],{}],
	["Avenida do Estado","main",[Vector2(-186,-RING),Vector2(-143,-533),Vector2(-109,-431),Vector2(-77,-347),Vector2(-21,-301),Vector2(53,-279),Vector2(117,-261),Vector2(209,-225),Vector2(317,-173),Vector2(400,-150),Vector2(520,-138),Vector2(RING,-165)],{"width":17.5,"lanes":5}],
	["Rua Santa Rosa","local",[Vector2(-69,-525),Vector2(-60,-RING)],{}],
	["Rua da Assunção","local",[Vector2(11,-483),Vector2(37,-571),Vector2(62,-RING)],{}],
	["Rua do Gasômetro","secondary",[Vector2(71,-435),Vector2(125,-541),Vector2(175,-RING)],{}],
	["Rua da Figueira","secondary",[Vector2(174,-381),Vector2(254,-316),Vector2(324,-241)],{}],
	["Rua Caetano Pinto","local",[Vector2(221,-519),Vector2(385,-495),Vector2(560,-540),Vector2(RING,-560)],{}],
	["Rua Carneiro Leão","local",[Vector2(400,-RING),Vector2(385,-495),Vector2(409,-313)],{}],
	["Rua Visconde de Parnaíba","local",[Vector2(550,-RING),Vector2(560,-540),Vector2(560,-385),Vector2(595,-305)],{}],
	["Rua da Mooca","cross",[Vector2(400,-150),Vector2(470,-235),Vector2(595,-305),Vector2(RING,-312)],{}],
	["Avenida Prefeito Passos","cross",[Vector2(267,-129),Vector2(267,-197)],{}],
	["Rua do Glicério","cross",[Vector2(267,-129),Vector2(309,-26),Vector2(319,47),Vector2(359,89),Vector2(391,161),Vector2(407,287)],{}],
	["Rua Teixeira Leite","cross",[Vector2(383,-3),Vector2(530,30),Vector2(RING,20)],{}],
	["Rua Junqueira Freire","local",[Vector2(520,-138),Vector2(530,30),Vector2(525,277),Vector2(520,448)],{}],
]

# Slopes that end at the kerb of the street above, as those of São Paulo do: steep to
# the last metre, then level across the junction. Whoever climbs one fast enough leaves
# the ground there, without any ramp having been put in the way. A few and no more; all
# other slopes are rounded. [junction, the next one downhill].
const BROWS := [
	[Vector2(-302,592),Vector2(-302,482)],
	[Vector2(-302,482),Vector2(-300,410)],
	[Vector2(-512,592),Vector2(-489,505)],
	[Vector2(-205,592),Vector2(-205,488)],
	[Vector2(525,277),Vector2(530,30)],
	[Vector2(-211,-207),Vector2(-205,-281)],
]
# From the middle of the junction to the break.
const BROW := 18.0
# How steep it is there, and for how many metres. Below 20% the car keeps to the ground.
const STEEP := 0.23
const RUN := 14.0

# How much traffic and how many people each kind of street is meant to have, compared
# with an avenue and with a street of shops: the densities of the regions, GDD 12.3.1.
# The traffic reads the first number, see streets.gd.
const DENSITIES := {
	"main":[1.0,0.7],"secondary":[0.8,0.6],"cross":[0.5,0.4],"local":[0.35,0.3],"residential":[0.25,0.2],"shopping":[0.3,1.0],
	"shortcut":[0.2,0.3],"ring":[0.9,0.4],"ramp":[0.8,0.0],"tunnel":[1.0,0.0],"viaduct":[1.0,0.1],
}
# Streets with a density of their own.
const CROWDED := {"Avenida Paulista":[1.0,1.0],"Rua Vinte e Cinco de Março":[0.4,2.0],"Praça da Sé":[0.6,1.0],"Rua Roberto Simonsen":[0.4,1.0],"Praça Clóvis Beviláqua":[0.6,1.0],"Praça Doutor João Mendes":[0.7,1.0]}

# How fast the traffic goes on each kind of street, in metres per second, before every
# driver adds a bit of their own.
const PACES := {"main":10.5,"secondary":9.5,"cross":8.5,"local":8.0,"residential":7.0,"shopping":5.0,"shortcut":7.0,"ring":10.5,"ramp":10.0,"tunnel":12.0,"viaduct":11.0}
# Streets with a pace of their own. In the Rua 25 de Março people walk on the asphalt.
const SLOW := {"Rua Vinte e Cinco de Março":2.8,"Avenida Vinte e Três de Maio":12.0,"Avenida Radial Leste-Oeste":12.0,"Praça da Sé":7.0}

# Roads on levels of their own. They touch the network only at both ends: whatever
# they cross on the way goes over or under them. "open" is how far from each end the
# tunnel is an open cut; a viaduct leaves its bank where there is room below it.
const STRUCTURES := [
	["Túnel Nove de Julho","tunnel",[Vector2(-392,470),Vector2(-384,640),Vector2(8,640)],{"open":[72.0,128.0],"radius":100.0,"grade":0.085}],
	["Túnel São João Paulo II","tunnel",[Vector2(-291,139),Vector2(-294,59),Vector2(-303,-41),Vector2(-323,-133),Vector2(-347,-221),Vector2(-369,-297)],{"open":[118.0,132.0],"grade":0.105}],
	["Viaduto do Chá","viaduct",[Vector2(-393,-3),Vector2(-241,-9)],{"width":10.5,"lanes":3}],
	["Viaduto Santa Ifigênia","viaduct",[Vector2(-449,-233),Vector2(-283,-211)],{"width":8.0,"lanes":2}],
	["Viaduto Nove de Julho","viaduct",[Vector2(-438,207),Vector2(-293,298)],{"grade":0.085}],
	["Viaduto Júlio de Mesquita Filho","viaduct",[Vector2(-500,340),Vector2(-440,362),Vector2(-360,372),Vector2(-280,372),Vector2(-215,360),Vector2(-160,345)],{}],
	["Viaduto Jaceguai","viaduct",[Vector2(-66,310),Vector2(-15,306),Vector2(55,340),Vector2(114,321)],{"grade":0.1}],
]

# Open ground between the buildings that is meant to be driven through, besides the
# squares of city_plan.gd and the space below the viaducts: [name, outline]. Buildings
# leave nothing else open: see massing.gd.
const PASSAGES := [
	# The valley reaches the Viaduto do Chá and goes on below it, up to the bank it starts from.
	["Vale do Anhangabaú",[Vector2(-350,-30),Vector2(-225,-30),Vector2(-225,-8),Vector2(-287,-8),Vector2(-287,14),Vector2(-350,14)]],
]
