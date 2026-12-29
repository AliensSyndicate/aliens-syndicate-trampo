extends RefCounted
# What each sound is for. A sound is named by its file without the final number,
# so "batida/carro_2" stands for every take of that crash. Dropping another take
# in audio/banco, recorded or synthesised, is enough for the game to use it.
const FOLDER := "res://audio/banco/"
const FAMILIES := ["ar","batida","bicho","buzina","capota","cidade","clima","emergencia","evento","explosao","gente","interface","motor","natureza","nitro","pneu","quebra"]
# The channels of the design, in the order of a future settings screen.
const CHANNELS := ["Master","Vehicles","Tires","Nitro","Collisions","Destruction","Pedestrians","Passengers","Animals","Environment","Weather","Emergency","Interface","Events"]

# The longest matching prefix wins; missing fields come from BASE.
# bus, gain in dB, rank (who yields when voices run out), near and reach in
# metres, tone and swing (random pitch and dB), rest (seconds before the same
# sound may start again) and most (how many of it at once).
const BASE := {bus="Environment",gain=0.0,rank=30,near=6.0,reach=70.0,tone=0.05,swing=1.5,rest=0.05,most=3}
const RULES := {
	"motor/": {bus="Vehicles",rank=55,near=6.0,reach=60.0,tone=0.04,most=4},
	"motor/estouro": {gain=-5.0,rest=0.12},
	"motor/marcha": {gain=-10.0,rest=0.1},
	"motor/freio_ar": {gain=-5.0,reach=55.0,rest=0.5},
	"motor/valvula_ar": {gain=-8.0,rest=0.3},
	"buzina/": {bus="Vehicles",gain=-1.0,rank=60,near=9.0,reach=130.0,tone=0.02,rest=0.18,most=3},
	"pneu/": {bus="Tires",rank=65,near=8.0,reach=60.0,most=3},
	"pneu/meio_fio": {gain=-3.0,rest=0.07},
	"pneu/pouso_forte": {gain=0.0,rank=85},
	"pneu/arrancada": {gain=-3.0,rest=1.5},
	"nitro/": {bus="Nitro",rank=88,tone=0.0,swing=0.5,rest=0.4,most=1},
	"ar/": {bus="Vehicles",rank=50,near=7.0,reach=50.0,rest=0.12,most=3},
	"batida/": {bus="Collisions",rank=80,near=9.0,reach=110.0,tone=0.07,rest=0.06,most=4},
	"batida/contato": {gain=-4.0,rank=60,rest=0.08},
	"batida/frontal": {gain=-3.0,rank=84,most=2},
	"batida/lateral": {gain=-4.0,rank=82,most=2},
	"batida/traseira": {gain=-4.0,rank=82,most=2},
	"capota/": {bus="Collisions",rank=78,near=9.0,reach=100.0,tone=0.08,rest=0.07,most=4},
	"capota/repouso": {rank=45,most=2},
	"quebra/": {bus="Destruction",rank=70,near=8.0,reach=90.0,tone=0.08,swing=2.0,rest=0.05,most=3},
	"quebra/pedaco": {gain=-4.0,rank=40,reach=45.0,tone=0.14,rest=0.06,most=4},
	"explosao/": {bus="Destruction",rank=95,near=22.0,reach=400.0,rest=0.05,most=2},
	"explosao/eco": {gain=-6.0,rank=70},
	"gente/": {bus="Pedestrians",rank=58,near=5.0,reach=45.0,tone=0.05,rest=0.25,most=3},
	"gente/fala_": {rank=98,near=16.0,reach=64.0,tone=0.0,swing=0.0,most=1},
	"gente/fala_job_": {bus="Passengers",near=22.0,rank=105},
	"bicho/": {bus="Animals",rank=48,near=5.0,reach=60.0,tone=0.06,rest=0.2,most=3},
	"bicho/revoada": {gain=1.0,rank=60,near=7.0,rest=0.8,most=2},
	"bicho/patas": {gain=-6.0,rank=35,reach=22.0},
	"bicho/cao_longe": {rank=20,near=30.0,reach=160.0},
	"natureza/": {rank=25,near=5.0,reach=35.0,rest=0.4,most=2},
	"cidade/": {rank=22,near=9.0,reach=95.0,rest=0.3,most=3},
	"cidade/passa_": {near=11.0,reach=130.0},
	"cidade/onibus_": {near=12.0,reach=130.0},
	"cidade/passos": {bus="Pedestrians",gain=-7.0,rank=24,near=2.6,reach=16.0,most=4},
	"cidade/conversa": {bus="Pedestrians",near=4.0,reach=28.0},
	"cidade/camelo": {bus="Pedestrians",near=9.0,reach=80.0,rest=1.2,most=2},
	"cidade/sino": {near=45.0,reach=320.0,rest=1.0},
	"cidade/buzina_longe": {bus="Vehicles",near=30.0,reach=170.0},
	"emergencia/": {bus="Emergency",rank=52,near=20.0,reach=260.0,tone=0.0,swing=0.5,most=2},
	"clima/": {bus="Weather",rank=35,near=10.0,reach=90.0,rest=0.3},
	"clima/chuva": {gain=-6.0},
	"clima/gotas": {gain=-5.0},
	"clima/agua": {gain=-3.0},
	"clima/trovao": {rank=75,near=300.0,reach=2500.0,rest=0.8,most=3},
	"interface/": {bus="Interface",rank=100,gain=-4.0,tone=0.0,swing=0.0,rest=0.04,most=2},
	"evento/": {bus="Events",rank=100,gain=-3.0,tone=0.0,swing=0.0,rest=0.1,most=2},
}

static var cache := {}

static func rule(sound: String) -> Dictionary:
	if cache.has(sound):
		return cache[sound]
	var found := BASE.duplicate()
	var names := RULES.keys().filter(func(k): return sound.begins_with(k))
	names.sort_custom(func(a,b): return a.length()<b.length())
	for k: String in names:
		found.merge(RULES[k],true)
	found.bus = StringName(found.bus)
	cache[sound] = found
	return found

# "batida/carro_2_1" is take 1 of "batida/carro_2".
static func title(file: String) -> String:
	var tail := file.get_slice("_",file.get_slice_count("_")-1)
	return file.left(-tail.length()-1) if tail.is_valid_int() else file

# Works in the editor and in exported builds, where only imports exist.
static func files() -> Dictionary:
	var found := {}
	for family: String in FAMILIES:
		if not DirAccess.dir_exists_absolute(FOLDER+family):
			continue
		for name in ResourceLoader.list_directory(FOLDER+family):
			if name.get_extension()=="wav" or name.get_extension()=="ogg":
				var file := family+"/"+name.get_basename()
				var key := title(file)
				if not found.has(key):
					found[key] = []
				found[key].append(FOLDER+family+"/"+name)
	return found
