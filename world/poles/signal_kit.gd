extends RefCounted
# The two posts of the traffic lights, drawn like the rest of the cartoon city:
# thick bevelled steel, bolts, chipped paint and a stone foot.
# Small post: one narrow lane, two heads on the sidewalk. Gantry: everything wider,
# with an arm over the lanes, one head for each and the blue plate with the name of
# the street. The post stands at the origin, the arm reaches to -x and the lamps
# face +z, towards whoever is coming.
const Mesher = preload("../mesher.gd")
const Streets = preload("../streets.gd")

const STEEL := Color("737d8f")
const DARK := Color("59616f")
const BOLT := Color("9aa3b3")
const CHIP := Color("d8c7a6")
const HOUSING := Color("2e323c")
const HOOD := Color("23262e")
const STONE := Color("b9ad98")
const BLUE := Color("1559c4")
const FRAME := Color("333a49")
const OFF := [Color("4a1d1c"),Color("4a3814"),Color("173d29")]

# Height of the middle of the arm: the lowest thing under it is above 5 m, over a
# bus of 3.4 m.
const ARM := 6.0
# Where the plate hangs, and how wide it is.
const PLATE := Vector3(-1.75,5.4,0)
const PLATE_WIDE := 2.4
const PLATE_HIGH := 0.72
const HEAD := 1.5
const SMALL := 3.82
# Metres of the whole height of the collider, see traffic_body.gd.
const TALL := 7.8

static var plans := {}
static var planned: Streets
static var drawn := {}
static var lit := {}
static var pieces := {}

# What stands at this place: how far the arm goes (0: small post), how many heads,
# whether the small one shows arrows and the name on the plate.
static func plan(spot: Streets.Spot,streets: Streets) -> Dictionary:
	if planned!=streets:
		planned = streets
		plans.clear()
	if plans.has(spot.id):
		return plans[spot.id]
	var ahead := Vector2(-sin(spot.turn),-cos(spot.turn))
	var right := Vector2(-ahead.y,ahead.x)
	var way: Streets.Way = null
	var best := INF
	for w: Streets.Way in streets.ways:
		if w.light!=spot.light or w.points.size()<2:
			continue
		var end := w.points[-1]
		if (end-w.points[-2]).normalized().dot(ahead)<0.9:
			continue
		if end.distance_squared_to(spot.at)<best:
			best = end.distance_squared_to(spot.at)
			way = w
	var out := {arm=0.0,heads=2,arrow=false,title=""}
	if way:
		var reach := (spot.at-way.points[-1]).dot(right)-way.lanes[0]
		out.title = short(way.title)
		for id: int in way.next:
			var to: Streets.Way = streets.ways[id]
			if (to.points[1]-to.points[0]).normalized().dot(right)<-0.6:
				out.arrow = true
		if way.lanes.size()>1 or reach>5.5:
			out.heads = mini(way.lanes.size(),3)
			out.arm = snappedf(clampf(reach+0.6,3.5+(out.heads-1)*0.8,12.0),0.5)
	plans[spot.id] = out
	return out

# "Goiás", as on the plates: without what every street has in front.
static func short(title: String) -> String:
	for front: String in ["Rua ","Avenida ","Alameda "]:
		if title.begins_with(front):
			var rest := title.substr(front.length())
			for joint: String in ["da ","do ","de ","das ","dos "]:
				rest = rest.trim_prefix(joint)
			return rest
	return title.replace("Viaduto ","Vd. ").replace("Praça ","Pç. ")

static func variant(plan: Dictionary) -> String:
	if plan.arm==0:
		return "p%d" % int(plan.arrow)
	return "g%d_%d" % [int(plan.arm*2),plan.heads]

# Middle of each head.
static func heads(plan: Dictionary) -> Array[Vector3]:
	var list: Array[Vector3] = []
	if plan.arm==0:
		for x: float in [-0.31,0.31]:
			list.append(Vector3(x,SMALL,0.14))
		return list
	var last: float = -plan.arm+0.32
	var step := 0.0
	if plan.heads>1:
		step = minf(1.7,(-3.25-last)/(plan.heads-1))
	for i in plan.heads:
		list.append(Vector3(last+i*step,ARM,0.2))
	return list

# --- the meshes -------------------------------------------------------------

