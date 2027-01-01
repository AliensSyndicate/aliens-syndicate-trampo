extends RefCounted
# Generated from docs/TRAMPO_Dados.zip by tools/build_real_map.py.
# Real layout: © OpenStreetMap contributors, ODbL 1.0 (openstreetmap.org/copyright).
# Topography: Mapzen Terrain Tiles / Skadi (terreno_teste_m.npy, smoothed for driving).
#
# Frame: 1 unit = 1 m, X right, Z down, Y up, centered at (0, 0).
# Square: 3 km² (1732.05 x 1732.05 m). Centro 1:1 (47°), Paulista 61% (42°).
# South boundary: Alameda Santos.
const LIMIT := 866.0254
const RING := LIMIT-11.0
const PAULISTA := 758.63

const KINDS := {
	"main":["avenida principal",4,14.0,4.0,0.08,45.0,420.0],
	"secondary":["avenida secundária",4,12.0,3.5,0.10,35.0,320.0],
	"cross":["transversal",2,9.0,3.0,0.12,28.0,240.0],
	"local":["rua local",2,8.0,3.0,0.12,24.0,200.0],
	"residential":["rua residencial",2,7.5,3.0,0.12,24.0,200.0],
	"shopping":["rua comercial",2,7.0,3.5,0.14,22.0,200.0],
	"shortcut":["atalho",2,7.0,3.0,0.12,22.0,200.0],
	"ring":["via periférica",4,14.0,4.0,0.10,60.0,420.0],
	"ramp":["alça de acesso",4,14.0,2.5,0.12,60.0,220.0],
	"tunnel":["túnel",4,14.0,0.0,0.11,80.0,300.0],
	"viaduct":["viaduto",4,14.0,0.0,0.10,60.0,300.0],
}

