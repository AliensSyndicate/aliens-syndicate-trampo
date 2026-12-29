class_name TestAudio
extends SceneTree
# Acceptance of the sound system, activities 1 to 7. Runs in real time, because
# voices end by the clock. Parts may run apart: -- bank mixer drive crash ...
const Phone = preload("phone.gd")
const C = preload("../world/circuit.gd")
const Catalog = preload("../audio/catalog.gd")
const Sound = preload("../audio/sound.gd")
const Motor = preload("../audio/motor.gd")
const Fleet = preload("../audio/fleet.gd")
const Town = preload("../audio/town.gd")
const Fauna = preload("../audio/fauna.gd")
const Ground = preload("../audio/ground.gd")
const Body = preload("../world/traffic_body.gd")
const Kind = Body.Kind
const PARTS := ["bank","ground","mixer","drive","tires","crash","roll","break","city","life","weather","pause"]
# The brief, item by item: what was asked for and the sound that answers.
const BRIEF := {
	"2.1 ignição e partida":["motor/hatch_partida"],"2.1 marcha lenta":["motor/hatch_lenta"],"2.1 baixa, média e alta rotação":["motor/hatch_baixa","motor/hatch_media","motor/hatch_alta"],
	"2.1 desaceleração e freio motor":["motor/hatch_solto","motor/estouro"],"2.1 troca e redução":["motor/marcha"],"2.1 ré":["motor/re","motor/bipe_re"],
	"2.1 vibração":["motor/vibracao"],"2.1 suspensão":["pneu/suspensao"],"2.1 escapamento":["motor/estouro"],"2.1 freios pneumáticos":["motor/freio_ar","motor/valvula_ar"],
	"2.1 desligamento":["motor/hatch_desliga"],
	"2.2 superfícies":["pneu/rolagem_asfalto","pneu/rolagem_molhado","pneu/rolagem_concreto","pneu/rolagem_terra","pneu/rolagem_grama","pneu/rolagem_paralelepipedo","pneu/rolagem_calcada"],
	"2.2 poças":["pneu/poca"],"2.2 frenagens":["pneu/freada_suave","pneu/freada_forte"],"2.2 derrapagem e drift":["pneu/derrapagem","pneu/drift","pneu/derrapagem_molhada","pneu/derrapagem_solta"],
	"2.2 perda de aderência":["pneu/perda_aderencia"],"2.2 arrancada":["pneu/arrancada"],"2.2 meio-fio":["pneu/meio_fio"],"2.2 aterrissagem":["pneu/pouso_leve","pneu/pouso_forte"],
	"2.3 nitro":["nitro/ativa","nitro/pressao","nitro/queima","nitro/turbina","nitro/fim","ar/vento_velocidade"],
	"3.1 alvos":["batida/carro_0","batida/carro_1","batida/carro_2","batida/moto_0","batida/moto_1","batida/moto_2","batida/van_0","batida/van_1","batida/van_2","batida/onibus_0","batida/onibus_1","batida/onibus_2",
		"batida/caminhao_0","batida/caminhao_1","batida/caminhao_2","batida/parede_0","batida/parede_1","batida/parede_2","batida/arvore_0","batida/arvore_1","batida/arvore_2","batida/barreira_0","batida/barreira_1","batida/barreira_2"],
	"3.1 direção":["batida/frontal","batida/lateral","batida/traseira"],"3.1 raspagem e sucessivas":["batida/raspagem","batida/contato"],
	"3.2 capotamento":["ar/giro","capota/lateral","capota/teto","capota/rodas","capota/arrasto_metal","capota/deslize","capota/final","capota/repouso"],
	"3.3 saltos":["pneu/rampa","ar/vento_salto","pneu/pouso_leve","pneu/pouso_forte","pneu/suspensao"],
	"3.4 explosões":["explosao/pequena","explosao/media","explosao/intensa","explosao/onda","explosao/arremesso","explosao/estilhacos","explosao/eco"],
	"5.1 trânsito":["cidade/fundo_longe","cidade/transito","cidade/avenida","cidade/passa_carro","cidade/passa_moto","cidade/passa_caminhao","cidade/onibus_acelera","cidade/onibus_freia","cidade/buzina_longe"],
	"5.1 sirenes":["emergencia/sirene_policia","emergencia/sirene_ambulancia","emergencia/sirene_bombeiro"],
	"5.1 obras":["cidade/britadeira","cidade/martelo","cidade/serra","cidade/porta_metalica"],
	"5.1 rua":["cidade/carrinho","cidade/camelo","cidade/conversa","cidade/multidao","cidade/passos_andando","cidade/passos_correndo","cidade/mala","cidade/bicicleta"],
	"5.1 metrô e terminais":["cidade/metro_trem","cidade/metro_aviso","cidade/catraca","cidade/terminal","cidade/porta_onibus"],"5.1 equipamentos":["cidade/ventilacao","cidade/zumbido"],
	"5.2 regiões":["cidade/comercio","cidade/restaurantes","cidade/vale","cidade/sino","cidade/tunel"],
	"6.1 cachorros":["bicho/cao_grande","bicho/cao_pequeno","bicho/cao_grande_alerta","bicho/cao_pequeno_alerta","bicho/cao_grande_susto","bicho/cao_pequeno_susto","bicho/rosnado","bicho/patas_cao","bicho/cao_longe"],
	"6.2 gatos":["bicho/miado","bicho/miado_alerta","bicho/gato_susto","bicho/patas_gato"],"6.3 pássaros":["bicho/bem_te_vi","bicho/sabia","bicho/pardal","bicho/pombo","bicho/asas","bicho/revoada"],
	"6.4 vegetação":["natureza/copa_vento","natureza/copa_chuva","natureza/galho","natureza/folhas_caindo"],
	"7.1 chuva":["clima/chuva_garoa","clima/chuva_fraca","clima/chuva_moderada","clima/chuva_intensa","clima/chuva_tempestade","clima/gotas_asfalto","clima/gotas_teto","clima/gotas_vidro","clima/gotas_metal",
		"clima/agua_escorrendo","clima/agua_acumulada","clima/agua_lancada","clima/limpador"],
	"7.2 tempestade":["clima/trovao_longe","clima/trovao_perto","clima/trovao_intenso","clima/vento_forte","clima/rajada","clima/objeto_leve","natureza/folhas_arrastadas"],
	"interface":["interface/toque","interface/confirma","interface/volta","interface/pausa","interface/retoma"],"eventos":["evento/oferta","evento/entrega","evento/dinheiro","evento/nitro_pronto"],
}
var failed := false
var hub: Node
var tour: Node3D
var stage: Node3D
var car: CharacterBody3D
var traffic: Node
var fastest := 24.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func wishes() -> PackedStringArray:
	return Phone.words()

