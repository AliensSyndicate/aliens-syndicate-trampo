extends Node3D
# The look of the city over what is saved in its sectors: warm light and clouds, wave
# pavements and kerbs, yellow touch tiles, drains and manholes, open railings with old lamp posts on the viaducts, and full trees and palms
# on open ground. Where the trees go was worked out by tools/scenery.gd.
# The tunnels get their vault, tiles and arched fronts from tunnels.gd.
# A server has no screen: it only needs the trunks and the pillars of the tunnels.
const Relief = preload("roads/relief.gd")
const Plan = preload("city_plan.gd")
const Square = preload("se/square.gd")
const Anhangabau = preload("anhangabau/valley.gd")
const AnhangabauViaducts = preload("anhangabau/viaducts.gd")
const AnhangabauLayout = preload("anhangabau/layout.gd")
const PaulistaAvenue = preload("paulista/avenue.gd")
const Luz = preload("luz/station.gd")
const Liberdade = preload("liberdade/district.gd")
const LiberdadeLayout = preload("liberdade/layout.gd")
const FeiraLayout = preload("feira/layout.gd")
const Bandeira = preload("bandeira/terminal.gd")
const BreakableProps = preload("breakable_props.gd")
const Tunnels = preload("tunnels.gd")
const Ibirapuera = preload("ibirapuera/park.gd")
const IbirapueraLayout = preload("ibirapuera/layout.gd")
const Network = preload("roads/network.gd")
const Materials = preload("materials/city_surface_materials.gd")
const HERE := "res://art/vegetacao/scenery.res"
const TRUNKS := 64
const VIADUCTS := ["viaduto","aterro"]
# Squares of the trees and of the railings, and how far each one is drawn.
const SIDE := 100.0
const TREES_SEEN := 170.0
const RAILS_SEEN := 260.0
const DETAILS_SEEN := 90.0
const Gataki = preload("gataki/roads.gd")
const BAY := 4.0
# The street shader reads the height of each deck from a picture of the map, this many
# metres wide, a metre to a pixel. LIFT keeps every height above zero, which is "no deck".
const MAP := 1600
const LIFT := 100.0
const GREEN := Color("5c7a48")
const STONE := Color("e8d9b8")
const IRON := Color("2b2f33")

var tour: Node3D
var weather: Node
var breakable: BreakableProps
var _tree_entries: Array = []
var paint: StandardMaterial3D
var glow: StandardMaterial3D

func _init(of: Node3D = null,sky_of: Node = null,br: BreakableProps = null) -> void:
	tour = of
	weather = sky_of
	breakable = br
	if breakable:
		_register_trees()
	else:
		trunks()
	add_child(Square.new(of!=null,breakable))
	add_child(Anhangabau.new(of!=null,breakable))
	add_child(PaulistaAvenue.new(of!=null,breakable))
	add_child(Liberdade.new(of!=null,breakable))
	add_child(Bandeira.new(of))
	add_child(Tunnels.new(of!=null))
	add_child(Luz.new(of!=null,breakable))
	add_child(Ibirapuera.new(of!=null))
	add_child(AnhangabauViaducts.barrier())

func _ready() -> void:
	if not tour:
		return
	paint = StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.75
	paint.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	glow = paint.duplicate()
	glow.emission_enabled = true
	glow.emission = Color("ffd9a0")
	glow.emission_energy_multiplier = 0.6
	street()
	railing()
	add_child(AnhangabauViaducts.new(self))
	lamps()
	garden()
	details()
	light()

# --- the ground --------------------------------------------------------------

# The stretches of the viaducts, as the network has them.
func decks() -> Array:
	return tour.network.edges.filter(func(e: Dictionary): return e.name.begins_with("Viaduto") and e.structure in VIADUCTS)