# Feet at the origin, for the bodies near the player.
static func mesh(plan: Dictionary) -> ArrayMesh:
	var key := variant(plan)
	if not drawn.has(key):
		var tool := pen()
		base(tool,Vector3.ZERO)
		if plan.arm==0:
			post(tool,0.34,3.0,0.2,0.15)
			collar(tool,3.0)
			post(tool,3.0,4.62,0.13,0.13)
			slab(tool,Vector3(0,4.68,0),Vector3(0.28,0.12,0.28),BOLT)
			for side in [-1.0,1.0]:
				beam(tool,Vector3(0,2.82,0.02),Vector3(side*0.36,3.12,0.08),0.1,DARK)
		else:
			post(tool,0.34,ARM-0.4,0.27,0.2)
			collar(tool,ARM-0.42)
			var end: float = -plan.arm+0.1
			beam(tool,Vector3(0.72,ARM,0),Vector3(end,ARM,0),0.32,STEEL)
			for x: float in [0.72,end]:
				beam(tool,Vector3(x,ARM,0),Vector3(x-signf(x)*0.12,ARM,0),0.4,DARK)
			# The clamp that holds the arm to the post.
			slab(tool,Vector3(0,ARM-0.05,0),Vector3(0.62,0.54,0.46),DARK)
			for x in [-0.14,0.14]:
				slab(tool,Vector3(x,ARM+0.22,0),Vector3(0.18,0.14,0.36),STEEL)
				bolt(tool,Vector3(x,ARM-0.12,0.21))
			slab(tool,PLATE,Vector3(PLATE_WIDE+0.14,PLATE_HIGH+0.14,0.1),FRAME)
			slab(tool,PLATE+Vector3(0,0,0.045),Vector3(PLATE_WIDE,PLATE_HIGH,0.03),BLUE,0.02)
			for side in [-0.8,0.8]:
				var at := PLATE+Vector3(side,PLATE_HIGH/2+0.1,0.03)
				slab(tool,Vector3(at.x,(at.y+ARM)/2,0.04),Vector3(0.13,ARM-at.y+0.1,0.12),DARK)
				bolt(tool,at+Vector3(0,0,0.07))
				bolt(tool,Vector3(at.x,ARM,0.14))
			for x: float in [-plan.arm*0.62,-plan.arm*0.86]:
				chip(tool,Vector3(x,ARM+0.05,0.13),0.16,0.7)
		for at: float in [1.15,2.35,3.9 if plan.arm>0 else 1.9]:
			chip(tool,Vector3(0.05 if at<2 else -0.05,at,0.19 if plan.arm>0 else 0.15),0.17,0.3)
		for at in heads(plan):
			head(tool,at)
		drawn[key] = close(tool)
	return drawn[key]

# The lenses of one colour, lit or not as their material says.
static func lenses(plan: Dictionary,colour: int) -> ArrayMesh:
	var key := "%s_%d" % [variant(plan),colour]
	if not lit.has(key):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for at in heads(plan):
			var middle := at+Vector3(0,0.45-0.45*colour,0.19)
			if plan.arm==0 and plan.arrow:
				var p := func(x: float,y: float): return middle+Vector3(x,y,0.012)
				tri(tool,p.call(-0.15,0),p.call(-0.01,-0.13),p.call(-0.01,0.13),Vector3.BACK)
				quad(tool,p.call(-0.01,-0.055),p.call(0.14,-0.055),p.call(0.14,0.055),p.call(-0.01,0.055),Vector3.BACK)
			else:
				disc(tool,middle+Vector3(0,0,0.012),0.155)
		lit[key] = tool.commit()
	return lit[key]

# What it falls apart into: foot, shaft and top, about the middle of each.
static func parts(plan: Dictionary) -> Array:
	var key := variant(plan)
	if not pieces.has(key):
		var high: float = 4.7 if plan.arm==0 else ARM+0.75
		var cut := high-1.7
		var list := [[Vector3(0,cut*0.22,0),Vector3(0.5,cut*0.44,0.5),DARK],[Vector3(0,cut*0.72,0),Vector3(0.28,cut*0.56,0.28),STEEL]]
		if plan.arm==0:
			list.append([Vector3(0,SMALL,0.1),Vector3(1.15,HEAD,0.4),HOUSING])
		else:
			list.append([Vector3(-plan.arm/2,ARM,0),Vector3(plan.arm,0.3,0.3),STEEL])
			list.append([Vector3(-plan.arm+0.9,ARM,0.15),Vector3(1.2,HEAD,0.4),HOUSING])
		var out := []
		for piece: Array in list:
			var tool := Mesher.new()
			tool.box(Vector3.ZERO,piece[1],piece[2])
			out.append({mesh=tool.commit(),center=piece[0]-Vector3(0,TALL/2,0),size=piece[1]})
		pieces[key] = out
	return pieces[key]