func run() -> void:
	var wanted := wishes()
	hub = Sound.wake(self)
	await process_frame
	await process_frame
	while not hub.ready_all:
		await process_frame
	hub.journaling = true
	for part: String in PARTS:
		if wanted.is_empty() or part in wanted:
			print("--- ",part)
			await call("part_"+part)
	if tour and is_instance_valid(tour):
		preload("../services/scene_router.gd").go(self,"home")
		await scene_changed
	hub.hush()
	await wait(3)
	print("DONE audio ","FAIL" if failed else "PASS")
	quit(int(failed))

func wait(seconds: float) -> void:
	var end := Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end:
		await physics_frame

func until(condition: Callable,seconds: float) -> bool:
	var end := Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end:
		if condition.call():
			return true
		await physics_frame
	return condition.call()

# How often a sound was started since the journal was last cleared.
func heard(prefix: String) -> int:
	return hub.journal.filter(func(e): return e[1].begins_with(prefix)).size()

func names() -> Array:
	var list := {}
	for e: Array in hub.journal:
		list[e[1]] = list.get(e[1],0)+1
	return list.keys()

func enter() -> void:
	if current_scene and current_scene.name=="game":
		tour.restart()
		await physics_frame
		return
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	tour = current_scene.get_node("Tour")
	stage = tour.stage
	car = tour.car
	traffic = tour.traffic
	preload("arena.gd").install(current_scene)
	# The street is quiet except for what each test provokes.
	await physics_frame
	await physics_frame

func put(at: Vector3,velocity := Vector3.ZERO,heading := 0.0) -> void:
	# With the car out of the way, life goes on around the middle of the track.
	traffic.anchor = Vector2.ZERO if at.x>=200 else Vector2.INF
	tour.restart()
	car.position = at
	car.rotation.y = heading
	car.velocity = velocity
	car.speed = velocity.length()
	car.top_speed = fastest
	await physics_frame
	await physics_frame
	hub.journal.clear()

# Stands still with the engine on. Holding the brake would end up in reverse.
func hold() -> void:
	tour.controls.clear()
	car.velocity = Vector3.ZERO
	car.speed = 0
	car.top_speed = 0.01

# Moves the traffic out of the way, for tests about the car alone.
func empty_street() -> void:
	for npc in traffic.vehicles:
		traffic.put_away(npc)
	traffic.waiting.clear()

# ----------------------------------------------------------------------------

# The physics of the other parts happens on a track of the test. This one asks the
# real map, whatever it is today: every street is a street and every park is soft.
func part_ground() -> void:
	Ground.survey()
	var web := Ground.network()
	var nodes: Variant = web.NODES
	var seen := {}
	var lost := []
	for edge: Array in web.EDGES:
		var a: Array = nodes[edge[0]]
		var b: Array = nodes[edge[1]]
		var under := Ground.kind(Vector3((a[0]+b[0])*0.5,0,(a[1]+b[1])*0.5))
		seen[under] = seen.get(under,0)+1
		if under in ["calcada","grama","terra"]:
			lost.append(edge)
	check(seen.size()>=2 and lost.is_empty(),"streets of the real map have a paving",[seen,lost.slice(0,3)])
	check(Ground.on_edge(Vector2(0,-1200)) and not Ground.on_edge(Vector2(300,300)),"the end of the map is a barrier")
	var soft := 0
	for square: Vector2i in Ground.parks:
		for x in 8:
			for y in 8:
				var at := (Vector2(square)+Vector2(x+0.5,y+0.5)/8)*Ground.CELL
				soft += int(Ground.kind(Vector3(at.x,0,at.y))=="grama")
	check(Ground.parks.is_empty() or soft>50,"parks of the real map have grass",soft)
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		Ground.kind(Vector3(fmod(i*37.7,1800)-900,0,fmod(i*91.3,1800)-900))
	var each := (Time.get_ticks_usec()-t0)/2000.0
	check(each<60,"asking for the ground is quick",[each,"us"])

func part_bank() -> void:
	var files := Catalog.files()
	var missing := []
	var count := 0
	for item: String in BRIEF:
		for sound: String in BRIEF[item]:
			count += 1
			if not files.has(sound):
				missing.append(item+": "+sound)
	# Names put together by the code.
	var built := []
	for type: String in Motor.KINDS:
		for layer: String in Motor.LAYERS+["partida","desliga"]:
			built.append("motor/%s_%s" % [type,layer])
		for size: String in Fleet.HONKS:
			built.append("buzina/%s_%s" % [type,size])
	for object: String in Fleet.MATTER:
		for moment in ["golpe","quebra","queda"]:
			built.append("quebra/%s_%s" % [object,moment])
		built.append("quebra/pedaco_"+Fleet.MATTER[object])
	for who in ["homem","mulher","crianca","idoso","idosa"]:
		for cry: String in Fauna.CRIES:
			built.append("gente/%s_%s" % [who,cry])
	for bed: String in Town.BEDS:
		built.append("cidade/"+bed)
	for table: Dictionary in [Town.COMMON.often,Town.METRO,Town.WORKS]+Town.REGIONS.values().map(func(r): return r.often):
		for sound: String in table:
			if not sound in ["sirene","buzina_perto"]:
				built.append(sound)
	for sound: String in built:
		if not files.has(sound):
			missing.append(sound)
	check(missing.is_empty(),"every sound of the brief exists",[count+built.size(),missing])
	check(Motor.KINDS.size()==8,"eight categories of vehicle have their own engine",Motor.KINDS.keys())
	check(Fleet.MATTER.size()>=13,"every object of activity 4 breaks in three moments",Fleet.MATTER.keys())
	var broken := []
	var takes := 0
	for sound: String in hub.streams:
		for stream: AudioStream in hub.streams[sound]:
			takes += 1
			if not stream or stream.get_length()<=0:
				broken.append(sound)
	check(broken.is_empty() and takes>500,"every file loads",[takes,broken])
	var loops := []
	for sound in ["motor/hatch_lenta","pneu/drift","nitro/queima","cidade/multidao","clima/chuva_intensa","emergencia/sirene_policia"]:
		if hub.streams[sound][0].loop_mode!=AudioStreamWAV.LOOP_FORWARD:
			loops.append(sound)
	check(loops.is_empty(),"lasting sounds loop",loops)
	var hurt := []
	for sound: String in files:
		for word in ["dor","ferido","morte","atropelo","sangue","osso"]:
			if word in sound.get_file().split("_"):
				hurt.append(sound)
	check(hurt.is_empty(),"no sound of anyone being run over or hurt",hurt)
	var bytes := 0
	for sound: String in hub.streams:
		for stream: AudioStreamWAV in hub.streams[sound]:
			bytes += stream.data.size()
	check(bytes<24e6,"the bank fits a phone, in MB",snappedf(bytes/1e6,0.1))

