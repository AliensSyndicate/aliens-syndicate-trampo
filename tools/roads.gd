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
const Masses = preload("masses.gd")
const Gardens = preload("../world/roads/gardens.gd")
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
	var volumes := Volumes.new(paving)
	volumes.build()
	for p in volumes.problems.slice(0,30):
		print("  ERRO ",p)
	if not volumes.problems.is_empty():
		return false
	var hard := 0
	for cell: Vector2i in volumes.shell:
		hard += volumes.shell[cell].size()/3
	var fronts := volumes.fronts
	var seen: Array[int] = []
	for pieces: Dictionary in [fronts.near,fronts.details,fronts.far]:
		seen.append(pieces.values().reduce(func(sum,p): return sum+p[0].size()/3,0))
	say("prédios: %d, com %d triângulos de perto, %d nos detalhes, %d de longe e %d na colisão" % [volumes.count,seen[0],seen[1],seen[2],hard])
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
	var masses := Masses.new()
	for x in Plan.COUNT:
		for z in Plan.COUNT:
			var cell := Vector2i(x,z)
			var s := Sector.new()
			s.roads = Paving.mesh(roads[cell],paint)
			s.ground = ConcavePolygonShape3D.new()
			s.ground.set_faces(paving.solid(roads[cell][0]))
			if fronts.near.has(cell):
				s.volumes = Paving.mesh(fronts.near[cell],paint)
				s.walls = ConcavePolygonShape3D.new()
				s.walls.set_faces(volumes.shell[cell])
			if fronts.details.has(cell):
				s.details = Paving.mesh(fronts.details[cell],paint)
			masses.meshes.append(Paving.mesh(fronts.far[cell],paint) if fronts.far.has(cell) else null)
			error = maxi(error,ResourceSaver.save(s,Sector.file(cell),ResourceSaver.FLAG_COMPRESS))
	error = maxi(error,ResourceSaver.save(masses,Masses.HERE,ResourceSaver.FLAG_COMPRESS))
	# The ground beyond the city, and as a second surface the buildings on it.
	var skyline := [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
	for piece: Array in volumes.skyline.values():
		for k in 4:
			skyline[k].append_array(piece[k])
	var horizon := Paving.mesh(volumes.horizon,paint)
	horizon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,Paving.mesh(skyline,paint).surface_get_arrays(0))
	error = maxi(error,ResourceSaver.save(horizon,"res://world/roads/horizon.res",ResourceSaver.FLAG_COMPRESS))
	error = maxi(error,Gardens.new(net.tables().get("PARKS",[])).picture().save_png(Gardens.HERE))
	say("arquivos: %s" % error_string(error))
	return error==OK
