extends Node3D
# The two viaducts over the Anhangabaú, each with its own look, drawn over the decks of
# the network: the Santa Ifigênia of yellow iron, with scrolls in its railing, three
# lattice arches on stone piers and a paving of pink and cream; and the Chá with its dark
# Art Deco railing and red brick sidewalks. The Santa Ifigênia is closed to cars, see
# streets.gd: people walk, cycle and skate on it, with the police parked at its ends.
# Only the piers, the bollards and those cars are solid.
const Relief = preload("../city_relief.gd")
const Network = preload("../roads/network.gd")
const Cast = preload("../crowd/cast.gd")
const Police = preload("../police.gd")
const Rider = preload("../rider.gd")
const Ranges = preload("../view/ranges.gd")
const CHA := "Viaduto do Chá"
const IFIGENIA := "Viaduto Santa Ifigênia"
const TRUNKS := 64
const YELLOW := Color("e3a62c")
const YELLOW_D := Color("b9801c")
const DARK := Color("34343c")
const DARK_D := Color("24242a")
const STONE := Color("d8c7a8")
const ROSE := Color("8f545c")
const CREAM := Color("c4b49c")
const BRICK := [Color("8a4a40"),Color("935246"),Color("80443b")]
const ARCHES := 3
# Cars pass under an arch that has its foot on a street.
const CLEARANCE := 4.4

# The scenery, which knows the network and draws boxes and multimeshes.
var of: Node3D
# The middle of the closed deck, from end to end, and whoever is on it.
var lane := PackedVector3Array()
var users: Array[Dictionary] = []
var clock := 0.0

func _init(scenery: Node3D) -> void:
	of = scenery

func _ready() -> void:
	railing(IFIGENIA,scrolls())
	railing(CHA,fans())
	paving()
	bricks()
	arches()
	lane = middle(pieces(IFIGENIA))
	if not lane.is_empty():
		posts()
		police()
		people()

func pieces(title: String) -> Array:
	return of.tour.network.edges.filter(func(e: Dictionary): return e.name==title and e.structure in ["viaduto","aterro"])

# --- railings ----------------------------------------------------------------

# Two metres of the yellow iron: posts, rails and two rings full of scrolls.
func scrolls() -> SurfaceTool:
	var st: SurfaceTool = of.begin()
	of.box(st,Vector3(0.24,1.32,0.26),Vector3(-1,0.66,0),YELLOW)
	of.ball(st,0.15,Vector3(-1,1.42,0),YELLOW_D)
	of.box(st,Vector3(2,0.13,0.18),Vector3(0,1.2,0),YELLOW)
	of.box(st,Vector3(2,0.28,0.34),Vector3(0,0.12,0),YELLOW_D)
	for x: float in [-0.48,0.48]:
		for ring: Array in [[Vector2(x,0.72),0.45,0.36],[Vector2(x-0.14,0.82),0.17,0.11],[Vector2(x+0.14,0.62),0.17,0.11]]:
			var torus := TorusMesh.new()
			torus.outer_radius = ring[1]
			torus.inner_radius = ring[2]
			torus.rings = 14
			torus.ring_segments = 4
			of.add(st,torus,Transform3D(Basis(Vector3.RIGHT,PI/2),Vector3(ring[0].x,ring[0].y,0)),YELLOW)
	for x: float in [-0.9,-0.06,0.06,0.9]:
		of.ball(st,0.06,Vector3(x,0.12,0.18),YELLOW)
		of.ball(st,0.06,Vector3(x,0.12,-0.18),YELLOW)
	return st

# Two metres of the Art Deco one: a fan of flat bars between heavy posts.
func fans() -> SurfaceTool:
	var st: SurfaceTool = of.begin()
	of.box(st,Vector3(0.28,1.2,0.34),Vector3(-1,0.6,0),DARK)
	of.box(st,Vector3(2,0.18,0.34),Vector3(0,1.22,0),DARK)
	of.box(st,Vector3(2,0.2,0.4),Vector3(0,0.1,0),DARK_D)
	for k in 5:
		var angle := PI*(0.14+0.18*k)
		var bar := Vector3(cos(angle),sin(angle),0)*0.94
		of.box(st,Vector3(bar.length(),0.12,0.08),Vector3(0,0.2,0)+bar/2,DARK,Basis(Vector3.BACK,angle))
	of.ball(st,0.2,Vector3(0,0.24,0),DARK_D)
	for x: float in [-0.72,0.72]:
		of.box(st,Vector3(0.1,1.0,0.1),Vector3(x,0.7,0),DARK)
	return st

