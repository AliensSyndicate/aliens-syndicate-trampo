extends SceneTree
# Second step after art/vegetacao/src/build.py: makes the meshes of the vegetation and
# chooses where each thing that is not broken grows. Run it again after the map changes.
# Usage: tools/godot --headless -s tools/flora.gd
const Data = preload("../world/flora/flora_data.gd")
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")
const Gardens = preload("../world/roads/gardens.gd")
const Se = preload("../world/se/layout.gd")
const Grid = preload("../world/../net/grid.gd")
const Body = preload("../world/traffic_body.gd")
const SOURCE := "res://build/flora/models.json"
const TEX := "res://art/vegetacao/tex/"
# Metres between thick trees and share of the places that have a bush, by square.
const SQUARES := {"Praça da Sé":[17.0,0.3],"Praça da República":[15.0,0.55],"Vale do Anhangabaú":[24.0,0.22]}
const ELSEWHERE := [26.0,0.3]
# The square that is full of trees, all of them to be broken, and metres between them.
const PACKED := "Praça da República"
const CLOSE := 4.0
# Metres between two tall trees of the streets.
const APART := 42.0

var materials := {}
var random := RandomNumberGenerator.new()
var streets: Streets
var space: PhysicsDirectSpaceState3D
var taken := {}
var places := {}

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# `-- --replant` muda só os lugares e fica com as malhas que flora.res já tem.
	var replant := OS.get_cmdline_user_args().has("--replant")
	var models: Variant = {} if replant else JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if not models is Dictionary:
		push_error("Run art/vegetacao/src/build.py first.")
		quit(1)
		return
	var data := Data.new()
	if replant:
		var old: Data = load(Data.HERE)
		for part: String in ["thin","thick","small","far"]:
			data.set(part,old.get(part))
	else:
		meshes(models,data)
	var net: Network = load(Network.HERE)
	root.add_child(preload("../world/blockout.gd").new())
	for i in 3:
		await physics_frame
	space = root.world_3d.direct_space_state
	Soil.survey(root.world_3d,func(x,z): return Plan.point(x,z).y)
	streets = Streets.open(net)
	plant(net.tables().get("PARKS",[]),data)
	data.places = places
	var error := ResourceSaver.save(data,Data.HERE,ResourceSaver.FLAG_COMPRESS)
	for key: String in places:
		print(key," ",places[key].size()/5)
	print("grove ",data.grove.size()/5,", tall ",data.tall.size())
	print("flora.res ",error_string(error))
	quit(error)

# --- meshes -----------------------------------------------------------------

func paint(sheet: String) -> Material:
	if not materials.has(sheet):
		var m := ShaderMaterial.new()
		m.shader = load("res://world/flora/flora.gdshader")
		m.set_shader_parameter("picture",load(TEX+sheet+".png"))
		materials[sheet] = m
	return materials[sheet]

# Joins the lists of one or more pieces, each moved by its place.
func mesh_of(list: Array) -> ArrayMesh:
	var sheets := {}
	for piece: Array in list:
		var surfaces: Dictionary = piece[0]
		for sheet: String in surfaces:
			var s: Dictionary = surfaces[sheet]
			var to: Array = sheets.get_or_add(sheet,[PackedVector3Array(),PackedVector3Array(),PackedVector2Array(),PackedColorArray()])
			for i in s.v.size()/3:
				to[0].append(Vector3(s.v[i*3],s.v[i*3+1],s.v[i*3+2])+piece[1])
				to[1].append(Vector3(s.n[i*3],s.n[i*3+1],s.n[i*3+2]))
				to[2].append(Vector2(s.u[i*2],s.u[i*2+1]))
				to[3].append(Color(s.c[i*4],s.c[i*4+1],s.c[i*4+2],s.c[i*4+3]))
	var mesh := ArrayMesh.new()
	for sheet: String in sheets:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = sheets[sheet][0]
		arrays[Mesh.ARRAY_NORMAL] = sheets[sheet][1]
		arrays[Mesh.ARRAY_TEX_UV] = sheets[sheet][2]
		arrays[Mesh.ARRAY_COLOR] = sheets[sheet][3]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1,paint(sheet))
	return mesh

