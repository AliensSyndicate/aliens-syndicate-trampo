extends RefCounted
# Made-up players who take the seats that nobody took. None is a real person.
const ALL := [
	"Tonho do Grau","Bia Turbo","Zeca Faísca","Nanda_SP","Juca Buzina",
	"Lari Drift","Marcão 011","Duda Veloz","Cida Pé Fundo","Rafa Relâmpago",
	"Binho da Sé","Paty Corre","Seu Osmar","Kaká Nitro","Vivi Ligeira",
	"Dentinho","Mari Fretista","Tiago Zona Leste","Jô do Volante","Pipoca77",
	"Luquinha BR","Dona Neide","Vitão Cargas","Gi Atalho","Caio Busão",
	"Sabrina 69","Netinho Freio","Ju Marginal","Alemão do Brás","Kelly Express",
	"Robson Turbo","Tati Garoa","Biel Motoca","Fernandinha","Guga Paulista",
	"Lu do Centro","Wesley Rápido","Ana Buzão","Chico Pressa","Dri Entregas",
	"Matheusinho","Carlão 90","Isa Farol","Renatinho ZL","Sol da Liberdade",
	"Pedrão Van","Nath Sem Freio","Gordo do Táxi","Milena Voa","Zé Corujão",
]

# As many different names as asked for.
static func draw(count: int,random: RandomNumberGenerator) -> Array:
	var left := ALL.duplicate()
	var taken := []
	for i in count:
		taken.append(left.pop_at(random.randi_range(0,left.size()-1)))
	return taken
