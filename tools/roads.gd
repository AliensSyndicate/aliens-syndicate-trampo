extends SceneTree
# Makes the road network and everything that is built from it. Each stage is checked
# before the next one starts, and nothing is saved unless all of them pass.
# Usage: tools/godot --headless -s tools/roads.gd [-- --only-graph]
const Planner = preload("../world/roads/planner.gd")
const Network = preload("../world/roads/network.gd")
const Altimetry = preload("../world/roads/altimetry.gd")
const Paving = preload("../world/roads/paving.gd")
const Volumes = preload("../world/roads/volumes.gd")
const Validator = preload("../world/roads/validator.gd")
const Sector = preload("../world/roads/sector.gd")
const Relief = preload("../world/roads/relief.gd")
const Plan = preload("../world/city_plan.gd")
var began := Time.get_ticks_msec()

func _initialize() -> void:
	quit(0 if make() else 1)

func say(text: String) -> void:
	print("[%5.1f s] %s" % [(Time.get_ticks_msec()-began)/1000.0,text])

func approved(stage: String,check: Validator,problems: Array) -> bool:
	print(check.report())
	for p in problems.slice(0,30):
		print("  ERRO ",p)
	var bad := check.errors()+problems.size()
	say("%s: %s" % [stage,"APROVADO" if bad==0 else "REPROVADO, %d erros" % bad])
	return bad==0

func make() -> bool:
	# 1. The graph, on the plan.
	var planner := Planner.new()
	var net := planner.plan()
	var km := 0.0
	var names := {}
	for e in net.edges:
		km += Network.length(e)/1000
		names[e.name] = true
	say("grafo: %d nós, %d trechos, %d vias, %.1f km" % [net.nodes.size(),net.edges.size(),names.size(),km])
	var check := Validator.new()
	check.graph(net)
	if not approved("Grafo",check,planner.problems) or OS.get_cmdline_user_args().has("--only-graph"):
		return check.errors()==0
	# 2. Heights.
	Altimetry.new(net).solve()
	Planner.split(net)
	check = Validator.new()
	check.graph(net)
	check.heights(net)
	if not approved("Grafo com altitudes",check,[]):
		return false
	# 3. Geometry.
	net.blocks = []
	net.spaces = []
	net.describe()
	check.details(net)
	var paving := Paving.new(net)
	paving.build()
	check.reference_points(net)
	if not approved("Dados da malha",check,[]):
		return false
	say("pista: %s" % paving.stats)
	var shape := Validator.new()
	shape.surface(paving.flat,paving.edges(),paving.span())
	if not approved("Malha",shape,paving.problems):
		return false
	shape = Validator.new()
	shape.surface(paving.solid(paving.flat),paving.edges(),paving.span())
	if not approved("Malha de colisão",shape,[]):
		return false
	var roads := paving.pieces
	paving.pieces = {}
	var volumes := Volumes.new(paving)
	volumes.build()
	for p in volumes.problems.slice(0,30):
		print("  ERRO ",p)
	if not volumes.problems.is_empty():
		return false
	var hard := 0
	for cell: Vector2i in volumes.shell:
		hard += volumes.shell[cell].size()/3
	var seen := 0
	for cell: Vector2i in paving.pieces:
		seen += paving.pieces[cell][0].size()/3
	say("prédios provisórios: %d, com %d triângulos à vista e %d na colisão" % [volumes.count,seen,hard])
	# 4. Files.
	net.report = {"found":check.found,"graph":check.looked,"graph_errors":check.errors(),"streets":names.size(),"km":km,"stats":paving.stats,"volumes":volumes.count}
	net.stamp = hash([net.tables(),net.relief,volumes.count,paving.stats.triangles,net.blocks.map(func(b): return b.masses)])
	var error := ResourceSaver.save(net,Network.HERE,ResourceSaver.FLAG_COMPRESS)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.88
	error = maxi(error,ResourceSaver.save(paint,"res://world/roads/paint.res"))
	paint = load("res://world/roads/paint.res")
	DirAccess.make_dir_recursive_absolute("res://world/roads/sectors")
	for x in Plan.COUNT:
		for z in Plan.COUNT:
			var cell := Vector2i(x,z)
			var s := Sector.new()
			s.roads = Paving.mesh(roads[cell],paint)
			s.ground = ConcavePolygonShape3D.new()
			s.ground.set_faces(paving.solid(roads[cell][0]))
			if paving.pieces.has(cell):
				s.volumes = Paving.mesh(paving.pieces[cell],paint)
				s.walls = ConcavePolygonShape3D.new()
				s.walls.set_faces(volumes.shell[cell])
			error = maxi(error,ResourceSaver.save(s,Sector.file(cell),ResourceSaver.FLAG_COMPRESS))
	error = maxi(error,ResourceSaver.save(Paving.mesh(volumes.horizon,paint),"res://world/roads/horizon.res",ResourceSaver.FLAG_COMPRESS))
	say("arquivos: %s" % error_string(error))
	return error==OK