# Two crossed cards, showing one column of the picture of all the trees.
func cross(wide: float,tall: float,foot: float,column: int,columns: int,material: Material) -> ArrayMesh:
	# The picture of each tree is in the middle of its square column, standing on its floor.
	var side := maxf(wide,tall)
	var u0 := (column+0.5-wide/side/2)/columns
	var u1 := (column+0.5+wide/side/2)/columns
	var v0 := 0.0
	var v1 := tall/side
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	for along: Vector3 in [Vector3.RIGHT,Vector3.BACK]:
		var quad := [[-0.5,1.0,u0,v0],[0.5,1.0,u1,v0],[0.5,0.0,u1,v1],[-0.5,0.0,u0,v1]]
		for k: int in [0,1,2,0,2,3]:
			var q: Array = quad[k]
			points.append(along*wide*q[0]+Vector3.UP*(foot+tall*q[1]))
			normals.append(Vector3(0,0.8,0.6))
			uv.append(Vector2(q[2],q[3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	return mesh

func meshes(models: Dictionary,data: Data) -> void:
	var columns := int(models.columns)
	var card := ShaderMaterial.new()
	card.shader = load("res://world/flora/card.gdshader")
	card.set_shader_parameter("picture",load(TEX+"cards.png"))
	var lift := Vector3.DOWN*Body.SIZES[Body.Kind.TREE].y/2
	for i in models.thin.size():
		var model: Dictionary = models.thin[i]
		var parts := []
		var whole := []
		for part: Dictionary in model.parts:
			var center := Vector3(part.center[0],part.center[1],part.center[2])
			var size := Vector3(part.size[0],part.size[1],part.size[2])
			whole.append([part.surfaces,center+lift])
			# Leaves at the edges of a crown do not hold anything up: a smaller box.
			parts.append({mesh=mesh_of([[part.surfaces,Vector3.ZERO]]),center=center+lift,size=size*Vector3(0.7,0.9,0.7)})
		data.thin.append({whole=mesh_of(whole),parts=parts,card=cross(model.wide,model.height,lift.y,i,columns,card)})
		if i==0:
			data.far = data.thin[0].card
	for i in models.thick.size():
		var model: Dictionary = models.thick[i]
		var surfaces: Array = model.parts.map(func(p): return [p.surfaces,Vector3(p.center[0],p.center[1],p.center[2])])
		data.thick.append({mesh=mesh_of(surfaces),card=cross(model.wide,model.height,0.0,models.thin.size()+i,columns,card),radius=model.radius,height=model.height})
	for key: String in models.small:
		data.small[key] = mesh_of([[models.small[key].surfaces,Vector3.ZERO]])

# --- where they grow --------------------------------------------------------

func put(key: String,q: Vector2,height: float,scale: float) -> void:
	var list: PackedFloat32Array = places.get_or_add(key,PackedFloat32Array())
	list.append_array([q.x,height,q.y,random.randf()*TAU,scale])
	places[key] = list

func far_from_things(q: Vector2,radius: float) -> bool:
	for s in streets.spots_near(q,radius):
		if s.at.distance_to(q)<radius:
			return false
	return true

# Nothing overhead: a viaduct, a tunnel or a wall.
func open_sky(q: Vector2,radius: float,tall: float) -> bool:
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var ground := Soil.height(q)
	for off: Vector2 in [Vector2.ZERO,Vector2(radius,0),Vector2(-radius,0),Vector2(0,radius),Vector2(0,-radius)]:
		ray.from = Vector3(q.x+off.x,ground+tall,q.y+off.y)
		ray.to = Vector3(q.x+off.x,ground+0.5,q.y+off.y)
		if not space.intersect_ray(ray).is_empty():
			return false
	return true

func starts_here(p: Vector2) -> bool:
	return range(Grid.PLACES).any(func(k):
		var from: Vector3 = Grid.place(k).affine_inverse()*Vector3(p.x,0,p.y)
		return absf(from.x)<4 and from.z<6 and from.z> -16)

func allowed(q: Vector2) -> bool:
	if Plan.DRAWN.any(func(r): return r.has_point(q)):
		return false
	return streets.kerb(q)>=4.4 and Soil.firm(q) and not starts_here(q)

func scattered(box: Rect2,step: float) -> Array:
	var out := []
	for x in ceili(box.size.x/step):
		for y in ceili(box.size.y/step):
			out.append(box.position+Vector2(x+0.5+random.randf_range(-0.35,0.35),y+0.5+random.randf_range(-0.35,0.35))*step)
	return out

func title_of(line: PackedVector2Array) -> String:
	for p: Array in Plan.PLACES:
		if p[1]=="park" and Geometry2D.is_point_in_polygon(Vector2(p[2],p[3]),line):
			return p[0]
	return "Praça"

func plant(lines: Array,data: Data) -> void:
	random.seed = 7
	var gardens := Gardens.new(lines)
	var trunks: Array[Vector2] = []
	var count := 0
	for park in gardens.parks:
		if park.se or park.custom:
			continue
		var title := title_of(park.line)
		var rule: Array = SQUARES.get(title,ELSEWHERE)
		var before := trunks.size()
		var thick := title!=PACKED
		if not thick:
			grove(park,gardens,data,trunks)
		for q: Vector2 in scattered(park.box,rule[0]*0.5) if thick else []:
			if trunks.any(func(t): return t.distance_to(q)<rule[0]*0.75):
				continue
			if not Geometry2D.is_point_in_polygon(q,park.line) or gardens.bed(q,park)<1.6 or not allowed(q):
				continue
			if not far_from_things(q,3.5) or not open_sky(q,4.0,12.0):
				continue
			trunks.append(q)
			count += 1
			var kind := count%data.thick.size()
			put("thick%d" % kind,q,Soil.height(q)-0.05,random.randf_range(0.82,1.05))
		var inside := func(q: Vector2,deep: float) -> bool:
			return Geometry2D.is_point_in_polygon(q,park.line) and gardens.bed(q,park)>=deep and allowed(q) and trunks.all(func(t): return t.distance_to(q)>1.2)
		for q: Vector2 in scattered(park.box,5.0):
			if random.randf()<rule[1] and inside.call(q,0.9) and far_from_things(q,1.8):
				put("bloom" if random.randf()<0.25 else "bush",q,Soil.height(q)-0.08,random.randf_range(0.7,1.15))
		for q: Vector2 in scattered(park.box,3.2):
			# Flowers grow along the edges of the beds, by the paths.
			if random.randf()<0.3 and inside.call(q,0.35) and gardens.bed(q,park)<1.4:
				put("flower",q,Soil.height(q),random.randf_range(0.8,1.2))
		for q: Vector2 in scattered(park.box,2.3):
			if random.randf()<0.3 and inside.call(q,0.2):
				put("grass",q,Soil.height(q),random.randf_range(0.7,1.3))
		print(title,": ",trunks.size()-before," thick trees")
	open_squares(gardens,data,trunks,count)
	tall_trees(gardens,data)
	beds_of_the_streets(gardens)
	data.spots = streets.spots.size()

# Squares that are not blocks of the map have no beds painted on the ground, and people
# walk all over them: trunks keep off the lines where they walk, and the rest grows in
# clumps.
func open_squares(gardens: Gardens,data: Data,trunks: Array[Vector2],count: int) -> void:
	for p: Array in Plan.PLACES:
		if p[0]=="Mirante do MASP" or not (p[1]=="park" or p[0]=="Parque Trianon") or gardens.around(Vector2(p[2],p[3])):
			continue
		var half := Vector2(p[4],p[5])/2+Vector2.ONE*12
		var box := Rect2(Vector2(p[2],p[3])-half,half*2)
		var walks := []
		for g in streets.grounds:
			if g.title==p[0]:
				for i in range(0,g.links.size(),2):
					walks.append([g.nodes[g.links[i]],g.nodes[g.links[i+1]]])
		var off_walks := func(q: Vector2,by: float) -> bool:
			return walks.all(func(w): return Geometry2D.get_closest_point_to_segment(q,w[0],w[1]).distance_to(q)>=by)
		var before := trunks.size()
		if p[0]=="Vale do Anhangabaú":
			count = lawns(Vector2(p[2],p[3]),Vector2(p[4],p[5]),data,trunks,count,walks)
		for q: Vector2 in scattered(box,6.0):
			if trunks.any(func(t): return t.distance_to(q)<13) or not allowed(q) or not off_walks.call(q,1.1):
				continue
			if not far_from_things(q,3.5) or not open_sky(q,4.0,12.0):
				continue
			trunks.append(q)
			count += 1
			put("thick%d" % (count%data.thick.size()),q,Soil.height(q)-0.05,random.randf_range(0.75,0.95))
		var clumps := 0
		for middle: Vector2 in scattered(box,11.0):
			if not allowed(middle) or not off_walks.call(middle,1.2) or not far_from_things(middle,2.2) or not open_sky(middle,1.0,3.0):
				continue
			clumps += 1
			put("bloom" if clumps%3==0 else "bush",middle,Soil.height(middle)-0.08,random.randf_range(0.7,1.0))
			for i in 22:
				var q := middle+Vector2.from_angle(random.randf()*TAU)*random.randf_range(0.6,2.6)
				if allowed(q):
					put("flower" if i<4 else "grass",q,Soil.height(q),random.randf_range(0.7,1.2))
		print(p[0],": ",trunks.size()-before," thick trees, ",clumps," clumps")

# Beds of grass in two rows along the sides of a paved square, with the middle left
# free to drive through. They are only drawn: cars and people go over them.
func lawns(middle: Vector2,size: Vector2,data: Data,trunks: Array[Vector2],count: int,walks: Array) -> int:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0,1.0]:
		var along := -size.y/2
		while along<=size.y/2:
			var at := middle+Vector2(side*size.x*0.34,along)
			along += 15.0
			if not allowed(at) or not far_from_things(at,3.0) or not open_sky(at,4.0,12.0):
				continue
			var half := Vector2(4.5,5.5)
			var point := func(k: int,r: float) -> Vector3:
				var q := at+Vector2(cos(k*TAU/20)*half.x,sin(k*TAU/20)*half.y)*r
				return Vector3(q.x,Soil.height(q)+0.04,q.y)
			for k in 20:
				for r: Array in [[0.0,0.5],[0.5,1.0]]:
					for v: Vector3 in [point.call(k,r[0]),point.call(k,r[1]),point.call(k+1,r[1]),point.call(k,r[0]),point.call(k+1,r[1]),point.call(k+1,r[0])]:
						tool.set_normal(Vector3.UP)
						tool.set_uv(Vector2(v.x,v.z)*0.25)
						tool.add_vertex(v)
			# A tree in the middle where nobody stands to walk, and green around it.
			var people := walks.any(func(w): return Geometry2D.get_closest_point_to_segment(at,w[0],w[1]).distance_to(at)<1.1)
			if not people and not trunks.any(func(t): return t.distance_to(at)<13):
				trunks.append(at)
				count += 1
				put("thick%d" % (count%data.thick.size()),at,Soil.height(at)-0.05,random.randf_range(0.75,0.95))
			for i in 36:
				var q := at+Vector2.from_angle(random.randf()*TAU)*Vector2(3.9,4.8)*sqrt(random.randf())
				if q.distance_to(at)>1.3:
					put("bush" if i<6 else ("bloom" if i<8 else ("flower" if i<20 else "grass")),q,Soil.height(q),random.randf_range(0.7,1.05))
	var green := StandardMaterial3D.new()
	green.albedo_texture = load("res://world/materials/trampo_library/textures/terra_grama_vegetacao/veg_grama_parque_albedo.png")
	green.albedo_color = Color(0.85,1.0,0.75)
	green.roughness = 0.95
	green.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(green)
	data.lawns = tool.commit()
	return count

# Thin trees all over the beds, the paths left free for people.
func grove(park: RefCounted,gardens: Gardens,data: Data,trunks: Array[Vector2]) -> void:
	for q: Vector2 in scattered(park.box,CLOSE):
		if not Geometry2D.is_point_in_polygon(q,park.line) or gardens.bed(q,park)<0.8 or not allowed(q):
			continue
		if trunks.any(func(t): return t.distance_to(q)<2.6) or not far_from_things(q,2.2) or not open_sky(q,1.8,7.0):
			continue
		var found: Vector2i = streets.walk_near(q,120)
		if found.x<0:
			continue
		trunks.append(q)
		data.grove.append_array([q.x,Soil.height(q),q.y,found.x,found.y])

# Some trees of the sidewalks give their place to tall ones that no car gets through.
func tall_trees(gardens: Gardens,data: Data) -> void:
	var market := PackedVector2Array()
	for w in streets.ways:
		if w.title=="Rua Vinte e Cinco de Março":
			market.append_array(w.points)
	var stood: Array[Vector2] = []
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	for s in streets.spots:
		if s.kind!=Body.Kind.TREE or gardens.around(s.at) or stood.any(func(t): return t.distance_to(s.at)<APART):
			continue
		if Array(market).any(func(p): return p.distance_to(s.at)<20) or starts_here(s.at):
			continue
		# Clear of viaducts above and of walls around its crown.
		var high := s.high if s.sure else Soil.height(s.at)
		ray.from = Vector3(s.at.x,high+7.5,s.at.y)
		var walled := [Vector3.RIGHT,Vector3.LEFT,Vector3.FORWARD,Vector3.BACK].any(func(way):
			ray.to = ray.from+way*2.2
			return not space.intersect_ray(ray).is_empty())
		if walled or not open_sky(s.at,0.6,16.0):
			continue
		stood.append(s.at)
		data.tall.append(s.id)
		put("tall%d" % (stood.size()%data.thick.size()),s.at,high-0.05,random.randf_range(0.9,1.08))

# A little green at the foot of the trees of the sidewalks: a garden bed on the Avenida
# Paulista, a few tufts elsewhere, and nothing on the Rua Vinte e Cinco de Março.
func beds_of_the_streets(gardens: Gardens) -> void:
	var paulista := PackedVector2Array()
	var market := PackedVector2Array()
	for w in streets.ways:
		if w.title=="Avenida Paulista":
			paulista.append_array(w.points)
		elif w.title=="Rua Vinte e Cinco de Março":
			market.append_array(w.points)
	var by := func(points: PackedVector2Array,q: Vector2) -> bool:
		return Array(points).any(func(p): return p.distance_to(q)<20)
	for s in streets.spots:
		if s.kind!=Body.Kind.TREE or gardens.around(s.at) or by.call(market,s.at):
			continue
		var high := s.high if s.sure else Soil.height(s.at)
		var inward := streets.loops[s.loop].inward(s.index)
		var along := Vector2(-inward.y,inward.x)
		for side: float in [-1.0,1.0]:
			put("grass",s.at+along*side*random.randf_range(0.4,0.6),high,random.randf_range(0.6,0.9))
		if by.call(paulista,s.at):
			for side: float in [-1.0,1.0]:
				put("bloom" if side>0 else "bush",s.at+along*side*1.0,high-0.05,0.5)
				put("flower",s.at+along*side*1.7,high,0.8)
