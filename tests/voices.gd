class_name TestVoices
extends SceneTree
# Run with tests/phone.sh voices. Real time matters: the mixer keeps its own clock.
const Agent = preload("../world/crowd/agent.gd")
const Fauna = preload("../audio/fauna.gd")
const Catalog = preload("../audio/catalog.gd")
const Sound = preload("../audio/sound.gd")
const COUNTS := {"people":14,"elder":5,"child":4,"seat":4,"hail":3,"order":3,"hungry":3,"thanks":4}
const JOBS := ["hail","order","hungry","thanks"]
const CUSTOMERS := ["clerk","cook","grandpa","grandma"]
const CAST := {"people":["clerk","director"],"elder":["grandma","grandpa"],"seat":["wheels"]}
var failed := false
var tour: Node3D
var hub: Node
var shouts: Control

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	hub = Sound.wake(self)
	while not hub.ready_all:
		await process_frame
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	tour = current_scene.get_node("Tour")
	shouts = current_scene.get_node("HUD").shouts
	# Keep the car in place and isolate speech from incidental reactions.
	tour.set_physics_process(false)
	tour.stage.set_physics_process(false)
	hub.journaling = true
	bank()
	if not failed:
		await interactions()
	print("DONE voices ","FAIL" if failed else "PASS")
	quit(int(failed))

func speaker(who: String) -> Agent:
	var a := Agent.new()
	a.name = who
	if who=="wheels":
		a.kind = Agent.Kind.SEAT
	a.place = Vector2(tour.car.position.x+2,tour.car.position.z-4)
	return a

func bank() -> void:
	var issues := []
	var keys := {}
	var longest := 0.0
	for group: String in COUNTS:
		for locale in ["pt-BR","en","es"]:
			var lines: Array = shouts.lang.messages[locale].get("shouts_"+group,[])
			if lines.size()!=COUNTS[group] or lines.any(func(s): return str(s).strip_edges().is_empty()):
				issues.append([locale,group])
		if group=="child":
			for cry: String in Fauna.CRIES:
				if not hub.has("gente/crianca_"+cry):
					issues.append(cry)
			continue
		var cast: Array = CUSTOMERS if group in JOBS else CAST[group]
		for who: String in cast:
			var a := speaker(who)
			for index in COUNTS[group]:
				var key := Fauna.speech_key(a,group,index)
				var expected := "gente/fala_%s%s_%s_l%02d" % ["job_" if group in JOBS else "",Fauna.voice_of(a),group,index]
				var bus := &"Passengers" if group in JOBS else &"Pedestrians"
				if key!=expected or Catalog.rule(key).bus!=bus or AudioServer.get_bus_index(bus)<0:
					issues.append([key,expected,bus])
				keys[key] = true
				# One localized index must resolve to exactly one take.
				if hub.takes.get(key,[])!=[Catalog.FOLDER+key+".wav"]:
					issues.append(key)
					continue
				var stream := hub.streams[key][0] as AudioStreamWAV
				if not stream or stream.loop_mode!=AudioStreamWAV.LOOP_DISABLED or stream.get_length()<0.2:
					issues.append(key)
					continue
				longest = maxf(longest,stream.get_length())
	check(keys.size()==94 and issues.is_empty(),"40 lines in three locales, 94 adult recordings and child reactions",[keys.size(),longest,issues.slice(0,6)])

func interactions() -> void:
	var calls := []
	for who in ["clerk","director","grandpa","grandma"]:
		calls.append([who,"hail"])
	calls.append_array([["cook","order"],["clerk","hungry"],["grandpa","thanks"],
		["director","people"],["grandma","elder"],["boy","child"],["girl","child"],["wheels","seat"]])
	var hails := []
	for pair in calls:
		var a := speaker(pair[0])
		var group: String = pair[1]
		hub.journal.clear()
		tour.crowd.shouted.emit(a,group)
		await process_frame
		await process_frame
		var label: Label = shouts.balloons[0]
		var index: int = shouts.lang.lines("shouts_"+group).find(label.text)
		check(index>=0 and label.get_meta("left")>0 and label.get_meta("agent")==a,"localized balloon",[group,a.name,label.text])
		if index<0:
			return
		if group=="child":
			var cries: Array = hub.journal.filter(func(e): return e[1].begins_with("gente/"))
			check(cries.size()==1 and cries[0][1].begins_with("gente/crianca_"),"child uses a wordless reaction",cries)
			await create_timer(3.0).timeout
			continue
		var key := Fauna.speech_key(a,group,index)
		var active: Array = hub.emitters.filter(func(v): return v.busy() and v.sound==key)
		check(active.size()==1,"voice matches balloon",key)
		if active.size()!=1:
			return
		var player: AudioStreamPlayer3D = active[0].player
		check(player.bus==Catalog.rule(key).bus and player.stream==hub.streams[key][0],"correct bus and clip",key)
		if group=="hail":
			hails.append(index)
		# A second passer-by calls out while the first sentence is still audible.
		tour.crowd.shouted.emit(speaker("clerk"),"people")
		var deadline := Time.get_ticks_msec()+6000
		var late := false
		while (player.playing or label.get_meta("left")>0 or shouts.rest>0) and Time.get_ticks_msec()<deadline:
			await process_frame
			if not late and player.playing and player.get_playback_position()>1.15:
				late = true
				tour.crowd.shouted.emit(speaker("director"),"people")
		var heard: Array = hub.journal.filter(func(e): return e[1].begins_with("gente/"))
		check(heard.size()==1 and heard[0][1]==key and not player.playing,"one utterance, no duplicate cry or overlap",heard)
	var first := hails.slice(0,3)
	first.sort()
	check(first==[0,1,2] and hails[2]!=hails[3],"no repetition within or across a shuffle",hails)
