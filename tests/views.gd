class_name TestViews
extends SceneTree
# Pictures of the road network, taken by the phone itself: the plan and the city
# from above, and the main connections, once from the air and once as the player
# sees them. tests/phone.sh views brings them to build/views.
const Network = preload("../world/roads/network.gd")
const Relief = preload("../world/roads/relief.gd")
const Streets = preload("../world/streets.gd")
const Kind = preload("../world/traffic_body.gd").Kind
const FOLDER := "user://views"
# name, street, structure, how far along it (0 to 1), backwards, seen from
# (metres to the right, up and back from there, without the provisional buildings).
const SPOTS := [
	["paulista","Avenida Paulista","solo",0.45,false,Vector3(-70,55,70)],
	["paulista_nove_de_julho","Túnel Nove de Julho","corte",0.9,true,Vector3(45,38,60)],
	["tunel_nove_de_julho_boca_norte","Túnel Nove de Julho","corte",0.05,false,Vector3(-30,30,55)],
	["tunel_nove_de_julho_dentro","Túnel Nove de Julho","tunel",0.5,false,Vector3.ZERO],
	["tunel_sao_joao_paulo_ii_boca","Túnel São João Paulo II","corte",0.1,false,Vector3(35,34,60)],
	["tunel_sao_joao_paulo_ii_dentro","Túnel São João Paulo II","tunel",0.5,false,Vector3.ZERO],
	["viaduto_do_cha","Viaduto do Chá","viaduto",0.3,false,Vector3(-70,40,50)],
	["viaduto_santa_ifigenia","Viaduto Santa Ifigênia","viaduto",0.3,false,Vector3(-70,45,55)],
	["viaduto_nove_de_julho","Viaduto Nove de Julho","viaduto",0.4,false,Vector3(70,45,55)],
	["ligacao_leste_oeste","Viaduto Júlio de Mesquita Filho","viaduto",0.5,false,Vector3(75,50,60)],
	["viaduto_jaceguai","Viaduto Jaceguai","viaduto",0.5,false,Vector3(-70,45,60)],
	["nove_de_julho","Avenida Nove de Julho","solo",0.5,false,Vector3(-60,55,70)],
	["ladeira_porto_geral","Ladeira Porto Geral","solo",0.1,false,Vector3(-40,35,50)],
	["ladeira_da_itapeva","Rua Itapeva","solo",0.62,true,Vector3(-32,14,30)],
	["periferico_norte","Rua Três Rios","solo",0.5,false,Vector3(-60,50,70)],
	["periferico_leste","Rua Bresser","solo",0.5,false,Vector3(-60,50,70)],
]
var failed := false
var game: Node
var tour: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	var began := Time.get_ticks_msec()
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	game = current_scene
	tour = game.get_node("Tour")
	var hud: Control = game.find_children("*","Control",true,false).filter(func(c): return "inspection" in c)[0]
	for i in 20:
		await process_frame
	print("[views] from nothing to a match in %.1f s" % ((Time.get_ticks_msec()-began)/1000.0))
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var cam: Camera3D = tour.get_node("Camera")
	# The whole city, then the same with the network on it, then the plan alone.
	hud.board.visible = false
	tour.aerial = true
	tour.map_size = 1500.0
	tour.map_focus = Vector2.ZERO
	tour.map_user_pan = true
	await shot("cidade_de_cima")
	hud.inspection.show_mode(hud.inspection.GRAPH)
	await shot("malha_sobre_a_cidade")
	hud.inspection.show_mode(hud.inspection.PLAN)
	await shot("planta")
	hud.inspection.show_mode(hud.inspection.KINDS)
	await shot("classificacao")
	hud.inspection.show_mode(hud.inspection.HEIGHTS)
	await shot("elevacoes")
	# What a junction has ready for its crossings and lights.
	hud.inspection.show_mode(hud.inspection.GRAPH)
	tour.map_size = 240.0
	tour.map_focus = Vector2(-541,422)
	await shot("cruzamento_pontos_de_referencia")
	hud.inspection.show_mode(hud.inspection.PLAN)
	for part: Array in [["planta_centro",Vector2(-300,9)],["planta_nove_de_julho",Vector2(-390,360)],["planta_paulista",Vector2(-220,560)]]:
		tour.map_size = 520.0
		tour.map_focus = part[1]
		await shot(part[0])
	hud.inspection.show_mode(hud.inspection.SOLID)
	tour.map_size = 220.0
	tour.map_focus = Vector2(-311,-6)
	await shot("colisao_viaduto_do_cha")
	hud.inspection.show_mode(hud.inspection.OFF)
	tour.aerial = false
	hud.board.visible = true
	var net: Network = tour.network
	for spot: Array in SPOTS:
		var line := PackedVector3Array()
		for e in net.edges:
			if e.name==spot[1] and e.structure==spot[2]:
				var piece: PackedVector3Array = e.path
				# A tunnel has a cut at each end: the first one named is meant, or the last.
				if not line.is_empty() and line[-1].distance_to(piece[0])>1:
					if not spot[4]:
						break
					line.clear()
				line.append_array(piece)
		check(line.size()>1,spot[0],spot[1])
		if line.size()<2:
			continue
		if spot[4]:
			line.reverse()
		var i := clampi(int(line.size()*spot[3]),0,line.size()-2)
		var ahead := (line[mini(i+3,line.size()-1)]-line[i]).normalized()
		var right := ahead.cross(Vector3.UP).normalized()
		tour.restart()
		tour.car.position = line[i]+right*2+Vector3.UP*0.4
		tour.car.rotation.y = atan2(-ahead.x,-ahead.z)
		tour.car.velocity = Vector3.ZERO
		tour.heading = tour.car.rotation.y
		for k in 25:
			await physics_frame
		await shot(spot[0]+"_na_rua")
		if spot[5]!=Vector3.ZERO:
			tour.set_physics_process(false)
			cam.far = 1500
			cam.position = line[i]+right*spot[5].x+Vector3.UP*spot[5].y-ahead*spot[5].z
			cam.look_at(line[i]+ahead*18)
			hud.visible = false
			volumes(false)
			await shot(spot[0]+"_do_alto")
			volumes(true)
			hud.visible = true
			tour.set_physics_process(true)
	await things(cam,hud)
	quit(int(failed))