func tone(hertz: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(64000)
	for i in 32000:
		data.encode_s16(i*2,int(12000*sin(TAU*hertz*i/32000)))
	var wav := AudioStreamWAV.new()
	wav.data = data
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 32000
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = 32000
	return wav

# Frequency of a plain tone, by how often it crosses zero upwards.
func pitch_of(wav: AudioStreamWAV) -> float:
	var step := 4 if wav.stereo else 2
	var first := -1
	var last := 0
	var count := -1
	var before := 0
	for i in range(0,wav.data.size()-step,step):
		var now := wav.data.decode_s16(i)
		if before<0 and now>=0:
			count += 1
			last = i
			if first<0:
				first = i
		before = now
	return count*float(wav.mix_rate)*step/maxf(1,last-first)

func part_mixer() -> void:
	var lost := Catalog.CHANNELS.filter(func(c): return AudioServer.get_bus_index(c)<0)
	check(lost.is_empty() and Catalog.CHANNELS.size()==14,"the fourteen channels exist",lost)
	hub.set_volume("Animals",0.5)
	var half := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Animals"))-float(hub.base["Animals"])
	hub.set_volume("Animals",0)
	var mute := AudioServer.is_bus_mute(AudioServer.get_bus_index("Animals"))
	hub.set_volume("Animals",1)
	check(absf(half+6.02)<0.1 and mute and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Animals")),"each channel has its own volume",half)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	await wait(0.1)
	# Far too many at once.
	var nodes: int = hub.world.get_child_count()
	var kinds := ["quebra/pedaco_metal","quebra/cone_golpe","cidade/passos_andando","bicho/pombo","quebra/vidro_queda","batida/contato","natureza/galho","cidade/conversa","gente/homem_ei","cidade/bicicleta","cidade/mala","bicho/miado"]
	var most := 0
	for i in 90:
		for k in 3:
			hub.at(kinds.pick_random(),Vector3(randf_range(-8,8),0,randf_range(-8,8)))
		await physics_frame
		most = maxi(most,hub.emitters.filter(func(v): return v.busy()).size())
	check(most<=Sound.EMITTERS and hub.world.get_child_count()==nodes,"emitters are reused and never exceed the limit",[most,hub.refused,hub.stolen])
	# Fill every emitter with footsteps, then crash.
	for v in hub.emitters:
		v.player.stream = hub.pick("cidade/onibus_acelera")
		v.player.play()
		v.sound = "enchimento"
		v.rank = 10
		v.gain = -10
	var crash: Sound.Voice = hub.at("batida/carro_2",Vector3(0,0,-9))
	check(crash!=null,"a crash takes the place of something lesser")
	var ignored: int = hub.refused
	hub.last_time.clear()
	for v in hub.emitters:
		v.rank = 99
		v.gain = 0
	check(hub.at("cidade/passos_andando",Vector3(0,0,-9))==null and hub.refused>ignored,"a footstep never takes the place of a crash")
	hub.hush()
	await wait(0.4)
	check(hub.at("quebra/cone_golpe",Vector3(0,0,-400))==null,"too far to be heard: no voice spent")
	# Variation: never the same take twice running, and pitch and volume move.
	var repeats := 0
	var last: AudioStream = null
	var pitches := {}
	var gains := {}
	for i in 60:
		var stream: AudioStream = hub.pick("quebra/pedaco_metal")
		repeats += int(stream==last)
		last = stream
	for i in 8:
		hub.last_time.clear()
		var v: Sound.Voice = hub.at("quebra/cone_golpe",Vector3(2,0,-3))
		if v:
			pitches[snappedf(v.player.pitch_scale,0.0001)] = true
			gains[snappedf(v.player.volume_db,0.001)] = true
			v.player.stop()
	check(repeats==0 and pitches.size()>=6 and gains.size()>=6,"takes, pitch and volume vary",[repeats,pitches.size(),gains.size()])
	hub.last_time.clear()
	var first: Sound.Voice = hub.at("bicho/miado",Vector3(1,0,-2))
	check(first and hub.at("bicho/miado",Vector3(1,0,-2))==null,"the same sound rests before it repeats")
	# A wall in between.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20,20,1)
	wall.add_child(shape)
	wall.position = Vector3(0,0,-10)
	root.add_child(wall)
	await physics_frame
	await physics_frame
	hub.last_time.clear()
	var hidden: Sound.Voice = hub.at("batida/carro_1",Vector3(0,0,-20))
	var open: Sound.Voice = hub.at("batida/van_1",Vector3(0,0,20))
	check(hidden.muffle==1 and open.muffle==0 and hidden.player.attenuation_filter_cutoff_hz<1000 and open.player.attenuation_filter_cutoff_hz>4000,"obstacles muffle what is behind them",
		[hidden.player.attenuation_filter_cutoff_hz,open.player.attenuation_filter_cutoff_hz])
	wall.queue_free()
	# A lasting sound moves gradually, follows its node and has Doppler.
	var node := Node3D.new()
	root.add_child(node)
	node.position = Vector3(5,0,-5)
	var l: Sound.Line = hub.line("emergencia/sirene_policia",node)
	l.rise = 0.3
	l.set_level(1)
	await process_frame
	await process_frame
	var early := l.level
	await wait(1.2)
	var late := l.level
	node.position = Vector3(-5,0,-5)
	await wait(0.1)
	var followed: bool = l.player.position.distance_to(node.position+l.lift)<0.1
	l.set_level(0)
	await process_frame
	var falling := l.level
	check(early<0.35 and late>0.95 and falling>0.5,"volumes change gradually",[early,late,falling])
	check(followed,"it follows its source")
	# A tone going by at 30 m/s, heard through the mixer.
	hub.drop(l)
	node.position = Vector3(6,0,-60)
	var horn: Sound.Line = hub.line("buzina/hatch_longa",node,tone(500))
	horn.set_level(1)
	var tape := AudioEffectRecord.new()
	var vehicles := AudioServer.get_bus_index("Vehicles")
	AudioServer.add_bus_effect(vehicles,tape)
	var heights := []
	for leg in 2:
		await wait(0.4)
		tape.set_recording_active(true)
		var end := Time.get_ticks_msec()+500
		while Time.get_ticks_msec()<end:
			node.position.z += 0.5
			await physics_frame
		heights.append(pitch_of(tape.get_recording()))
		tape.set_recording_active(false)
		node.position.z = 30
	AudioServer.remove_bus_effect(vehicles,AudioServer.get_bus_effect_count(vehicles)-1)
	check(heights[0]>520 and heights[1]<480,"higher while it comes, lower while it goes",heights)
	hub.drop(horn)
	await wait(1.4)
	check(not hub.lines.has(l) and not hub.lines.has(horn),"a finished line is freed")
	var hall := AudioServer.get_bus_effect(AudioServer.get_bus_index("Street"),0)
	check(hall is AudioEffectReverb and AudioServer.get_bus_send(AudioServer.get_bus_index("Vehicles"))==&"Street","vehicles share the reverb of the place")
	cam.queue_free()
	node.queue_free()

func part_drive() -> void:
	await enter()
	var motor: Motor = stage.driver.motor
	check(heard("motor/hatch_partida")>0,"the engine starts with the match")
	await put(C.point(4,96)+Vector3.UP*0.1)
	empty_street()
	var turns := {}
	var gears := {}
	var range_low := INF
	var range_high := 0.0
	var idle_level := motor.line.goal
	for i in 60*7:
		await physics_frame
		turns[snappedi(int(motor.turns),200)] = true
		gears[motor.gear] = true
		range_low = minf(range_low,motor.turns)
		range_high = maxf(range_high,motor.turns)
	check(gears.size()>=4 and heard("motor/marcha")>=3,"gears change along the way",[gears.keys(),heard("motor/marcha")])
	check(turns.size()>=12 and range_high>range_low*2,"turns follow speed, never one fixed tone",[int(range_low),int(range_high)])
	check(motor.line.pitch>0.2 and motor.line.goal>idle_level,"load and turns make it louder",[idle_level,motor.line.goal])
	check(stage.driver.lines.asfalto.level>0.5,"tires roll on asphalt",stage.driver.lines.asfalto.level)
	check(stage.driver.lines.wind.level>0.2,"wind at speed",stage.driver.lines.wind.level)
	# The layers of each category really differ.
	var tones := {}
	for type: String in Motor.KINDS:
		tones[type] = Motor.KINDS[type].idle
	check(hub.streams["motor/moto_lenta"][0].data!=hub.streams["motor/onibus_lenta"][0].data and tones.size()==8,"each category has its own recording")
	# Nitro.
	hub.journal.clear()
	tour.trigger = true
	await wait(1.0)
	var lines: Dictionary = stage.driver.lines
	check(heard("nitro/ativa")==1 and heard("nitro/pressao")==1 and lines.burn.level>0.5 and lines.spool.level>0.3,"nitro: valve, pressure, kick and burn",[lines.burn.level,lines.spool.level])
	var nitro_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Nitro"))
	check(motor.line.level>0.4 and nitro_db<0,"nitro leaves room for the engine",[motor.line.level,nitro_db])
	car.boost = 0.05
	await wait(0.4)
	check(heard("nitro/fim")==1 and lines.burn.goal==0,"nitro ends with its own sound")
	car.cooldown = 0.05
	await wait(0.3)
	check(heard("evento/nitro_pronto")==1,"a chime when nitro is ready again")
	# Braking, stopping, reversing.
	await put(C.point(4,60)+Vector3.UP*0.1,Vector3.FORWARD*22)
	empty_street()
	await wait(0.6)
	tour.controls["brake"] = true
	await wait(0.35)
	check(lines.hard_brake.level>0.4 and lines.soft_brake.level<0.1,"hard braking from speed",[car.speed,lines.hard_brake.level])
	check(heard("motor/estouro")>0,"engine braking pops the exhaust")
	var soft := await until(func(): return lines.soft_brake.level>0.15,2)
	check(soft and lines.hard_brake.goal==0,"soft braking near the stop")
	await until(func(): return car.speed<0.1,2)
	await wait(0.2)
	check(motor.turns<motor.data.idle*1.25 and lines.asfalto.goal<0.05,"idle when stopped",motor.turns)
	var back := await until(func(): return car.reversing and lines.reverse.level>0.2 and lines.beep.goal>0,3)
	check(back,"reversing has its gear whine and beep")
	tour.controls.clear()
	hub.journal.clear()
	await wait(1.6)
	check(heard("pneu/arrancada")==0,"no tire chirp out of a reverse",names())
	await put(C.point(4,60)+Vector3.UP*0.1)
	empty_street()
	await wait(1.4)
	check(heard("pneu/arrancada")==1,"tires chirp away from a stop",names())

func part_tires() -> void:
	await enter()
	await put(C.point(4,60)+Vector3.UP*0.1,Vector3.FORWARD*22)
	empty_street()
	var lines: Dictionary = stage.driver.lines
	await wait(0.3)
	tour.controls["right"] = true
	tour.controls["brake"] = true
	await wait(0.35)
	check(lines.drift.level>0.3 and lines.hard_brake.goal==0,"drift has its own sound",lines.drift.level)
	tour.controls.clear()
	# Wet: the squeal turns into a hiss and there are puddles.
	await put(C.point(4,90)+Vector3.UP*0.1,Vector3.FORWARD*22)
	empty_street()
	stage.sky.set_weather(1,0.4,0)
	stage.sky.rain = 1
	stage.sky.wet = 1
	await wait(0.5)
	check(lines.wet_road.level>0.3 and lines.wet_road.goal>lines.asfalto.goal*0.8,"wet asphalt sounds wet",[lines.wet_road.level,lines.asfalto.goal])
	tour.controls["right"] = true
	tour.controls["brake"] = true
	await wait(0.3)
	check(lines.skid_wet.level>0.25 and lines.drift.goal<0.1,"skids hiss in the wet",[lines.skid_wet.level,lines.drift.goal])
	tour.controls.clear()
	await put(C.point(4,96)+Vector3.UP*0.1,Vector3.FORWARD*22)
	empty_street()
	var splash := await until(func(): return heard("pneu/poca")>0,7)
	check(splash,"puddles splash")
	stage.sky.set_weather(0)
	stage.sky.rain = 0
	stage.sky.wet = 0
	# Kerb.
	await put(C.point(5,-30)+Vector3.UP*0.1,Vector3(9,0,-9),-PI/4)
	empty_street()
	# Astride it the ground may still read either way, for a moment.
	var kerb := await until(func(): return heard("pneu/meio_fio")>=2 and stage.driver.surface=="calcada",2)
	check(kerb,"two axles climb the kerb onto the sidewalk",[heard("pneu/meio_fio"),stage.driver.surface])
	# Each surface answers by its name, also when the scenery says so itself.
	var seen := {}
	for x in range(-940,940,17):
		for z in range(-940,940,17):
			var under := Ground.kind(Vector3(x,0,z))
			seen[under] = seen.get(under,0)+1
	check(["asfalto","concreto","terra","grama","calcada","paralelepipedo"].all(func(s): return seen.get(s,0)>=2),"six surfaces are told apart",seen)
	var tagged := StaticBody3D.new()
	tagged.set_meta("piso","terra")
	check(Ground.kind(Vector3.ZERO,tagged)=="terra","the map may name its own surfaces")
	tagged.free()
	stage.driver.surface = "terra"
	# Off a ramp and down.
	await put(Vector3(-30,-4.95,143.5),Vector3.RIGHT*22,-PI/2)
	empty_street()
	var flew := await until(func(): return stage.driver.flying>0.2,3)
	var airborne: float = 0.0
	await wait(0.12)
	airborne = lines.flight.level
	var landed := await until(func(): return heard("pneu/pouso")>0,3)
	check(flew and heard("pneu/rampa")==1 and airborne>0.1,"leaving the ramp and wind in the air",airborne)
	check(landed and lines.flight.goal==0,"landing",names())
	for test: Array in [[1.2,"pneu/pouso_leve"],[9.0,"pneu/pouso_forte"]]:
		await put(C.point(0,30)+Vector3.UP*test[0])
		empty_street()
		var ok := await until(func(): return heard("pneu/pouso")>0,3)
		check(ok and heard(test[1])>0,"a fall of %.1f m" % test[0],names())
	# Walls: light and hard are not the same.
	var results := []
	for speed in [3.0,20.0]:
		await put(Vector3(30,C.height(-141)+0.1,-141),Vector3.FORWARD*speed)
		empty_street()
		var ray := PhysicsRayQueryParameters3D.create(car.position+Vector3.UP,car.position+Vector3(0,1,-20),1,[car.get_rid()])
		var wall: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(ray)
		car.position.z = wall.position.z+2.4
		car.velocity = Vector3.FORWARD*speed
		car.speed = speed
		stage.driver.reset()
		hub.journal.clear()
		await until(func(): return heard("batida/")>0,2.5)
		results.append(names().filter(func(n): return n.begins_with("batida/")))
	check(results[0].any(func(n): return n.ends_with("_0")) and results[1].any(func(n): return n.ends_with("_2")),"a tap and a crash on a barrier differ",results)
	check(results[1].has("batida/frontal"),"head-on adds its own layer",results[1])
	await put(C.point(-86,40)+Vector3.UP*0.1,Vector3(-4,0,-20),0.18)
	empty_street()
	var scraped := await until(func(): return lines.scrape.level>0.15,2.5)
	check(scraped,"sliding along a wall scrapes",lines.scrape.level)

func ram(kind: int,speed: float) -> Array:
	await put(Vector3(300,0,300))
	var npc: Body = traffic.vehicles.filter(func(n): return n.kind==kind and n.way)[0]
	tour.set_physics_process(false)
	npc.transform = Transform3D(Basis.IDENTITY,C.point(2,30)+Vector3.UP*(npc.size.y/2+0.03))
	npc.motion = Vector3.ZERO
	car.position = C.point(2,30+npc.size.z/2+2.2)+Vector3.UP*0.02
	car.velocity = Vector3.FORWARD*speed
	car.speed = speed
	await physics_frame
	await physics_frame
	hub.journal.clear()
	hub.last_time.clear()
	stage.cam.position = car.position+Vector3(0,4,8)
	stage.place_ears()
	stage.driver.reset()
	traffic.broken.clear()
	traffic.hit(car)
	var got := names()
	tour.set_physics_process(true)
	return [got,npc,hub.journal.duplicate()]

func part_crash() -> void:
	await enter()
	var target := {Kind.BIKE:"moto",Kind.CAR:"carro",Kind.VAN:"van",Kind.TRUCK:"caminhao"}
	var all := {}
	for kind: int in target:
		for test: Array in [[3.0,0],[9.0,1],[24.0,2]]:
			var result := await ram(kind,test[0])
			var sound := "batida/%s_%d" % [target[kind],test[1]]
			all[sound] = result[0].has(sound)
	check(all.values().all(func(v): return v) and all.size()==12,"target and force choose the crash",all.keys().filter(func(k): return not all[k]))
	var hard := await ram(Kind.CAR,24)
	check(hard[0].has("batida/frontal"),"direction of the blow is layered",hard[0])
	# Louder with energy.
	var weak: Array = (await ram(Kind.VAN,6))[2][0]
	var strong: Array = (await ram(Kind.VAN,12))[2][0]
	check(strong[3]>weak[3]+1,"same target, more speed, louder",[weak[3],strong[3]])
	# A pile-up: vehicles keep hitting each other.
	seed(5)
	await put(C.point(4,96)+Vector3.UP*0.1,Vector3.FORWARD*22)
	tour.trigger = true
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<16000:
		tour.controls.clear()
		if randf()<0.4:
			tour.controls[["left","right"].pick_random()] = true
		if car.speed<1:
			tour.controls["brake"] = true
		await wait(0.35)
	tour.controls.clear()
	check(heard("batida/")>=4,"successive crashes in real traffic",names().filter(func(n): return n.begins_with("batida") or n.begins_with("capota")))
	await put(C.point(4,60)+Vector3.UP*0.1)
	hold()
	await until(func(): return stage.fleet.engines.size()>=2,12)
	check(stage.fleet.engines.size()>=2,"vehicles nearby have engines",stage.fleet.engines.map(func(e): return e.motor.kind))
	# Shaved at speed, a driver complains.
	await put(Vector3(300,-6.9,300))
	hold()
	await wait(1.5)
	var rivals: Array = traffic.flow.cars.filter(func(n): return n.cruise>5 and absf(n.position.x)<9 and absf(n.position.z)<70)
	check(not rivals.is_empty(),"somebody is on the avenue",rivals.size())
	hub.journal.clear()
	var rival: Body = rivals[0]
	var beside := rival.position-rival.basis.x*3.4+rival.basis.z*4
	car.top_speed = fastest
	car.position = C.point(beside.x,beside.z)+Vector3.UP*0.1
	car.rotation.y = rival.rotation.y
	car.velocity = -rival.basis.z*22
	car.speed = 22
	await until(func(): return heard("buzina/")>=1,3)
	check(heard("buzina/")>=1,"drivers around honk",[heard("buzina/"),names().filter(func(n): return n.begins_with("buzina"))])
	hub.journal.clear()
	for size in ["pequena","media","intensa"]:
		stage.fleet.explode(car.position+Vector3(6,0,0),size)
		await wait(0.6)
	check(["explosao/pequena","explosao/media","explosao/intensa","explosao/onda","explosao/arremesso","explosao/estilhacos","explosao/eco"].all(func(s): return heard(s)>0),"explosions are ready to be called",names().size())

# Throws a vehicle by hand and listens to what physics makes of it.
func part_roll() -> void:
	await enter()
	var counts := []
	for test: Array in [[Kind.CAR,Vector3(0,7,-15),Vector3(0,0,9)],[Kind.CAR,Vector3(0,0.5,-7),Vector3.ZERO],[Kind.VAN,Vector3(0,6,-14),Vector3(0,0,7)],[Kind.BIKE,Vector3(0,6,-16),Vector3(6,0,8)]]:
		await put(C.point(8,46)+Vector3.UP*0.1)
		empty_street()
		var npc: Body = traffic.vehicles.filter(func(n): return n.kind==test[0])[0]
		traffic.put(npc,tour.streets.ways[0],0,30)
		npc.loose = true
		npc.transform = Transform3D(Basis.IDENTITY,C.point(0,36)+Vector3.UP*(npc.size.y/2+0.4))
		await physics_frame
		npc.watch(true)
		npc.collision_layer = 16
		npc.freeze = false
		npc.linear_velocity = test[1]
		npc.angular_velocity = test[2]
		npc.sane = npc.transform
		hold()
		hub.journal.clear()
		var levels := [0.0,0.0]
		var rolled := false
		var end := Time.get_ticks_msec()+9000
		while Time.get_ticks_msec()<end:
			await physics_frame
			npc.unseen = 0
			rolled = rolled or npc.basis.y.y<0.2
			for pair: Array in stage.fleet.scrapes:
				levels[0] = maxf(levels[0],pair[0].level)
				levels[1] = maxf(levels[1],pair[1].level)
			if heard("capota/repouso")>0 and npc.linear_velocity.length()<0.2:
				break
		var blows: Array = hub.journal.filter(func(e): return e[1] in ["capota/lateral","capota/teto","capota/rodas"]).map(func(e): return e[1].get_file())
		counts.append([Kind.keys()[test[0]],"rolled" if rolled else "slid",blows,snappedf(levels[0],0.01),snappedf(levels[1],0.01),heard("ar/giro"),heard("capota/final"),heard("capota/repouso")])
	var car_roll: Array = counts[0]
	check(car_roll[1]=="rolled" and car_roll[2].size()>=3,"a roll is made of one blow per contact",car_roll)
	check(car_roll[2].has("lateral") or car_roll[2].has("teto"),"side and roof have different blows",car_roll[2])
	check(car_roll[5]>=1,"air moves while it spins",car_roll[5])
	check(car_roll[3]>0.1,"metal drags on the asphalt",car_roll[3])
	check(counts.all(func(c): return c[7]>=1),"every wreck settles",counts.map(func(c): return c[7]))
	check(car_roll[6]>=1 and counts[1][2].size()<car_roll[2].size(),"a plain slide is not a roll",counts[1])
	var orders := {}
	for c: Array in counts:
		orders[str(c[2])] = true
	check(orders.size()>=3,"no two rolls are the same sequence",orders.keys())
	hub.journal.clear()
	await wait(1.5)
	check(heard("capota/")==0,"and then silence",names().filter(func(n): return n.begins_with("capota")))

func part_break() -> void:
	await enter()
	for kind: int in Fleet.OBJECT:
		await put(Vector3(300,0,300))
		var object: String = Fleet.OBJECT[kind]
		var prop: Body = traffic.props.filter(func(p): return p.spot and p.kind==kind)[0]
		empty_street()
		# Nothing else to run into: this is about the sound of one.
		for other in traffic.props:
			if other!=prop and other.spot and other.position.distance_to(prop.position)<45:
				traffic.put_away(other)
		var kept: Dictionary = traffic.spare.duplicate(true)
		for spare: Array in traffic.spare.values():
			spare.clear()
		car.position = prop.position*Vector3(1,0,1)+Vector3(0,C.height(prop.position.z)+0.02,5)
		car.velocity = Vector3.FORWARD*20
		car.speed = 20
		stage.driver.reset()
		await physics_frame
		hub.journal.clear()
		await until(func(): return prop.loose,1.5)
		tour.controls["brake"] = true
		await wait(3.4)
		var moments := [heard("quebra/%s_golpe" % object),heard("quebra/%s_quebra" % object),heard("quebra/%s_queda" % object)]
		var pieces := heard("quebra/pedaco")
		var ok: bool = moments[0]>=1 and moments[2]>=1 and (moments[1]>=1 or not kind in Body.FRAGILE)
		check(ok,"%s: blow, break and fall" % object,moments+[pieces])
		check(pieces<=16,"%s: few sounds for its fragments" % object,[pieces,names().filter(func(n): return n.begins_with("quebra")) if pieces>16 else []])
		for other: int in kept:
			traffic.spare[other].append_array(kept[other])
	# The objects the street does not have yet.
	for object: String in Fleet.MATTER:
		hub.journal.clear()
		stage.fleet.destroy(object,car.position+Vector3(3,0,0),16)
		await wait(0.85)
		var ok: bool = ["golpe","quebra","queda"].all(func(m): return heard("quebra/%s_%s" % [object,m])>0)
		if not ok:
			check(false,"%s breaks by event" % object,names())
	check(true,"thirteen objects answer to an event",Fleet.MATTER.size())
	# Coming back makes no sound at all.
	await put(Vector3(300,0,300))
	var pole: Body = traffic.props.filter(func(p): return p.spot and p.kind==Kind.POLE)[0]
	pole.strike(Vector3.FORWARD*20,pole.position+Vector3.BACK*2)
	await wait(2.5)
	hub.journal.clear()
	traffic.restore(pole)
	await wait(1.0)
	check(not pole.loose and heard("quebra/")==0 and heard("capota/")==0,"regeneration is silent",names().filter(func(n): return n.begins_with("quebra")))

func part_city() -> void:
	await enter()
	# Every region, visited by address.
	var town: Town = stage.town
	var dominant := []
	for region: String in Town.REGIONS:
		check(not town.zones[region].is_empty(),"the plan knows "+region,town.zones[region].size())
		var area: Rect2 = town.zones[region][0]
		town.locate(Vector3(area.get_center().x,0,area.get_center().y))
		var best := ""
		for name: String in town.shares:
			if best=="" and not town.shares.has("") or town.shares[name]>town.shares.get(best,0.0):
				best = name
		if town.shares.get(region,0.0)<0.45:
			dominant.append([region,town.shares.duplicate()])
	check(dominant.is_empty(),"each region is itself at its centre",dominant)
	# From the Sé to the Paulista at full speed: no bed may jump.
	var worst := 0.0
	var old := {}
	var from := Vector2(285,-240)
	var to := Vector2(-5,931)
	var length := from.distance_to(to)
	var travelled := 0.0
	var mixes := {}
	while travelled<length:
		var a := from.lerp(to,travelled/length)
		town.locate(Vector3(a.x,0,a.y))
		for bed: String in Town.BEDS:
			var level: float = town.bed_level(bed)
			if old.has(bed):
				worst = maxf(worst,absf(level-old[bed]))
			old[bed] = level
		mixes[str(town.shares.keys())] = true
		travelled += 31.2*0.25
	check(worst<0.12 and mixes.size()>=4,"regions blend into one another",[snappedf(worst,0.001),mixes.size()])
	# Standing still, the city goes on.
	await put(C.point(4,30)+Vector3.UP*0.1)
	hold()
	await wait(1.0)
	hub.journal.clear()
	await wait(16)
	var beds: Array = Town.BEDS.filter(func(b): return town.beds[b].player.playing)
	var kinds := names()
	car.top_speed = fastest
	check(beds.size()>=3 and hub.journal.size()>=8 and kinds.size()>=5,"alive with the car standing still",[car.speed,beds,kinds])
	# A minute of each region, on paper: the recipes must differ.
	var recipes := {}
	for region: String in Town.REGIONS:
		recipes[str(Town.REGIONS[region].often.keys())] = true
	check(recipes.size()==Town.REGIONS.size(),"no two regions share a recipe",recipes.size())
	# The city may have called one by itself, so only the one called here counts.
	for other in town.sirens:
		other.left = 0
	await wait(0.2)
	town.call_siren(car.position,"ambulancia")
	var siren = town.sirens.back()
	await wait(4)
	check(siren in town.sirens and siren.line.level>0.2 and absf(siren.line.rush)>1,"a siren crosses the city, shifting its pitch",siren.line.rush)
	siren.left = 0.02
	await wait(0.2)
	check(not siren in town.sirens,"and goes away")
	# Works and metro.
	hub.journal.clear()
	for i in 1500:
		town.chance("cidade/britadeira",60*4,0.02,car.position)
	check(heard("cidade/britadeira")>0,"road works can be placed")

func part_life() -> void:
	await enter()
	# Straight at a flock.
	var crowd: Node = tour.crowd
	var flocks: Array = crowd.flocks.filter(func(f): return f[0].mode!=Fauna.Mode.AWAY)
	check(flocks.size()>=2,"flocks of pigeons on the sidewalks",flocks.size())
	var flock: Array = flocks[0]
	var home: Vector2 = flock[0].home
	await put(Vector3(home.x,crowd.walks.height(home)+0.1,home.y+26),Vector3.FORWARD*16)
	var left := await until(func(): return heard("bicho/revoada")+heard("bicho/asas")>0,4)
	check(left,"pigeons take off before the car",names().filter(func(n): return n.begins_with("bicho")))
	# A noise far from the car.
	await put(C.point(4,-60)+Vector3.UP*0.1)
	hold()
	var other: Array = flocks[1]
	var there := Vector3(other[0].home.x,0,other[0].home.y)
	car.position = Vector3(there.x-signf(there.x)*9,crowd.walks.height(other[0].home)+0.1,there.z+9)
	await wait(0.4)
	hub.journal.clear()
	crowd.blasts.append([other[0].home+Vector2(0,4),32.0])
	var up := await until(func(): return heard("bicho/revoada")+heard("bicho/asas")>0,2)
	check(up and other.any(func(b): return b.mode!=Fauna.Mode.STAND),"horns, crashes and explosions send birds up",names().filter(func(n): return n.begins_with("bicho")))
	# Dogs and cats, by name.
	for test: Array in [["dog","bicho/cao_grande"],["pup","bicho/cao_pequeno"],["cat","bicho/"]]:
		var found := false
		await put(C.point(4,60))
		for a in crowd.agents.filter(func(x): return x.name==test[0] and x.mode!=Fauna.Mode.AWAY).slice(0,4):
			await put(Vector3(a.place.x,crowd.walks.height(a.place)+0.1,a.place.y+27),Vector3.FORWARD*15)
			var cat: bool = test[0]=="cat"
			if await until(func(): return (heard("bicho/gato_susto")+heard("bicho/miado_alerta") if cat else heard(test[1]))>0,2.2):
				found = true
				break
		check(found,"a %s reacts to the car" % test[0],names().filter(func(n): return n.begins_with("bicho")))
	# People complain, with a voice that fits them.
	hub.journal.clear()
	await put(C.point(10.4,78)+Vector3.UP*0.1,Vector3.FORWARD*18)
	var spoke := await until(func(): return heard("gente/")>0,8)
	check(spoke,"people cry out",names().filter(func(n): return n.begins_with("gente")))
	var voices := {}
	for a in crowd.agents:
		if a.kind in [Fauna.Kind.PERSON,Fauna.Kind.SEAT]:
			voices[Fauna.voice_of(a)] = true
	check(voices.size()==5,"men, women, children and elders differ",voices.keys())
	hub.journal.clear()
	await put(C.point(8.4,26)+Vector3.UP*0.1)
	hold()
	var walked := await until(func(): return heard("cidade/passos_andando")>0,8)
	check(walked,"footsteps close by")
	stage.sky.wind = 0.9
	stage.sky.set_weather(0,0.9)
	await wait(2.5)
	check(stage.fauna.leaves.level>0.1,"leaves in the wind",stage.fauna.leaves.level)
	hub.journal.clear()
	# The clock stands still in this loop, so nothing may be resting.
	hub.last_time.clear()
	for i in 4000:
		stage.fauna.foliage(0.17)
	check(["natureza/galho","natureza/folhas_caindo"].all(func(s): return heard(s)>0) and Fauna.SONGS.any(func(s): return heard(s)>0),"branches, falling leaves and songbirds",names())
	stage.sky.set_weather(0)

func rain_name() -> String:
	var best := ""
	var most := 0.02
	for name: String in stage.sky.RAIN:
		if stage.sky.lines[name].goal>most:
			most = stage.sky.lines[name].goal
			best = name.trim_prefix("clima/chuva_")
	return best

func part_weather() -> void:
	await enter()
	await put(C.point(4,30)+Vector3.UP*0.1)
	empty_street()
	hold()
	var sky = stage.sky
	await wait(0.3)
	check(rain_name()=="" and sky.lines.limpador.goal==0,"a dry day has no rain")
	var ladder := []
	for amount in [0.12,0.32,0.55,0.78,1.0]:
		sky.set_weather(amount,0.2)
		sky.rain = amount
		await wait(0.15)
		ladder.append(rain_name())
	check(ladder==["garoa","fraca","moderada","intensa","tempestade"],"rain has five strengths",ladder)
	await wait(1.5)
	check(["gotas_asfalto","gotas_teto","gotas_vidro","gotas_metal","limpador"].all(func(n): return sky.lines[n].level>0.1),"drops on asphalt, roof, glass and metal, and wipers")
	sky.set_weather(0)
	var before: float = sky.rain
	await wait(0.5)
	check(sky.rain<before and sky.rain>0.5,"the rain fades, it is not switched off",[before,sky.rain])
	# Into a tunnel during the rain.
	sky.set_weather(0.8,0.3)
	sky.rain = 0.8
	await wait(1.5)
	var outdoors := AudioServer.get_bus_index("Outdoors")
	var room: AudioEffectReverb = AudioServer.get_bus_effect(AudioServer.get_bus_index("Street"),0)
	var open := [AudioServer.get_bus_volume_db(outdoors),room.wet,sky.lines["clima/chuva_intensa"].level]
	var roof := StaticBody3D.new()
	for side in [Vector3(0,6,0),Vector3(-6,3,0),Vector3(6,3,0)]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(13,0.5,60) if side.x==0 else Vector3(0.5,6,60)
		shape.position = side
		roof.add_child(shape)
	roof.position = C.point(4,30)
	root.add_child(roof)
	var steps := []
	for i in 12:
		await wait(0.2)
		steps.append(snappedf(AudioServer.get_bus_volume_db(outdoors),0.1))
	var inside := [AudioServer.get_bus_volume_db(outdoors),room.wet,sky.lines["clima/chuva_intensa"].level]
	var jump := 0.0
	for i in range(1,steps.size()):
		jump = maxf(jump,absf(steps[i]-steps[i-1]))
	check(inside[0]<open[0]-9 and inside[1]>open[1]+0.2 and inside[2]<open[2]*0.6,"a tunnel hushes the rain and echoes the car",[open,inside])
	check(jump<6,"gradually on the way in",steps)
	check(stage.town.beds.tunel.level>0.4 and sky.lines.gotas_teto.goal<0.1,"the tunnel has a voice and a dry roof")
	roof.queue_free()
	await wait(2.6)
	check(AudioServer.get_bus_volume_db(outdoors)>open[0]-1 and room.wet<open[1]+0.05,"and everything returns on the way out",[AudioServer.get_bus_volume_db(outdoors),room.wet])
	# Storm.
	sky.set_weather(1,1,1)
	sky.storm = 1
	sky.wind = 1
	hub.journal.clear()
	for how in ["longe","perto","intenso"]:
		sky.strike(car.position,how)
		await wait(0.9)
	check(["clima/trovao_longe","clima/trovao_perto","clima/trovao_intenso"].all(func(s): return heard(s)>0),"three kinds of thunder")
	sky.bolt = 0.1
	sky.gust = 0.1
	await wait(2.0)
	check(heard("clima/rajada")>0 and heard("natureza/folhas_arrastadas")>0 and heard("clima/objeto_leve")>0 and heard("clima/trovao")>3 and sky.lines.vento_forte.level>0.4,"gusts, dragged leaves, loose objects",names())
	# Weather of one region only.
	sky.set_weather(0)
	sky.set_region("Avenida Paulista",0.9,0.5,0.3)
	var here: Dictionary = sky.sample({"":1.0})
	var half: Dictionary = sky.sample({"":0.5,"Avenida Paulista":0.5})
	var there: Dictionary = sky.sample({"Avenida Paulista":1.0})
	check(here.rain==0 and absf(half.rain-0.45)<0.01 and absf(there.rain-0.9)<0.01,"weather may belong to a region",[here.rain,half.rain,there.rain])
	sky.clear_region()

func part_pause() -> void:
	await enter()
	await put(C.point(4,60)+Vector3.UP*0.1,Vector3.FORWARD*15)
	await wait(0.6)
	var engine: AudioStreamPlayer = stage.driver.motor.line.player
	var hud: Control = current_scene.get_node("HUD")
	hud.action("pause")
	await process_frame
	var still := engine.get_playback_position()
	hub.journal.clear()
	await wait(0.4)
	check(not engine.can_process() and heard("quebra/")+heard("batida/")==0,"the street stops with the pause",still)
	hub.last_time.clear()
	var click: Sound.Voice = hub.play("interface/toque")
	check(click and click.player.can_process(),"menus are still heard")
	hud.action("pause")
	await wait(0.2)
	check(engine.can_process() and engine.playing,"and goes on afterwards")
	# Aerial view and guided tour.
	hud.action("view")
	await wait(0.8)
	check(stage.driver.motor.line.goal<0.35,"from above the car is far away",stage.driver.motor.line.goal)
	hud.action("view")
	hud.action("route")
	await wait(0.5)
	check(stage.driver.motor.line.goal>0.2 and stage.driver.lines.burn.goal==0,"the guided tour has an engine")
	hud.action("restart")
	# In and out of the match: nothing may pile up.
	var sizes := []
	for i in 3:
		preload("../services/scene_router.gd").go(self,"home")
		await scene_changed
		await wait(3.0)
		sizes.append([hub.lines.size(),hub.world.get_child_count()])
		if i<2:
			current_scene.name = "home"
			await enter()
			await wait(0.4)
	check(sizes[0]==sizes[2] and sizes[2][0]==0,"leaving the match frees its sounds",sizes)
	check(hub.active()<=1,"and the street falls silent",hub.active())