# The street shader lowers the concrete wall of the decks and paints the waves.
func street() -> void:
	var picture := Image.create(MAP,MAP,false,Image.FORMAT_RH)
	for e: Dictionary in decks():
		var line: PackedVector3Array = e.path
		var half: float = e.width/2+0.4
		for i in line.size()-1:
			var a := Vector2(line[i].x,line[i].z)
			var b := Vector2(line[i+1].x,line[i+1].z)
			var reach := half+1.0
			for x in range(floori(minf(a.x,b.x)-reach),ceili(maxf(a.x,b.x)+reach)):
				for z in range(floori(minf(a.y,b.y)-reach),ceili(maxf(a.y,b.y)+reach)):
					var at := Vector2(x+0.5,z+0.5)
					var u := clampf((at-a).dot(b-a)/(b-a).length_squared(),0,1)
					if absf(at.distance_to(a.lerp(b,u))-(half-0.2))<1.0:
						picture.set_pixel(x+MAP/2,z+MAP/2,Color(lerpf(line[i].y,line[i+1].y,u)+LIFT,0,0))
	var road := Materials.roads()
	road.set_shader_parameter("rail_decks",ImageTexture.create_from_image(picture))
	road.set_shader_parameter("look_on",1.0)
	if ResourceLoader.exists(HERE):
		road.set_shader_parameter("kerb_map",ImageTexture.create_from_image(load(HERE).get_meta("kerbs")))
	Gataki.sync_shared()

# --- shapes ------------------------------------------------------------------

func box(st: SurfaceTool,size: Vector3,at: Vector3,color: Color,turn := Basis.IDENTITY) -> void:
	var m := BoxMesh.new()
	m.size = size
	add(st,m,Transform3D(turn,at),color)

func add(st: SurfaceTool,mesh: PrimitiveMesh,frame: Transform3D,color: Color) -> void:
	var a := mesh.get_mesh_arrays()
	var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i: int in a[Mesh.ARRAY_INDEX]:
		st.set_color(color)
		st.set_normal((frame.basis*normals[i]).normalized())
		st.add_vertex(frame*points[i])

func trunk(st: SurfaceTool,bottom: float,top: float,length: float,at: Vector3,color: Color,turn := Basis.IDENTITY) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = length
	m.radial_segments = 7
	m.rings = 1
	add(st,m,Transform3D(turn,at),color)

func ball(st: SurfaceTool,radius: float,at: Vector3,color: Color,flat := 1.0) -> void:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius*2*flat
	m.radial_segments = 7
	m.rings = 3
	add(st,m,Transform3D(Basis.IDENTITY,at),color)

func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

# One MultiMesh for each square, so that what is far is not drawn.
func many(st: SurfaceTool,frames: Array,material: Material,seen: float,shadows: bool,ents: Array = []) -> void:
	if frames.is_empty():
		return
	var mesh := st.commit()
	mesh.surface_set_material(0,material)
	many_mesh(mesh,frames,seen,shadows,ents)

func many_mesh(mesh: Mesh,frames: Array,seen: float,shadows: bool,ents: Array = []) -> void:
	if frames.is_empty() or not mesh:
		return
	var squares := {}
	var owners := {}
	for i in frames.size():
		var f: Transform3D = frames[i]
		var key := Vector2i(floori(f.origin.x/SIDE),floori(f.origin.z/SIDE))
		squares.get_or_add(key,[]).append(f)
		owners.get_or_add(key,[]).append(ents[i] if i<ents.size() else null)
	for key: Vector2i in squares:
		var square: Array = squares[key]
		var node := MultiMeshInstance3D.new()
		var middle := Vector3.ZERO
		for f: Transform3D in square:
			middle += f.origin/square.size()
		var list := MultiMesh.new()
		list.transform_format = MultiMesh.TRANSFORM_3D
		list.mesh = mesh
		list.instance_count = square.size()
		for i in square.size():
			var local := Transform3D(square[i].basis,square[i].origin-middle)
			list.set_instance_transform(i,local)
			if owners[key][i]:
				breakable.attach(owners[key][i],list,i,local,node)
		node.multimesh = list
		node.position = middle
		node.visibility_range_end = seen
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)

# One bay: a post, the rails and a half sun between them.
func railing() -> void:
	var st := begin()
	box(st,Vector3(0.5,1.3,0.55),Vector3(-BAY/2,0.65,0),GREEN)
	box(st,Vector3(0.66,0.14,0.7),Vector3(-BAY/2,1.37,0),STONE)
	box(st,Vector3(BAY,0.16,0.3),Vector3(0,1.18,0),GREEN)
	box(st,Vector3(BAY,0.18,0.36),Vector3(0,0.2,0),STONE)
	for k in 7:
		var angle := PI*(k+0.5)/7.0
		var dir := Vector3(cos(angle)*1.6,sin(angle)*0.84,0)
		var turn := Basis(Vector3.BACK,atan2(dir.y,dir.x))
		box(st,Vector3(dir.length(),0.1,0.1),Vector3(0,0.27,0)+dir/2,GREEN,turn)
	ball(st,0.28,Vector3(0,0.29,0),GREEN,0.6)
	for x: float in [-1.8,1.8]:
		box(st,Vector3(0.09,0.9,0.1),Vector3(x,0.7,0),GREEN)
	# The two viaducts of the Anhangabaú have railings of their own.
	var others := decks().filter(func(e: Dictionary): return not e.name in [AnhangabauViaducts.CHA,AnhangabauViaducts.IFIGENIA])
	many(st,along(BAY,BAY/2,others),paint,RAILS_SEEN,false)