# For the MultiMesh of those far away: three looks only, about the middle of the
# collider.
static func far_key(plan: Dictionary) -> String:
	if plan.arm==0:
		return "p"
	return "g" if plan.arm<7.5 else "G"

static func far(key: String) -> ArrayMesh:
	var plan := {arm={"p":0.0,"g":6.0,"G":9.0}[key],heads=3 if key=="G" else 2,arrow=false}
	var near := mesh(plan)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.append_from(near,0,Transform3D(Basis.IDENTITY,Vector3(0,-TALL/2,0)))
	# The lamps as if off: nobody tells their colour from there.
	for colour in 3:
		var glass := lenses(plan,colour).surface_get_arrays(0)
		var points: PackedVector3Array = glass[Mesh.ARRAY_VERTEX]
		for i: int in glass[Mesh.ARRAY_INDEX] if glass[Mesh.ARRAY_INDEX] else range(points.size()):
			tool.set_color((OFF[colour] as Color).srgb_to_linear())
			tool.set_normal(Vector3.BACK)
			tool.add_vertex(points[i]-Vector3(0,TALL/2,0))
	var out := tool.commit()
	out.surface_set_material(0,near.surface_get_material(0))
	return out

# --- shapes -----------------------------------------------------------------

static func pen() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool

static func close(tool: SurfaceTool) -> ArrayMesh:
	# Mesher makes its shared material the first time it is used.
	var one := Mesher.new()
	one.box(Vector3.ZERO,Vector3.ONE,Color.WHITE)
	var material := one.commit().surface_get_material(0)
	var out := tool.commit()
	out.surface_set_material(0,material)
	return out

static func colour(tool: SurfaceTool,shade: Color) -> void:
	tool.set_color(shade.srgb_to_linear())

# One triangle seen from the side that `out` points to.
static func tri(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,out: Vector3) -> void:
	var normal := (c-a).cross(b-a)
	if normal.dot(out)<0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	for p in [a,b,c]:
		tool.set_normal(normal.normalized())
		tool.add_vertex(p)

static func quad(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,out: Vector3) -> void:
	tri(tool,a,b,c,out)
	tri(tool,a,c,d,out)

# A box with its four long edges cut off, which catches the light like a drawing.
static func slab(tool: SurfaceTool,at: Vector3,size: Vector3,shade: Color,bevel := 0.05) -> void:
	var h := size/2
	var b := minf(bevel,minf(h.x,h.y)*0.8)
	var ring := [Vector2(-h.x+b,-h.y),Vector2(h.x-b,-h.y),Vector2(h.x,-h.y+b),Vector2(h.x,h.y-b),
		Vector2(h.x-b,h.y),Vector2(-h.x+b,h.y),Vector2(-h.x,h.y-b),Vector2(-h.x,-h.y+b)]
	for i in 8:
		var p: Vector2 = ring[i]
		var q: Vector2 = ring[(i+1)%8]
		var out := Vector3((p.x+q.x)/2,(p.y+q.y)/2,0)
		colour(tool,shade.lightened(0.12) if out.y>h.y*0.6 else (shade.darkened(0.18) if out.y< -h.y*0.6 else shade))
		quad(tool,at+Vector3(p.x,p.y,-h.z),at+Vector3(q.x,q.y,-h.z),at+Vector3(q.x,q.y,h.z),at+Vector3(p.x,p.y,h.z),out)
		for side in [-1.0,1.0]:
			colour(tool,shade)
			tri(tool,at+Vector3(0,0,h.z*side),at+Vector3(p.x,p.y,h.z*side),at+Vector3(q.x,q.y,h.z*side),Vector3(0,0,side))

