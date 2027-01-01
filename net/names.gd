extends RefCounted
# 50 pre-registered bot usernames in official username format:
# lowercase letters, digits, '_' and '.' only, unique, max 16 chars.
# Reserved so real users cannot register any of these usernames.
const MAX_LENGTH := 16
const MIN_LENGTH := 3
const ALL := [
	"tonho_grau","bia.turbo","zeca_faisca","nanda.sp","juca_buzina",
	"lari.drift","marcao_011","duda.veloz","cida_pefundo","rafa.relampago",
	"binho_dase","paty.corre","seu_osmar","kaka.nitro","vivi_ligeira",
	"dentinho.sp","mari_fretista","tiago.zl","jo_volante","pipoca.77",
	"luquinha_br","dona.neide","vitao_cargas","gi.atalho","caio_busao",
	"sabrina.69","netinho_freio","ju.marginal","alemao_bras","kelly.express",
	"robson_turbo","tati.garoa","biel_motoca","fernanda.sp","guga_paulista",
	"lu.docentro","wesley_rapido","ana.buzao","chico_pressa","dri.entregas",
	"matheus.sp","carlao_90","isa.farol","renato_zl","sol.liberdade",
	"pedrao_van","nath.semfreio","gordo_taxi","milena.voa","ze_corujao",
]

static var _reserved_set: Dictionary = {}

static func _ensure_set() -> void:
	if not _reserved_set.is_empty():
		return
	for n: String in ALL:
		_reserved_set[n.to_lower()] = true

# True if `raw` matches the official username format (a-z, 0-9, '_', '.', 3..16 chars,
# no leading/trailing/repeated separators).
static func is_valid_format(raw: String) -> bool:
	var s := raw.strip_edges().to_lower()
	if s.length()<MIN_LENGTH or s.length()>MAX_LENGTH:
		return false
	if s[0] in [".","_"] or s[s.length()-1] in [".","_"]:
		return false
	var prev_sep := false
	for i in s.length():
		var code := s.unicode_at(i)
		var is_sep := (code==46 or code==95) # '.' or '_'
		var is_alnum := (code>=97 and code<=122) or (code>=48 and code<=57)
		if not is_alnum and not is_sep:
			return false
		if is_sep and prev_sep:
			return false
		prev_sep = is_sep
	return true

# True if the username is one of the 50 pre-registered bot accounts.
static func is_reserved(raw: String) -> bool:
	_ensure_set()
	return _reserved_set.has(raw.strip_edges().to_lower())

# True if a real player is allowed to register/use this username.
static func is_available_for_user(raw: String) -> bool:
	return is_valid_format(raw) and not is_reserved(raw)

# As many different names as asked for.
static func draw(count: int,random: RandomNumberGenerator) -> Array:
	var left := ALL.duplicate()
	var taken := []
	for i in mini(count,left.size()):
		taken.append(left.pop_at(random.randi_range(0,left.size()-1)))
	return taken