# Frames on both sides of every deck, one each step metres, x forward.
func along(step: float,start: float,over: Array = decks()) -> Array:
	var frames := []
	for e: Dictionary in over:
		var line: PackedVector3Array = e.path
		var side: float = e.width/2+0.2
		var next := start
		for i in line.size()-1:
			var piece := line[i+1]-line[i]
			var length := Vector2(piece.x,piece.z).length()
			while next<=length:
				var ahead := piece.normalized()
				var right := ahead.cross(Vector3.UP).normalized()
				var at := line[i].lerp(line[i+1],next/length)
				for s: float in [-1.0,1.0]:
					frames.append(Transform3D(Basis(ahead,right.cross(ahead),right),at+right*side*s))
				next += step
			next -= length
	return frames

func lamps() -> void:
	var frames := along(BAY*5,BAY*2)
	var posts := []
	if breakable:
		for f: Transform3D in frames:
			posts.append(breakable.register(f.origin,0.35,4.2,160.0,true,BreakableProps.Style.LAMP))
	var lamp_path := "res://art/props/lamp_viaduct.res"
	var glow_path := "res://art/props/lamp_viaduct_glow.res"
	if ResourceLoader.exists(lamp_path) and ResourceLoader.exists(glow_path):
		var raised := []
		for f: Transform3D in frames:
			raised.append(Transform3D(f.basis,f.origin+Vector3.UP*1.4))
		many_mesh(load(lamp_path),raised,RAILS_SEEN,false,posts)
		many_mesh(load(glow_path),raised,RAILS_SEEN,false,posts)
		return
	var st := begin()
	trunk(st,0.3,0.22,0.7,Vector3(0,1.75,0),IRON)
	trunk(st,0.13,0.08,1.8,Vector3(0,2.8,0),IRON)
	box(st,Vector3(1.3,0.08,0.08),Vector3(0,3.4,0),IRON)
	for x: float in [-0.65,0.65]:
		trunk(st,0.06,0.2,0.18,Vector3(x,3.52,0),IRON)
		trunk(st,0.26,0.02,0.2,Vector3(x,4.06,0),IRON)
	many(st,frames,paint,RAILS_SEEN,false,posts)
	var shine := begin()
	for x: float in [-0.65,0.65]:
		ball(shine,0.19,Vector3(x,3.8,0),Color("fff1d0"),1.2)
	many(shine,frames,glow,RAILS_SEEN,false,posts)

# --- details of the street ---------------------------------------------------

func ground(at: Vector2,lift: float,way: Vector2) -> Transform3D:
	var up := Relief.normal(at.x,at.y)
	var ahead := Vector3(way.x,0,way.y)
	ahead = (ahead-up*ahead.dot(up)).normalized()
	return Transform3D(Basis(ahead,up,ahead.cross(up)),Vector3(at.x,Relief.height(at.x,at.y)+lift,at.y))