func railing(title: String,st: SurfaceTool) -> void:
	of.many(st,of.along(2.0,1.0,pieces(title)),of.paint,of.RAILS_SEEN,false)

# --- decks -------------------------------------------------------------------

# Calls `lay` with each stretch of `step` metres: its two ends, the right hand side,
# the width of the road and how far along the deck it is.
func walk(title: String,step: float,lay: Callable) -> void:
	for e: Dictionary in pieces(title):
		var line: PackedVector3Array = e.path
		for i in line.size()-1:
			var piece := line[i+1]-line[i]
			var count := maxi(1,roundi(piece.length()/step))
			var right := piece.normalized().cross(Vector3.UP).normalized()
			for k in count:
				lay.call(line[i]+piece*(float(k)/count),line[i]+piece*(float(k+1)/count),right,float(e.width),line[i].x+piece.x*float(k)/count)

func slab(st: SurfaceTool,a: Vector3,b: Vector3,right: Vector3,from: float,to: float,color: Color) -> void:
	var lift := Vector3.UP*0.05
	var corners := [a+right*from+lift,b+right*from+lift,b+right*to+lift,a+right*to+lift]
	for i: int in [0,1,2,0,2,3]:
		st.set_color(color)
		st.set_normal(Vector3.UP)
		st.add_vertex(corners[i])

func lay_down(st: SurfaceTool) -> void:
	var node := MeshInstance3D.new()
	var mesh := st.commit()
	if not mesh or mesh.get_surface_count()==0:
		return
	var seen: StandardMaterial3D = of.paint.duplicate()
	seen.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0,seen)
	node.mesh = mesh
	node.visibility_range_end = of.RAILS_SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

# Rectangles inside of rectangles, one set each twelve metres.
func paving() -> void:
	var st: SurfaceTool = of.begin()
	walk(IFIGENIA,1.0,func(a: Vector3,b: Vector3,right: Vector3,width: float,along_: float):
		var columns := 8
		for c in columns:
			var across := (c+0.5)/columns*width-width/2
			var u := absf(fposmod(along_,12.0)-6.0)/6.0
			var v := absf(across)/(width/2)
			var tint := ROSE if int(maxf(u,v)*4.0)%2==0 else CREAM
			slab(st,a,b,right,float(c)/columns*width-width/2,float(c+1)/columns*width-width/2,tint))
	lay_down(st)

func bricks() -> void:
	var st: SurfaceTool = of.begin()
	walk(CHA,0.6,func(a: Vector3,b: Vector3,right: Vector3,width: float,along_: float):
		var row := int(floor(along_/0.6))
		for side: float in [-1.0,1.0]:
			for k in 4:
				var from := side*(width/2-1.6+k*0.4)
				var to := side*(width/2-1.6+(k+1)*0.4)
				slab(st,a,b,right,minf(from,to),maxf(from,to),BRICK[posmod(row+k*2,3)]))
	lay_down(st)

# --- the structure of the Santa Ifigênia ------------------------------------

func on_street(p: Vector2) -> bool:
	for e: Dictionary in of.tour.network.edges:
		if e.structure!="solo":
			continue
		var line: PackedVector3Array = e.path
		for i in line.size()-1:
			var q := Geometry2D.get_closest_point_to_segment(p,Vector2(line[i].x,line[i].z),Vector2(line[i+1].x,line[i+1].z))
			if p.distance_to(q)<e.width/2+1.6:
				return true
	return false

static func point(line: PackedVector3Array,at: float) -> Vector3:
	for i in line.size()-1:
		var length := line[i].distance_to(line[i+1])
		if at<=length:
			return line[i].lerp(line[i+1],at/length)
		at -= length
	return line[-1]

func beam(st: SurfaceTool,a: Vector3,b: Vector3,thick: float,color: Color) -> void:
	var way := b-a
	if way.length()<0.05:
		return
	var x := way.normalized()
	var z := x.cross(Vector3.UP).normalized() if absf(x.y)<0.99 else Vector3.BACK
	of.box(st,Vector3(way.length(),thick,thick),(a+b)/2,color,Basis(x,z.cross(x),z))