# An eight-sided bar between two points, thinner at the far end if asked.
static func beam(tool: SurfaceTool,a: Vector3,b: Vector3,thick: float,shade: Color,end := -1.0) -> void:
	var along := (b-a).normalized()
	var u := along.cross(Vector3.BACK if absf(along.z)<0.9 else Vector3.UP).normalized()
	var v := along.cross(u)
	var last := thick if end<0 else end
	for i in 8:
		var p := u.rotated(along,TAU*(i-0.5)/8)/2/cos(PI/8)
		var q := u.rotated(along,TAU*(i+0.5)/8)/2/cos(PI/8)
		var out := p+q
		# Lighter on the sunny side and on top, as in the drawing.
		var tone := shade.lightened(0.1) if out.dot(Vector3(-0.5,0.8,0.3))>0.45 else (shade.darkened(0.14) if out.dot(Vector3(0.5,-0.8,0.2))>0.45 else shade)
		colour(tool,tone)
		quad(tool,a+p*thick,a+q*thick,b+q*last,b+p*last,out)
		colour(tool,shade)
		tri(tool,a,a+p*thick,a+q*thick,-along)
		tri(tool,b,b+p*last,b+q*last,along)

static func post(tool: SurfaceTool,from: float,to: float,low := 0.16,high := 0.12) -> void:
	beam(tool,Vector3(0,from,0),Vector3(0,to,0),low*2,STEEL,high*2)

static func collar(tool: SurfaceTool,y: float) -> void:
	beam(tool,Vector3(0,y-0.13,0),Vector3(0,y+0.13,0),0.5,DARK)

static func bolt(tool: SurfaceTool,at: Vector3) -> void:
	beam(tool,at-Vector3(0,0,0.02),at+Vector3(0,0,0.04),0.09,BOLT)

# Where the paint is gone: a little splinter.
static func chip(tool: SurfaceTool,at: Vector3,long: float,lean: float) -> void:
	var up := Vector3(sin(lean),cos(lean),0)*long/2
	var side := Vector3(cos(lean),-sin(lean),0)*long*0.16
	colour(tool,CHIP)
	quad(tool,at-up,at+side,at+up,at-side*0.5,Vector3.BACK)

static func base(tool: SurfaceTool,at: Vector3) -> void:
	slab(tool,at+Vector3(0,0.11,0),Vector3(0.7,0.26,0.62),STONE,0.05)
	slab(tool,at+Vector3(0,0.28,0),Vector3(0.56,0.12,0.5),DARK,0.03)
	for x in [-0.17,0.17]:
		for z in [-0.15,0.15]:
			beam(tool,at+Vector3(x,0.32,z),at+Vector3(x,0.42,z),0.09,BOLT)

static func disc(tool: SurfaceTool,at: Vector3,radius: float) -> void:
	for i in 12:
		var p := Vector3(cos(TAU*i/12),sin(TAU*i/12),0)*radius
		var q := Vector3(cos(TAU*(i+1)/12),sin(TAU*(i+1)/12),0)*radius
		tri(tool,at,at+p,at+q,Vector3.BACK)

# Three lamps in a dark case, each under its hood.
static func head(tool: SurfaceTool,at: Vector3) -> void:
	slab(tool,at,Vector3(0.54,HEAD,0.36),HOUSING,0.09)
	for y in [-HEAD/2+0.14,HEAD/2-0.14]:
		bolt(tool,at+Vector3(-0.3,y,0))
	for i in 3:
		var middle := at+Vector3(0,0.45-0.45*i,0.181)
		colour(tool,HOOD)
		disc(tool,middle,0.19)
		colour(tool,OFF[i])
		disc(tool,middle+Vector3(0,0,0.006),0.155)
		# The hood: over the top half, longest in the middle.
		for k in 8:
			var a := lerpf(-0.25,PI+0.25,k/8.0)
			var b := lerpf(-0.25,PI+0.25,(k+1)/8.0)
			var p := middle+Vector3(cos(a),sin(a),0)*0.215
			var q := middle+Vector3(cos(b),sin(b),0)*0.215
			var far_p := p+Vector3(0,0,0.11+0.2*maxf(0,sin(a)))
			var far_q := q+Vector3(0,0,0.11+0.2*maxf(0,sin(b)))
			var out := (p+q)/2-middle
			colour(tool,HOUSING.lightened(0.18))
			quad(tool,p,q,far_q,far_p,out)
			colour(tool,HOOD)
			quad(tool,p,q,far_q,far_p,-out)
