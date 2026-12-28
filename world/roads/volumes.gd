extends RefCounted
# Provisional masses on the blocks, and the closed row of buildings on the far side
# of the ring. They only say where something will stand: no architecture yet.
const Paving = preload("paving.gd")
const Relief = preload("relief.gd")
const Network = preload("network.gd")
const Plan = preload("../city_plan.gd")
const TINTS := [Color("adbac0"),Color("edd3aa"),Color("bfccc4"),Color("cf9279"),Color("99b7c4")]
const EDGE_TINTS := [Color("8897a3"),Color("a2adb6"),Color("94a0a8"),Color("7e8c98")]
const PLINTH := Color("526777")
const EDGE_PLINTH := Color("4a5a6a")
const FAR := Color("586470")
const MASS := [Color("687482"),Color("74808d"),Color("5f6c79")]
const FLOOR := 3.1
const TALL := {"Edifício Altino Arantes":34,"Edifício Itália":36,"Edifício Martinelli":24,"Edifício Copan":30,"Edifício da FIESP":18,"Conjunto Nacional":22}

var net: Network
var paving: Paving
var rng := RandomNumberGenerator.new()
var count := 0
# The horizon, which nobody reaches: [positions, normals, colours, UVs].
var horizon := [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
var ring := PackedVector2Array()

func _init(from: Paving) -> void:
	paving = from
	net = from.net
	rng.seed = 2503

func build() -> void:
	for b in net.blocks:
		if b.outside:
			perimeter(b.outline)
		else:
			fronts(b)

# --- blocks -----------------------------------------------------------------

func fronts(b: Dictionary) -> void:
	var outline: PackedVector2Array = b.outline
	var busy: Array[PackedVector2Array] = []
	for place: Array in Plan.PLACES:
		if place[1]=="axis" or not Geometry2D.is_point_in_polygon(Vector2(place[2],place[3]),outline):
			continue
		var half := Vector2(place[4],place[5])/2
		var at := Vector2(place[2],place[3])
		var lot := PackedVector2Array([at-half,at+Vector2(half.x,-half.y),at+half,at+Vector2(-half.x,half.y)])
		busy.append(lot)
		if place[1]=="site":
			box(lot,TALL.get(place[0],5),TINTS[1])
	for t in paving.taken+paving.under:
		if not Geometry2D.intersect_polygons(t,outline).is_empty():
			busy.append(t)
	if b.kind=="parque":
		return
	row(outline,busy)
	if b.area>9000:
		for inner: PackedVector2Array in Geometry2D.offset_polygon(outline,-34):
			row(inner,busy)

func row(outline: PackedVector2Array,busy: Array[PackedVector2Array]) -> void:
	var line := outline.duplicate()
	line.append(line[0])
	if Paving.area(outline)>0:
		line.reverse()
	var whole := Paving.Planner.total(line)
	var s := 2.0
	while s<whole-8:
		var wide := rng.randf_range(15,30)
		var placed := false
		for f: float in [1.0,0.6]:
			var w: float = minf(wide*f,whole-s-1)
			var a := Paving.Planner.at(line,s)
			var c := Paving.Planner.at(line,s+w)
			if w<8 or a.distance_to(c)<w-0.25:
				continue
			var along := (c-a).normalized()
			var into := along.orthogonal()
			if not Geometry2D.is_point_in_polygon((a+c)/2+into,outline):
				into = -into
			var deep := rng.randf_range(13,21)
			for d: float in [deep,deep*0.65]:
				var lot := PackedVector2Array([a+into*0.6,c+into*0.6,c+into*(0.6+d),a+into*(0.6+d)])
				if Geometry2D.clip_polygons(lot,outline).is_empty() and not busy.any(func(o): return not Geometry2D.intersect_polygons(lot,o).is_empty()):
					busy.append(lot)
					box(lot,floors((a+c)/2),TINTS[rng.randi()%TINTS.size()])
					placed = true
					break
			if placed:
				s += w+(5.0 if rng.randf()<0.15 else 0.05)
				break
		if not placed:
			s += 3

func floors(p: Vector2) -> int:
	# Tall in the Centro and on the Paulista, low in between.
	var near := clampf(1-p.distance_to(Vector2(60,-330))/650,0,1)
	if p.y>840:
		near = 0.8
	return int(lerpf(3,15,near)*rng.randf_range(0.7,1.35))+1

func box(lot: PackedVector2Array,levels: int,tint: Color) -> void:
	count += 1
	var middle := (lot[0]+lot[2])/2
	var low := INF
	var high := -INF
	for i in 4:
		for f: float in [0.0,0.5]:
			var p := lot[i].lerp(lot[(i+1)%4],f)
			var h := Relief.height(p.x,p.y)
			low = minf(low,h)
			high = maxf(high,h)
	var roof := high+levels*FLOOR
	for i in 4:
		var a := lot[i]
		var c := lot[(i+1)%4]
		wall(a,c,low-1,high+3.2,roof,PLINTH,tint,(a+c)/2-middle)
	paving.quad(Vector3(lot[0].x,roof,lot[0].y),Vector3(lot[1].x,roof,lot[1].y),Vector3(lot[2].x,roof,lot[2].y),Vector3(lot[3].x,roof,lot[3].y),tint,Vector3.UP)

func wall(a: Vector2,c: Vector2,foot: float,plinth: float,roof: float,dark: Color,tint: Color,out: Vector2) -> void:
	var up := Vector3(out.x,0,out.y)
	paving.quad(Vector3(a.x,foot,a.y),Vector3(c.x,foot,c.y),Vector3(c.x,plinth,c.y),Vector3(a.x,plinth,a.y),dark,up)
	paving.quad(Vector3(a.x,plinth,a.y),Vector3(c.x,plinth,c.y),Vector3(c.x,roof,c.y),Vector3(a.x,roof,a.y),tint,up)

# --- the edge of the world --------------------------------------------------

# One building against the next, all the way round, with their fronts on the line of
# the sidewalk: no street, passage or garage leads out.
func perimeter(outline: PackedVector2Array) -> void:
	var deep := PackedFloat32Array()
	deep.resize(outline.size())
	deep.fill(28)
	var back := Paving.inset(outline,deep)
	ring = back
	var size := outline.size()
	var i := 0
	while i<size:
		var j := i
		var wide := 0.0
		var want := rng.randf_range(20,34)
		while j<size and wide<want:
			wide += outline[j].distance_to(outline[(j+1)%size])
			j += 1
		var levels := rng.randi_range(6,11)
		var middle := outline[i].lerp(outline[j%size],0.5)
		if middle.y>900:
			levels = rng.randi_range(9,16)
		var tint: Color = EDGE_TINTS[rng.randi()%EDGE_TINTS.size()]
		var low := INF
		var high := -INF
		for k in range(i,j+1):
			for p in [outline[k%size],back[k%size]]:
				var h := Relief.height(p.x,p.y)
				low = minf(low,h)
				high = maxf(high,h)
		var roof := high+levels*3.4
		for k in range(i,j):
			var a := outline[k]
			var c := outline[(k+1)%size]
			var d := back[(k+1)%size]
			var e := back[k]
			wall(a,c,low-2,high+4,roof,EDGE_PLINTH,tint,a-e)
			wall(e,d,low-2,high+4,roof,EDGE_PLINTH,tint,e-a)
			paving.quad(Vector3(a.x,roof,a.y),Vector3(c.x,roof,c.y),Vector3(d.x,roof,d.y),Vector3(e.x,roof,e.y),tint,Vector3.UP)
		var first := outline[i]
		var last := outline[j%size]
		wall(first,back[i],low-2,high+4,roof,EDGE_PLINTH,tint,first-outline[(i+1)%size])
		wall(last,back[j%size],low-2,high+4,roof,EDGE_PLINTH,tint,last-outline[(j-1)%size])
		count += 1
		i = j
	scenery()

func far(a: Vector3,b: Vector3,c: Vector3,tint: Color,out: Vector3) -> void:
	if (c-a).cross(b-a).dot(out)<0:
		var t := b
		b = c
		c = t
	for p: Vector3 in [a,b,c]:
		horizon[0].append(p)
		horizon[1].append(out.normalized())
		horizon[2].append(tint)
		horizon[3].append(Vector2(p.x,p.z))

func scenery() -> void:
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i+1)%ring.size()]
		var p := a*(Plan.SCENIC_OUTER/maxf(absf(a.x),absf(a.y)))
		var q := b*(Plan.SCENIC_OUTER/maxf(absf(b.x),absf(b.y)))
		var ha := Relief.height(a.x,a.y)
		var hb := Relief.height(b.x,b.y)
		far(Vector3(a.x,ha,a.y),Vector3(b.x,hb,b.y),Vector3(q.x,hb-4,q.y),FAR,Vector3.UP)
		far(Vector3(a.x,ha,a.y),Vector3(q.x,hb-4,q.y),Vector3(p.x,ha-4,p.y),FAR,Vector3.UP)
	var s := -Plan.HALF+50
	while s<Plan.HALF:
		for side: Array in [[Vector2(s,-1220),Vector2(70,140),68.0],[Vector2(s,1220),Vector2(70,140),82.0],[Vector2(-1220,s),Vector2(140,70),62.0],[Vector2(1220,s),Vector2(140,70),62.0]]:
			var at: Vector2 = side[0]
			var half: Vector2 = side[1]/2
			var foot := Relief.height(at.x,at.y)-6
			var roof: float = foot+rng.randf_range(26,side[2])
			var tint: Color = MASS[rng.randi()%MASS.size()]
			var lot := [at-half,at+Vector2(half.x,-half.y),at+half,at+Vector2(-half.x,half.y)]
			for i in 4:
				var a: Vector2 = lot[i]
				var b: Vector2 = lot[(i+1)%4]
				var out := (a+b)/2-at
				far(Vector3(a.x,foot,a.y),Vector3(b.x,foot,b.y),Vector3(b.x,roof,b.y),tint,Vector3(out.x,0,out.y))
				far(Vector3(a.x,foot,a.y),Vector3(b.x,roof,b.y),Vector3(a.x,roof,a.y),tint,Vector3(out.x,0,out.y))
			far(Vector3(lot[0].x,roof,lot[0].y),Vector3(lot[1].x,roof,lot[1].y),Vector3(lot[2].x,roof,lot[2].y),tint,Vector3.UP)
			far(Vector3(lot[0].x,roof,lot[0].y),Vector3(lot[2].x,roof,lot[2].y),Vector3(lot[3].x,roof,lot[3].y),tint,Vector3.UP)
		s += 100