# The things of the street that stand on the steepest places, from close by.
func things(cam: Camera3D,hud: Control) -> void:
	for kind: int in [Kind.CART,Kind.BARRICADE,Kind.CONE,Kind.TREE,Kind.POLE,Kind.BIN,Kind.CRATES,Kind.BENCH,Kind.SIGN,Kind.VASE,Kind.BOOTH,Kind.STALL]:
		var best: Streets.Spot = null
		var most := -1.0
		for s in tour.streets.spots:
			if s.kind!=kind:
				continue
			var slope := Vector2(Relief.height(s.at.x+1,s.at.y)-Relief.height(s.at.x-1,s.at.y),Relief.height(s.at.x,s.at.y+1)-Relief.height(s.at.x,s.at.y-1)).length()/2
			if slope>most:
				most = slope
				best = s
		tour.restart()
		await physics_frame
		var foot := Vector3(best.at.x,best.high,best.at.y)
		# Down the street, far enough not to be in the picture.
		var level := Vector3(-Relief.height(foot.x,foot.z+1)+Relief.height(foot.x,foot.z-1),0,Relief.height(foot.x+1,foot.z)-Relief.height(foot.x-1,foot.z)).normalized()
		# Not from inside of a ramp.
		var look := PhysicsRayQueryParameters3D.create(foot+Vector3.UP,foot-level*5+Vector3.UP*1.4,1)
		if not root.world_3d.direct_space_state.intersect_ray(look).is_empty():
			level = -level
		tour.car.position = foot+level*14+Vector3.UP
		for k in 25:
			await physics_frame
		tour.set_physics_process(false)
		cam.position = foot-level*4.5+Vector3.UP*1.3
		cam.look_at(foot+Vector3.UP*0.8)
		hud.visible = false
		await shot("objeto_"+(Kind.keys()[kind] as String).to_lower())
		print("[views] slope of %.0f%% under the %s" % [most*100,Kind.keys()[kind]])
		hud.visible = true
		tour.set_physics_process(true)

# The provisional buildings would stand in front of the streets.
func volumes(shown: bool) -> void:
	for cell: Node3D in game.get_node("Centro").sectors.values():
		for child in cell.get_children().filter(func(c): return c is MeshInstance3D).slice(1):
			child.visible = shown
	# The distant city is one piece with its buildings.
	for c in tour.stream.cells.values():
		c.far.visible = false
	if shown:
		tour.stream.adjust()

func shot(name: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(1520,roundi(1520.0*image.get_height()/image.get_width()),Image.INTERPOLATE_LANCZOS)
	check(image.save_png("%s/%s.png" % [FOLDER,name])==OK,"picture",name)