# Yellow touch tiles where people cross, and drains and manholes along the streets.
func details() -> void:
	var tile := begin()
	var yellow := Color("f2bc1f")
	box(tile,Vector3(0.7,0.03,2.0),Vector3(0,0,0),yellow)
	for x in 3:
		for z in 9:
			box(tile,Vector3(0.12,0.03,0.12),Vector3(-0.22+x*0.22,0.022,-0.88+z*0.22),Color("c48f0e"))
	var tiles := []
	for c in tour.streets.crossings:
		if c.ends.size()<2:
			continue
		for i in 2:
			var out: Vector2 = (c.ends[i]-c.ends[1-i]).normalized()
			tiles.append(ground(c.ends[i]+out*1.0,0.165,out))
	many(tile,tiles,paint,DETAILS_SEEN,false)

	var grate := begin()
	box(grate,Vector3(1.0,0.02,0.45),Vector3(0,0,0),Color("6f6660"))
	for k in 6:
		box(grate,Vector3(0.09,0.02,0.36),Vector3(-0.37+k*0.148,0.012,0),Color("17151a"))
	var cover := begin()
	trunk(cover,0.46,0.46,0.02,Vector3.ZERO,Color("5d4a44"))
	trunk(cover,0.34,0.34,0.02,Vector3(0,0.008,0),Color("332b2e"))
	var grates := []
	var covers := []
	for e: Dictionary in tour.network.edges:
		if e.structure!="solo":
			continue
		var line: PackedVector3Array = e.path
		var walked := 0.0
		for i in line.size()-1:
			var a := Vector2(line[i].x,line[i].z)
			var b := Vector2(line[i+1].x,line[i+1].z)
			var length := a.distance_to(b)
			var way := (b-a)/maxf(length,0.001)
			var side := way.orthogonal()
			var next := 18.0-fposmod(walked,36.0)
			if next<0:
				next += 36.0
			while next<length:
				var at := a+way*next
				grates.append(ground(at+side*(e.width/2-0.3),0.016,way))
				covers.append(ground(at-side*e.width/4+way*9.0,0.014,way))
				next += 36.0
			walked += length
	many(grate,grates,paint,DETAILS_SEEN,false)
	many(cover,covers,paint,DETAILS_SEEN,false)

# --- trees and palms ---------------------------------------------------------

# [x, y, z, yaw, scale, kind] of each tree.
static func places() -> PackedFloat32Array:
	var saved: PackedFloat32Array = load(HERE).get_meta("places") if ResourceLoader.exists(HERE) else PackedFloat32Array()
	# Dentro do Ibirapuera valem só as árvores do parque.
	var outline := IbirapueraLayout.outline(load(Network.HERE))
	var out := PackedFloat32Array()
	for i in range(0,saved.size(),6):
		var here := Vector2(saved[i],saved[i+2])
		if not Geometry2D.is_point_in_polygon(here,outline) and not Plan.DRAWN.any(func(r): return r.has_point(here)):
			out.append_array(saved.slice(i,i+6))
	for t: Array in IbirapueraLayout.trees(outline):
		out.append_array([t[0],Relief.height(t[0],t[1]),t[1],t[2],t[3],t[4]])
	return out

func trunks() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = TRUNKS
	body.collision_mask = 0
	add_child(body)
	var list := places()
	var round := CylinderShape3D.new()
	round.radius = 0.3
	round.height = 4.0
	for i in range(0,list.size(),6):
		var at2 := Vector2(list[i],list[i+2])
		if AnhangabauLayout.contains(at2) or LiberdadeLayout.clears_any(at2) or FeiraLayout.clears_any(at2):
			continue
		var shape := CollisionShape3D.new()
		shape.shape = round
		shape.position = Vector3(list[i],list[i+1]+2,list[i+2])
		body.add_child(shape)

func _register_trees() -> void:
	var list := places()
	_tree_entries = [[],[],[]]
	var styles := [BreakableProps.Style.GREEN_TREE,BreakableProps.Style.PURPLE_TREE,BreakableProps.Style.PALM]
	for i in range(0,list.size(),6):
		var at2 := Vector2(list[i],list[i+2])
		if AnhangabauLayout.contains(at2) or LiberdadeLayout.clears_any(at2) or FeiraLayout.clears_any(at2):
			continue
		var kind := int(list[i+5])
		var sc: float = list[i+4]
		var at := Vector3(list[i],list[i+1],list[i+2])
		_tree_entries[kind].append(breakable.register(at,0.38*sc,6.5*sc,220.0,true,styles[kind],sc))

func garden() -> void:
	var list := places()
	var kinds := [[],[],[]]
	for i in range(0,list.size(),6):
		var at2 := Vector2(list[i],list[i+2])
		if AnhangabauLayout.contains(at2) or LiberdadeLayout.clears_any(at2) or FeiraLayout.clears_any(at2):
			continue
		kinds[int(list[i+5])].append(Transform3D(Basis(Vector3.UP,list[i+3]).scaled(Vector3.ONE*list[i+4]),
			Vector3(list[i],list[i+1],list[i+2])))
	var green_path := "res://art/props/tree_green.res"
	var purple_path := "res://art/props/tree_purple.res"
	if ResourceLoader.exists(green_path):
		many_mesh(load(green_path),kinds[0],TREES_SEEN,true,_trees_of(0))
	else:
		crown(kinds[0],[Color("5fae3c"),Color("7cc443"),Color("459238")],_trees_of(0))
	if ResourceLoader.exists(purple_path):
		many_mesh(load(purple_path),kinds[1],TREES_SEEN,true,_trees_of(1))
	else:
		crown(kinds[1],[Color("9a63c9"),Color("b97fe0"),Color("8450b5")],_trees_of(1))
	palms(kinds[2],_trees_of(2))