func arches() -> void:
	var line := PackedVector3Array()
	var width := 8.0
	for e: Dictionary in pieces(IFIGENIA):
		if e.structure=="viaduto":
			line.append_array(e.path)
			width = e.width
	if line.size()<2:
		return
	var whole := 0.0
	for i in line.size()-1:
		whole += line[i].distance_to(line[i+1])
	# Where each arch stands: how high its foot is, and whether a pier fits under it.
	var feet := []
	for k in ARCHES+1:
		var top := point(line,whole*k/ARCHES)
		var ground := Relief.terrain(top.x,top.z)
		var street := on_street(Vector2(top.x,top.z))
		var foot := ground+CLEARANCE if street else maxf(ground+0.6,top.y-6.0)
		feet.append(minf(foot,top.y-1.6))
		if not street and foot-ground>0.3:
			pier(Vector3(top.x,ground,top.z),minf(foot,top.y-1.6)-ground)
	var st: SurfaceTool = of.begin()
	var steps := 14
	for k in ARCHES:
		var rib := []
		var deck := []
		for i in steps+1:
			var u := float(i)/steps
			var top := point(line,whole*(k+u)/ARCHES)
			var spring := lerpf(feet[k],feet[k+1],u)
			var y := lerpf(spring,top.y-1.0,pow(sin(PI*u),0.75))
			rib.append(Vector3(top.x,y,top.z))
			deck.append(top+Vector3.DOWN*0.55)
		var right: Vector3 = (deck[steps]-deck[0]).normalized().cross(Vector3.UP).normalized()
		for s: float in [-1.0,0.0,1.0]:
			var side: Vector3 = right*(width/2-0.1)*s
			for i in steps:
				beam(st,rib[i]+side,rib[i+1]+side,0.42,YELLOW)
			for i in steps+1:
				beam(st,rib[i]+side,deck[i]+side,0.18,YELLOW_D)
			for i in steps:
				beam(st,rib[i]+side,deck[i+1]+side,0.1,YELLOW_D)
				beam(st,deck[i]+side,rib[i+1]+side,0.1,YELLOW_D)
		for i in steps+1:
			var side := right*(width/2-0.1)
			beam(st,deck[i]-side,deck[i]+side,0.22,YELLOW_D)
		# The riveted girder along both edges of the deck.
		for i in steps:
			for s: float in [-1.0,1.0]:
				var side := right*(width/2+0.22)*s
				beam(st,deck[i]+side+Vector3.UP*0.25,deck[i+1]+side+Vector3.UP*0.25,0.5,YELLOW)
	lay_down(st)

# A round stone pier.
func pier(foot: Vector3,high: float) -> void:
	var st: SurfaceTool = of.begin()
	of.trunk(st,1.9,1.7,high,Vector3(0,high/2,0),STONE)
	of.trunk(st,2.1,2.1,0.35,Vector3(0,high,0),STONE.darkened(0.12))
	var node := MeshInstance3D.new()
	var mesh := st.commit()
	mesh.surface_set_material(0,of.paint)
	node.mesh = mesh
	node.position = foot
	node.visibility_range_end = of.RAILS_SEEN
	add_child(node)
	var body := StaticBody3D.new()
	body.collision_layer = TRUNKS
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var round := CylinderShape3D.new()
	round.radius = 1.8
	round.height = high
	shape.shape = round
	shape.position = foot+Vector3.UP*high/2
	body.add_child(shape)
	add_child(body)

# --- closed to cars ----------------------------------------------------------

static func middle(edges: Array) -> PackedVector3Array:
	var line := PackedVector3Array()
	for e: Dictionary in edges:
		line.append_array(e.path)
	return line

static func length_of(line: PackedVector3Array) -> float:
	var whole := 0.0
	for i in line.size()-1:
		whole += line[i].distance_to(line[i+1])
	return whole

# Where the bollards stand, this far in from each end: clear of the crossing streets.
const INSET := 11.0