const STREETS := [
	["Rua do Limite Oeste","ring",[Vector2(-855.0,843.6),Vector2(-855.0,-855.0)],{}],
	["Rua do Limite Norte","ring",[Vector2(-855.0,-855.0),Vector2(855.0,-855.0)],{}],
	["Rua do Limite Leste","ring",[Vector2(855.0,-855.0),Vector2(855.0,852.6)],{}],
	["Alameda Santos","ring",[Vector2(-855.0,843.6),Vector2(-756.1,843.6),Vector2(-61.5,855.0),Vector2(453.8,855.0),Vector2(803.6,845.8),Vector2(822.6,852.6),Vector2(855.0,852.6)],{"width":12.0,"lanes":4,"walk":4.0}],
	["Avenida Paulista","main",[Vector2(-855.0,744.1),Vector2(-777.0,744.1),Vector2(-637.1,756.1),Vector2(-160.5,772.5),Vector2(473.1,773.9),Vector2(777.6,759.9),Vector2(855.0,759.9)],{"width":24.0,"lanes":6,"walk":7.0}],
	["Rua da Consolação","main",[Vector2(-737.4,676.0),Vector2(-737.4,843.9)],{"width":16.0,"lanes":4}],
	["Rua Bela Cintra","local",[Vector2(-657.0,676.0),Vector2(-657.0,845.2)],{}],
	["Rua Haddock Lobo","cross",[Vector2(-576.1,676.0),Vector2(-576.1,846.6)],{}],
	["Rua Augusta","secondary",[Vector2(-500.4,676.0),Vector2(-500.4,847.8)],{}],
	["Rua Frei Caneca","local",[Vector2(-395.3,676.0),Vector2(-395.3,764.4)],{}],
	["Alameda Ministro Rocha Azevedo","local",[Vector2(-311.6,676.0),Vector2(-311.6,850.9)],{}],
	["Rua Peixoto Gomide","local",[Vector2(-230.5,676.0),Vector2(-230.5,852.2)],{}],
	["Rua Itapeva","local",[Vector2(-57.9,676.0),Vector2(-57.9,772.7)],{}],
	["Rua Pamplona","local",[Vector2(50.8,676.0),Vector2(50.8,855.0)],{}],
	["Alameda Campinas","local",[Vector2(175.1,676.0),Vector2(175.1,855.0)],{}],
	["Alameda Joaquim Eugênio de Lima","local",[Vector2(296.7,676.0),Vector2(296.7,855.0)],{}],
	["Avenida Brigadeiro Luís Antônio","main",[Vector2(449.8,676.0),Vector2(449.8,855.0)],{"width":14.0,"lanes":4}],
	["Rua Maria Figueiredo","local",[Vector2(584.1,768.8),Vector2(584.1,851.6)],{}],
	["Rua Teixeira da Silva","local",[Vector2(636.5,676.0),Vector2(636.5,850.2)],{}],
	["Rua Leôncio de Carvalho","local",[Vector2(726.1,762.3),Vector2(726.1,847.9)],{}],
	["Rua Martins Fontes","secondary",[Vector2(-855.0,676.0),Vector2(855.0,676.0)],{}],
	["Avenida do Estado","main",[Vector2(150.0,-855.0),Vector2(210.0,-700.0),Vector2(410.0,-520.0),Vector2(590.0,-340.0),Vector2(855.0,-340.0)],{"width":17.5,"lanes":5}],
	["Avenida Mercúrio","main",[Vector2(210.0,-700.0),Vector2(460.0,-700.0),Vector2(680.0,-640.0),Vector2(855.0,-640.0)],{"width":15.0,"lanes":4}],
	["Avenida Rangel Pestana","main",[Vector2(855.0,-490.0),Vector2(680.0,-490.0),Vector2(660.0,-200.0),Vector2(620.0,50.0),Vector2(560.0,140.0)],{"width":15.0,"lanes":4,"grade":0.095}],
	["Rua da Cantareira","cross",[Vector2(-20.0,-855.0),Vector2(-20.0,-690.0),Vector2(65.0,-490.0)],{}],
	["Rua Barão de Duprat","local",[Vector2(-160.0,-855.0),Vector2(-160.0,-690.0),Vector2(-90.0,-490.0),Vector2(40.0,-310.0)],{}],
	["Rua Vinte e Cinco de Março","cross",[Vector2(65.0,-490.0),Vector2(145.0,-310.0),Vector2(380.0,-210.0),Vector2(590.0,-340.0)],{}],
	["Rua do Gasômetro","secondary",[Vector2(460.0,-700.0),Vector2(460.0,-560.0),Vector2(680.0,-490.0)],{}],
	["Rua da Figueira","secondary",[Vector2(380.0,-210.0),Vector2(540.0,-200.0),Vector2(660.0,-200.0)],{}],
	["Rua General Carneiro","local",[Vector2(145.0,-310.0),Vector2(260.0,-100.0),Vector2(380.0,-210.0)],{}],
	["Avenida Prestes Maia","main",[Vector2(-330.0,-855.0),Vector2(-330.0,-670.0),Vector2(-320.0,-510.0),Vector2(-260.0,-320.0),Vector2(-202.0,-222.0)],{"width":17.5,"lanes":5}],
	["Avenida Senador Queirós","main",[Vector2(-620.0,-510.0),Vector2(-470.0,-510.0),Vector2(-320.0,-510.0),Vector2(-90.0,-490.0),Vector2(65.0,-490.0),Vector2(210.0,-700.0)],{"width":16.0,"lanes":4}],
	["Avenida Cásper Líbero","secondary",[Vector2(-620.0,-855.0),Vector2(-620.0,-680.0),Vector2(-620.0,-510.0),Vector2(-490.0,-320.0),Vector2(-419.3,-261.8)],{"width":13.0,"lanes":4}],
	["Rua Paula Sousa","local",[Vector2(-855.0,-680.0),Vector2(-620.0,-680.0),Vector2(-330.0,-670.0),Vector2(-160.0,-690.0),Vector2(-20.0,-690.0),Vector2(210.0,-700.0)],{}],
	["Rua Florêncio de Abreu","secondary",[Vector2(-330.0,-670.0),Vector2(-200.0,-580.0),Vector2(-110.0,-390.0),Vector2(-102.7,-271.0)],{}],
	["Rua Washington Luís","cross",[Vector2(-470.0,-510.0),Vector2(-470.0,-390.0),Vector2(-110.0,-390.0)],{}],
	["Rua Aurora","cross",[Vector2(-855.0,-330.0),Vector2(-620.0,-330.0),Vector2(-490.0,-320.0),Vector2(-260.0,-320.0)],{}],
	["Rua dos Timbiras","cross",[Vector2(-855.0,-220.0),Vector2(-620.0,-220.0),Vector2(-419.3,-261.8)],{}],
	["Rua Santa Ifigênia","local",[Vector2(-620.0,-510.0),Vector2(-620.0,-330.0),Vector2(-620.0,-220.0),Vector2(-620.0,-70.0)],{}],
	["Rua Brigadeiro Tobias","local",[Vector2(-419.3,-261.8),Vector2(-420.0,-70.0)],{}],
	["Rua do Seminário","cross",[Vector2(-419.3,-261.8),Vector2(-299.4,-184.0),Vector2(-202.0,-222.0)],{}],
	["Avenida Rio Branco","main",[Vector2(-855.0,-70.0),Vector2(-620.0,-70.0),Vector2(-420.0,-70.0)],{"width":15.0,"lanes":4}],
	["Avenida Ipiranga","main",[Vector2(-620.0,-70.0),Vector2(-611.9,59.7),Vector2(-616.0,175.0),Vector2(-620.0,290.0),Vector2(-620.0,440.0),Vector2(-620.0,560.0),Vector2(-620.0,676.0)],{"width":16.0,"lanes":4}],
	["Avenida São João","main",[Vector2(-855.0,125.0),Vector2(-611.9,59.7),Vector2(-438.1,10.2),Vector2(-365.7,-10.5),Vector2(-179.3,-59.0),Vector2(-59.1,-100.2),Vector2(22.9,-105.9)],{"width":14.0,"lanes":4}],
	["Avenida Vieira de Carvalho","cross",[Vector2(-855.0,290.0),Vector2(-620.0,290.0)],{}],
	["Avenida São Luís","main",[Vector2(-620.0,440.0),Vector2(-450.0,510.0),Vector2(-315.0,575.0)],{"width":14.0,"lanes":4}],
	["Rua do Arouche","cross",[Vector2(-855.0,440.0),Vector2(-620.0,440.0)],{}],
	["Rua Bento Freitas","local",[Vector2(-855.0,560.0),Vector2(-740.0,560.0),Vector2(-620.0,560.0)],{}],
	["Rua Araújo","cross",[Vector2(-740.0,560.0),Vector2(-740.0,676.0)],{}],
	["Rua Major Sertório","local",[Vector2(-740.0,440.0),Vector2(-740.0,560.0)],{}],
	["Rua Vinte e Quatro de Maio","shopping",[Vector2(-616.0,175.0),Vector2(-435.0,210.0),Vector2(-311.5,117.7)],{}],
	["Rua Barão de Itapetininga","shopping",[Vector2(-620.0,290.0),Vector2(-435.0,290.0),Vector2(-290.5,230.9)],{}],
	["Rua Sete de Abril","shopping",[Vector2(-620.0,380.0),Vector2(-435.0,380.0),Vector2(-168.6,406.8)],{}],
	["Rua Dom José de Barros","shopping",[Vector2(-438.1,10.2),Vector2(-435.0,210.0),Vector2(-435.0,290.0),Vector2(-435.0,380.0)],{}],
	["Rua Conselheiro Crispiniano","secondary",[Vector2(-420.0,-70.0),Vector2(-365.7,-10.5),Vector2(-311.5,117.7)],{}],
	["Praça Ramos de Azevedo","secondary",[Vector2(-148.4,85.6),Vector2(-231.1,102.2),Vector2(-311.5,117.7),Vector2(-290.5,230.9),Vector2(-220.3,219.2)],{}],
	["Rua Doutor Falcão Filho","local",[Vector2(-215.9,254.0),Vector2(-120.1,237.8)],{}],
	["Rua Coronel Xavier de Toledo","secondary",[Vector2(-220.3,219.2),Vector2(-215.9,254.0),Vector2(-168.6,406.8),Vector2(-259.1,555.7)],{}],
	["Rua da Consolação","main",[Vector2(-315.0,575.0),Vector2(-315.0,676.0)],{"width":16.0,"lanes":4}],
	["Rua Doutor Bráulio Gomes","local",[Vector2(-315.0,575.0),Vector2(-259.1,555.7)],{}],
	["Rua Quirino de Andrade","cross",[Vector2(-168.6,406.8),Vector2(-145.0,450.0),Vector2(-37.3,436.1)],{}],
	["Rua Formosa","local",[Vector2(-179.3,-59.0),Vector2(-148.4,85.6),Vector2(-127.9,194.5),Vector2(-120.1,237.8),Vector2(-94.6,363.3),Vector2(-37.3,436.1)],{}],
	["Avenida Nove de Julho","main",[Vector2(-145.0,450.0),Vector2(-145.0,550.0)],{"width":17.5,"lanes":5}],
	["Rua Álvaro de Carvalho","local",[Vector2(-259.1,555.7),Vector2(-145.0,550.0)],{}],
	["Rua Santo Antônio","local",[Vector2(-37.3,436.1),Vector2(-45.0,676.0)],{}],
	["Ladeira Porto Geral","shopping",[Vector2(40.0,-310.0),Vector2(145.0,-310.0)],{"grade":0.14}],
	["Rua Álvares Penteado","shopping",[Vector2(25.0,20.0),Vector2(120.0,-120.0)],{}],
	["Rua São Bento","shopping",[Vector2(-102.7,-271.0),Vector2(-72.6,-225.6),Vector2(22.9,-105.9),Vector2(25.0,20.0),Vector2(108.4,138.7),Vector2(123.1,180.3),Vector2(110.0,310.0)],{}],
	["Rua Boa Vista","secondary",[Vector2(22.9,-105.9),Vector2(120.0,-120.0),Vector2(260.0,-100.0),Vector2(420.0,50.0)],{}],
	["Rua Líbero Badaró","secondary",[Vector2(-59.1,-100.2),Vector2(-19.3,24.7),Vector2(33.4,171.6),Vector2(48.0,215.0),Vector2(110.0,310.0)],{}],
	["Rua Quinze de Novembro","shopping",[Vector2(25.0,20.0),Vector2(240.0,40.0),Vector2(420.0,50.0)],{}],
	["Rua Direita","shopping",[Vector2(123.1,180.3),Vector2(240.0,155.0),Vector2(420.0,150.0)],{}],
	["Praça do Patriarca","shopping",[Vector2(33.4,171.6),Vector2(108.4,138.7)],{}],
	["Rua José Bonifácio","shopping",[Vector2(48.0,215.0),Vector2(110.0,225.0),Vector2(240.0,240.0),Vector2(420.0,245.0)],{}],
	["Rua Riachuelo","cross",[Vector2(110.0,310.0),Vector2(265.0,345.0),Vector2(420.0,345.0)],{}],
	["Rua São Francisco","cross",[Vector2(110.0,310.0),Vector2(15.0,455.0)],{}],
	["Rua Benjamim Constant","cross",[Vector2(265.0,345.0),Vector2(420.0,150.0)],{}],
	["Rua Roberto Simonsen","cross",[Vector2(420.0,50.0),Vector2(620.0,50.0),Vector2(855.0,50.0)],{}],
	["Praça da Sé","secondary",[Vector2(420.0,50.0),Vector2(420.0,150.0),Vector2(420.0,245.0),Vector2(420.0,345.0)],{}],
	["Praça Doutor João Mendes","secondary",[Vector2(420.0,345.0),Vector2(560.0,345.0),Vector2(685.0,340.0)],{}],
	["Praça Clóvis Beviláqua","secondary",[Vector2(560.0,140.0),Vector2(560.0,245.0),Vector2(560.0,345.0)],{}],
	["Rua Venceslau Brás","cross",[Vector2(420.0,150.0),Vector2(560.0,140.0)],{}],
	["Rua Santa Teresa","cross",[Vector2(560.0,140.0),Vector2(855.0,140.0)],{}],
	["Rua Filipe de Oliveira","cross",[Vector2(420.0,245.0),Vector2(560.0,245.0)],{}],
	["Rua Anita Garibaldi","cross",[Vector2(560.0,245.0),Vector2(685.0,245.0),Vector2(855.0,245.0)],{}],
	["Rua Silveira Martins","local",[Vector2(620.0,50.0),Vector2(685.0,245.0),Vector2(685.0,340.0)],{}],
	["Rua dos Gusmões","local",[Vector2(-855.0,-510.0),Vector2(-620.0,-510.0)],{}],
	["Rua da Glória","cross",[Vector2(685.0,340.0),Vector2(775.0,460.0),Vector2(855.0,460.0)],{}],
	["Rua Conselheiro Furtado","secondary",[Vector2(685.0,340.0),Vector2(685.0,520.0),Vector2(685.0,676.0)],{}],
	["Rua Galvão Bueno","cross",[Vector2(685.0,520.0),Vector2(775.0,540.0),Vector2(795.0,676.0)],{}],
	["Rua dos Estudantes","local",[Vector2(775.0,460.0),Vector2(805.0,540.0),Vector2(855.0,540.0)],{}],
	["Avenida da Liberdade","main",[Vector2(560.0,345.0),Vector2(585.0,520.0),Vector2(685.0,520.0)],{"width":15.0,"lanes":4}],
	["Avenida Vinte e Três de Maio","main",[Vector2(-37.3,436.1),Vector2(15.0,455.0),Vector2(240.0,520.0),Vector2(415.0,560.0),Vector2(535.0,676.0)],{"width":21.0,"lanes":6}],
	["Avenida Brigadeiro Luís Antônio","main",[Vector2(415.0,560.0),Vector2(415.0,676.0)],{"width":14.0,"lanes":4}],
	["Rua Maria Paula","secondary",[Vector2(240.0,520.0),Vector2(350.0,450.0),Vector2(420.0,345.0)],{}],
	["Rua Santo Amaro","local",[Vector2(115.0,485.0),Vector2(115.0,676.0)],{}],
]