func _trees_of(kind: int) -> Array:
	return _tree_entries[kind] if not _tree_entries.is_empty() else []

# A wide tree with its crown in bunches.
func crown(frames: Array,greens: Array,ents: Array = []) -> void:
	var st := begin()
	var wood := Color("7a5138")
	trunk(st,0.34,0.22,3.0,Vector3(0,1.5,0),wood)
	trunk(st,0.17,0.1,2.0,Vector3(0.6,3.4,0),wood,Basis(Vector3.BACK,-0.65))
	trunk(st,0.15,0.09,1.8,Vector3(-0.5,3.3,0.2),wood,Basis(Vector3.BACK,0.65))
	for part: Array in [[0,4.8,0,1.9,0],[1.5,4.2,0.3,1.35,1],[-1.5,4.3,-0.2,1.4,2],[0.2,4.2,1.4,1.25,2],
			[-0.3,4.4,-1.5,1.3,1],[0.6,5.8,-0.3,1.25,1],[-0.8,5.5,0.6,1.1,1]]:
		ball(st,part[3],Vector3(part[0],part[1],part[2]),greens[part[4]],0.82)
	many(st,frames,paint,TREES_SEEN,true,ents)

func palms(frames: Array,ents: Array = []) -> void:
	var st := begin()
	for k in 7:
		trunk(st,0.22-k*0.012,0.2-k*0.012,0.85,Vector3(k*k*0.012,0.42+k*0.82,0),Color("9a7650") if k%2==0 else Color("876441"))
	var top := Vector3(0.45,6.0,0)
	for k in 9:
		var way := Basis(Vector3.UP,TAU*k/9.0)
		var from := top
		# Three pieces of each leaf, each one hanging more than the one before.
		for i in 3:
			var turn := way*Basis(Vector3.BACK,0.5-i*0.55)
			var reach := turn*Vector3(1.1,0,0)
			box(st,Vector3(1.15,0.05,0.62-i*0.18),from+reach/2,Color("4f9e36") if k%2==0 else Color("63b23f"),turn)
			from += reach
	ball(st,0.35,top,Color("6d8a2c"))
	many(st,frames,paint,TREES_SEEN,true,ents)

# --- sky and light -----------------------------------------------------------

# Round white clouds painted over the sky of the game.
func clouds() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var picture := Image.create(1024,512,false,Image.FORMAT_RGBA8)
	for y in 512:
		# Only above the horizon, thinning out close to it and to the top.
		var band := smoothstep(0.06,0.2,0.5-y/512.0)*(1.0-smoothstep(0.34,0.47,0.5-y/512.0))
		for x in 1024:
			var turn := TAU*x/1024.0
			var n := noise.get_noise_3d(cos(turn)*170.0,y*1.6,sin(turn)*170.0)
			var thick := smoothstep(0.04,0.16,n)*band
			var lit := Color(0.80,0.76,0.90).lerp(Color(1.0,0.97,0.93),smoothstep(0.1,0.35,n))
			picture.set_pixel(x,y,Color(lit.r,lit.g,lit.b,thick))
	weather.sky.sky_cover = ImageTexture.create_from_image(picture)

# Warm sun, bluish shade and a deep sky. The weather starts from these.
func light() -> void:
	var e: Environment = weather.world.environment
	weather.base.top = Color(0.07,0.30,0.80)
	weather.base.horizon = Color(0.66,0.80,0.96)
	weather.base.sun = 2.05
	weather.base.tint = Color(1.0,0.83,0.56)
	weather.base.ambient = 0.82
	weather.base.fog = Color(0.74,0.74,0.86)
	weather.base.saturation = 1.22
	e.ambient_light_color = Color(0.78,0.76,0.92)
	e.ambient_light_sky_contribution = 0.1
	e.tonemap_exposure = 1.0
	e.adjustment_contrast = 1.04
	clouds()
	weather.show_sky()

func _process(_dt: float) -> void:
	if tour:
		weather.sky.sky_cover_modulate = Color(1,1,1,1.0-weather.cloud)

func _exit_tree() -> void:
	if tour:
		Materials.roads().set_shader_parameter("look_on",0.0)
		Gataki.sync_shared()