# A frame on the deck, `at` metres along it and `side` metres to the right, -z forward.
static func place(line: PackedVector3Array,at: float,side: float,way := 1.0) -> Transform3D:
	var p := point(line,at)
	var ahead := (point(line,at+0.6)-point(line,maxf(at-0.6,0.0))).normalized()*way
	var right := ahead.cross(Vector3.UP).normalized()
	return Transform3D(Basis(right,right.cross(ahead),-ahead),p+right*side)

# The bollards are solid on a server too, which draws nothing else of this.
static func barrier() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = TRUNKS
	body.collision_mask = 0
	var roads: Resource = load(Network.HERE)
	var line := middle(roads.edges.filter(func(e: Dictionary): return e.name==IFIGENIA and e.structure in ["viaduto","aterro"]))
	if line.is_empty():
		return body
	for at: Transform3D in bollards(line):
		var shape := CollisionShape3D.new()
		var round := CylinderShape3D.new()
		round.radius = 0.22
		round.height = 1.1
		shape.shape = round
		shape.position = at.origin+Vector3.UP*0.55
		body.add_child(shape)
	return body

static func bollards(line: PackedVector3Array) -> Array:
	var frames := []
	var whole := length_of(line)
	for at: float in [INSET,whole-INSET]:
		for k in 6:
			frames.append(place(line,at,-3.75+k*1.5))
	return frames

func posts() -> void:
	var st: SurfaceTool = of.begin()
	of.trunk(st,0.2,0.14,0.95,Vector3(0,0.47,0),DARK)
	of.ball(st,0.17,Vector3(0,1.02,0),YELLOW)
	of.many(st,bollards(lane),of.paint,of.RAILS_SEEN,false)

func police() -> void:
	Police.open()
	var whole := length_of(lane)
	for item: Array in [[INSET+9.0,2.7,1.0],[whole-INSET-9.0,-2.7,-1.0]]:
		var car := Police.new()
		car.transform = place(lane,item[0],item[1],item[2])
		add_child(car)
		var body := StaticBody3D.new()
		body.collision_layer = TRUNKS
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.8,1.4,4.3)
		shape.shape = box
		shape.position = Vector3.UP*0.8
		body.add_child(shape)
		car.add_child(body)

# --- people, bicycles, skates and scooters ----------------------------------

# [what, who, metres a second, metres to the right]
const CROWD := [
	["walk","clerk",1.3,-3.0],["walk","director",1.1,-2.4],["walk","tourist",0.9,3.1],["walk","student",1.4,2.5],
	["walk","uncle",1.0,-1.6],["walk","fanwoman",1.2,1.7],["walk","cook",1.2,-3.1],["walk","musician",1.0,3.0],
	["walk","grandma",0.7,-2.6],["walk","courier",1.5,2.2],["walk","tourist",1.0,-1.2],["walk","clerk",1.3,1.2],
	["bike","runner",3.6,-0.7],["bike","courier",4.2,0.8],["bike","student",3.2,-0.4],
	["skate","skater",3.0,0.3],["skate","student",2.6,-1.9],
	["scooter","fan",3.4,1.9],["scooter","director",2.8,-0.9],
]

func people() -> void:
	var types: Array = Cast.library()
	Rider._open()
	var seats: Array = Rider.pack.get_meta("riders")
	var span := length_of(lane)-2*INSET
	for n in CROWD.size():
		var what: String = CROWD[n][0]
		var found := types.filter(func(t): return t.name==CROWD[n][1])
		if found.is_empty():
			continue
		var type: Dictionary = found[0]
		var material: Material = Cast.material
		var clip: Array = type.clips["walk" if what=="walk" else "idle"]
		if what=="bike":
			material = Rider.material
			var seated := seats.filter(func(s): return types[s.type].name==type.name)
			if seated.is_empty():
				seated = seats
				type = types[seated[0].type]
			clip = seated[0].clips.moto_street
		var node := Node3D.new()
		add_child(node)
		var meshes := []
		var reach: PackedFloat32Array = Ranges.open().person
		var ends := [reach[0],reach[1],115.0]
		for level in 3:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_custom_data = true
			many.mesh = type.meshes[level]
			many.instance_count = 1
			var lift: float = {"skate":0.13,"scooter":0.15}.get(what,0.0)
			many.set_instance_transform(0,Transform3D(Basis(Vector3.UP,PI),Vector3(0,lift,0)))
			many.custom_aabb = AABB(Vector3(-1.2,-0.4,-1.2),Vector3(2.4,2.6,2.4))
			var drawn := MultiMeshInstance3D.new()
			drawn.multimesh = many
			drawn.material_override = material
			drawn.visibility_range_begin = ends[level-1] if level>0 else 0.0
			drawn.visibility_range_end = ends[level]
			drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.add_child(drawn)
			meshes.append(many)
		if what!="walk":
			var ride := MeshInstance3D.new()
			ride.mesh = vehicle(what)
			ride.visibility_range_end = 115.0
			node.add_child(ride)
		users.append({"node":node,"meshes":meshes,"clip":clip,"what":what,"speed":CROWD[n][2],"side":CROWD[n][3],
			"at":fposmod(n*span*0.381,span),"way":1.0 if n%2==0 else -1.0,
			"look":preload("../crowd/cast.gd").dressed(type.name,int(type.look),int(type.look)+n*3%int(type.looks),n+200000),"span":span})
	_process(0.0)