const BROWS := []
const BROW := 18.0
const STEEP := 0.23
const RUN := 14.0

const DENSITIES := {
	"main":[1.0,0.7],"secondary":[0.8,0.6],"cross":[0.5,0.4],"local":[0.35,0.3],"residential":[0.25,0.2],"shopping":[0.3,1.0],
	"shortcut":[0.2,0.3],"ring":[0.9,0.4],"ramp":[0.8,0.0],"tunnel":[1.0,0.0],"viaduct":[1.0,0.1],
}
const CROWDED := {"Avenida Paulista":[1.0,1.6],"Rua Vinte e Cinco de Março":[0.4,2.0],"Praça da Sé":[0.6,1.0],"Rua Roberto Simonsen":[0.4,1.0],"Praça Clóvis Beviláqua":[0.6,1.0],"Praça Doutor João Mendes":[0.7,1.0]}

const PACES := {"main":10.5,"secondary":9.5,"cross":8.5,"local":8.0,"residential":7.0,"shopping":5.0,"shortcut":7.0,"ring":10.5,"ramp":10.0,"tunnel":12.0,"viaduct":11.0}
const SLOW := {"Rua Vinte e Cinco de Março":2.8,"Avenida Vinte e Três de Maio":12.0,"Praça da Sé":7.0}

const STRUCTURES := [
	["Túnel São João Paulo II","tunnel",[Vector2(-202.0,-222.0),Vector2(-155.0,-35.0),Vector2(-105.0,145.0),Vector2(-74.0,230.0),Vector2(-37.3,436.1)],{"open":[95.0,85.0],"grade":0.125}],
	["Túnel Nove de Julho","tunnel",[Vector2(-145.0,550.0),Vector2(-145.0,710.0),Vector2(-95.0,854.5)],{"open":[85.0,38.0],"grade":0.15}],
	["Viaduto do Chá","viaduct",[Vector2(-220.3,219.2),Vector2(-158.7,211.8),Vector2(4.6,188.9),Vector2(33.4,171.6)],{"width":11.5,"lanes":3}],
	["Viaduto Santa Ifigênia","viaduct",[Vector2(-419.3,-261.8),Vector2(-351.4,-266.1),Vector2(-115.5,-267.2),Vector2(-102.7,-271.0)],{"width":8.0,"lanes":2}],
]

const PASSAGES := []
