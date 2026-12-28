extends RefCounted
# Weather as it is heard. The game has none yet, so by default there is only a
# breeze. Whoever creates the weather calls set_weather() for the whole city or
# set_region() for one part of it; loudness follows on its own.
const Sound = preload("sound.gd")
const Town = preload("town.gd")
# Rain loops and the strength at which each one is the main voice.
const RAIN := {"clima/chuva_garoa":0.12,"clima/chuva_fraca":0.32,"clima/chuva_moderada":0.55,"clima/chuva_intensa":0.78,"clima/chuva_tempestade":1.0}
signal thunder(strength: float)
var hub: Node
var lines := {}
var city := {rain=0.0,wind=0.15,storm=0.0}
var regions := {}
# What is falling now, always on its way to what was asked for.
var rain := 0.0
var wind := 0.15
var storm := 0.0
# Water left on the ground: comes fast, leaves slowly.
var wet := 0.0
var covered := 0.0
var high := 0.0
var bolt := 6.0
var gust := 4.0
var random := RandomNumberGenerator.new()

func _init(sound: Node) -> void:
	hub = sound
	for name: String in RAIN:
		add(name,name,1.2)
	for name in ["gotas_asfalto","gotas_teto","gotas_vidro","gotas_metal","agua_escorrendo","agua_acumulada","limpador","vento_brisa","vento_forte"]:
		add(name,"clima/"+name,0.6)
	# The roof is right above the driver: under a tunnel it dries at once.
	for name in ["gotas_teto","gotas_vidro","limpador"]:
		lines[name].player.bus = &"Weather"

func add(key: String,sound: String,time: float) -> void:
	var l: Sound.Line = hub.line(sound)
	l.rise = time
	l.fall = time
	lines[key] = l

# All from 0 to 1. storm brings thunder and gusts.
func set_weather(new_rain: float,new_wind := 0.15,new_storm := 0.0) -> void:
	city = {rain=clampf(new_rain,0,1),wind=clampf(new_wind,0,1),storm=clampf(new_storm,0,1)}

# Regions are those of town.gd. An empty name in clear_region() clears them all.
func set_region(region: String,new_rain: float,new_wind := 0.15,new_storm := 0.0) -> void:
	regions[region] = {rain=clampf(new_rain,0,1),wind=clampf(new_wind,0,1),storm=clampf(new_storm,0,1)}

func clear_region(region := "") -> void:
	if region=="":
		regions.clear()
	else:
		regions.erase(region)

# The sky above the car, given how much of each region it is in.
func sample(shares: Dictionary) -> Dictionary:
	var sum := {rain=0.0,wind=0.0,storm=0.0}
	var total := 0.0
	for region: String in shares:
		var here: Dictionary = regions.get(region,city)
		for key: String in sum:
			sum[key] += here[key]*shares[region]
		total += shares[region]
	for key: String in sum:
		sum[key] /= maxf(total,0.001)
	return sum

func step(dt: float,shares: Dictionary,p: Vector3,speed: float,driving: bool) -> void:
	var goal := sample(shares)
	rain = move_toward(rain,goal.rain,dt*0.12)
	wind = move_toward(wind,goal.wind,dt*0.15)
	storm = move_toward(storm,goal.storm,dt*0.2)
	wet = move_toward(wet,1.0 if rain>0.5 else rain*2,dt*(0.03+rain*0.12)) if rain*2>wet else move_toward(wet,0,dt*0.012)
	var open := 1-covered
	var names := RAIN.keys()
	for i in names.size():
		var here: float = RAIN[names[i]]
		var below: float = RAIN[names[i-1]] if i>0 else 0.0
		var above: float = RAIN[names[i+1]] if i<names.size()-1 else 9.0
		var share := 0.0
		if rain>below and rain<above:
			share = (rain-below)/(here-below) if rain<=here else 1-(rain-here)/(above-here)
		# In a tunnel some of it still comes in from the mouths.
		lines[names[i]].set_level(sin(clampf(share,0,1)*PI/2)*(1-covered*0.75))
	var close := (1-high)*open
	lines.gotas_asfalto.set_level(clampf(rain*1.3,0,0.8)*close*(1-clampf(speed/30,0,0.6)))
	lines.gotas_teto.set_level(clampf(rain*1.4,0,1)*close*float(driving),1+rain*0.12)
	lines.gotas_vidro.set_level(clampf(rain*1.1+speed*rain*0.02,0,1)*close*float(driving),1+speed/90)
	lines.gotas_metal.set_level(clampf(rain-0.1,0,0.7)*close*0.6)
	lines.agua_escorrendo.set_level(clampf(wet-0.35,0,0.65)*(1-high)*0.8)
	lines.agua_acumulada.set_level(clampf(wet-0.55,0,0.45)*(1-high)*0.9)
	lines.limpador.set_level(0.7*float(driving and rain>0.08)*(1-high)*open,clampf(0.8+rain*0.6,0.8,1.4))
	lines.vento_brisa.set_level(clampf(0.5+high*0.5-wind*0.4,0,1)*(1-covered*0.8))
	lines.vento_forte.set_level(clampf((wind-0.2)*1.3+high*0.25,0,1)*(1-covered*0.8),0.88+wind*0.25)
	gusts(dt,p)
	thunders(dt,p)

func gusts(dt: float,p: Vector3) -> void:
	if wind<0.35 or covered>0.5:
		return
	gust -= dt
	if gust>0:
		return
	gust = random.randf_range(3,11)/(0.4+wind)
	var side := Vector3.FORWARD.rotated(Vector3.UP,random.randf()*TAU)
	hub.at("clima/rajada",p+side*9,(wind-1)*8)
	hub.at("natureza/folhas_arrastadas",p-side*6,(wind-1)*4)
	if wind>0.55:
		hub.at("clima/objeto_leve",p+side*random.randf_range(6,16),(wind-1)*5)

func thunders(dt: float,p: Vector3) -> void:
	if storm<0.05:
		return
	bolt -= dt
	if bolt>0:
		return
	bolt = random.randf_range(5,17)/(0.35+storm)
	strike(p,"intenso" if storm>0.8 and random.randf()<0.4 else ("perto" if random.randf()<storm*0.7 else "longe"))

# Also for lightning that is seen: call it when the light should be heard.
func strike(p: Vector3,how: String) -> void:
	var away: float = {"longe":900.0,"perto":320.0,"intenso":120.0}[how]
	hub.at("clima/trovao_"+how,p+Vector3(away,140,0).rotated(Vector3.UP,random.randf()*TAU),2.0 if how=="longe" else 0.0)
	thunder.emit({"longe":0.2,"perto":0.7,"intenso":1.2}[how])

func leave() -> void:
	for name: String in lines:
		hub.drop(lines[name])