# A bicycle under the pose of a small motorbike, a skateboard or a scooter, facing -z.
func vehicle(what: String) -> Mesh:
	var st: SurfaceTool = of.begin()
	var red := Color("c8402f")
	var wheel := func(z: float,radius: float,x: float):
		var ring := TorusMesh.new()
		ring.outer_radius = radius
		ring.inner_radius = radius*0.78
		ring.rings = 14
		ring.ring_segments = 5
		of.add(st,ring,Transform3D(Basis(Vector3.BACK,PI/2),Vector3(x,radius,z)),DARK_D)
	if what=="bike":
		wheel.call(-0.62,0.34,0.0)
		wheel.call(0.56,0.34,0.0)
		var head := Vector3(0,0.92,-0.4)
		var seat := Vector3(0,0.86,0.22)
		var crank := Vector3(0,0.37,-0.03)
		for pair: Array in [[head,seat],[head,crank],[seat,crank],[crank,Vector3(0,0.34,0.56)],[seat,Vector3(0,0.34,0.56)],
				[Vector3(0,1.08,-0.34),Vector3(0,0.34,-0.62)],[Vector3(-0.3,1.06,-0.33),Vector3(0.3,1.06,-0.33)],
				[crank+Vector3(-0.2,0,0),crank+Vector3(0.2,0,0)]]:
			beam(st,pair[0],pair[1],0.045,red)
		of.box(st,Vector3(0.16,0.06,0.3),seat+Vector3(0,0.02,0),DARK)
	elif what=="skate":
		of.box(st,Vector3(0.28,0.04,0.86),Vector3(0,0.11,0),red)
		for z: float in [-0.28,0.28]:
			wheel.call(z,0.045,-0.12)
			wheel.call(z,0.045,0.12)
	else:
		of.box(st,Vector3(0.2,0.05,0.8),Vector3(0,0.12,0),DARK)
		wheel.call(-0.48,0.11,0.0)
		wheel.call(0.46,0.11,0.0)
		beam(st,Vector3(0,0.12,-0.45),Vector3(0,1.1,-0.36),0.06,red)
		beam(st,Vector3(-0.24,1.1,-0.36),Vector3(0.24,1.1,-0.36),0.05,DARK)
	var mesh := st.commit()
	mesh.surface_set_material(0,of.paint)
	return mesh

# Up and down the deck, between the bollards.
func _process(dt: float) -> void:
	clock += dt
	for u: Dictionary in users:
		u.at += u.speed*u.way*dt
		if u.at<0.0 or u.at>u.span:
			u.way = -u.way
			u.at = clampf(u.at,0.0,u.span)
		var frame: float = u.clip[0]
		var count := int(u.clip[1])
		if u.what=="walk":
			frame += floorf(fposmod(u.at/u.clip[4]*count,count))
		elif u.what!="bike":
			frame += posmod(int(clock*u.clip[2]),count)
		u.node.transform = place(lane,INSET+u.at,u.side,u.way).translated(Vector3.UP*0.06)
		var custom := Color(frame,frame,0.0,u.look)
		for many: MultiMesh in u.meshes:
			many.set_instance_custom_data(0,custom)
