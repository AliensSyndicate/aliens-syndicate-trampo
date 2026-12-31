extends Node3D
# The Estação da Luz, drawn and made solid here and not by the map generator: the brick
# building with its 50 m clock tower facing the Rua Mauá, behind it the iron train shed
# with a 39 m span over three tracks, some 50 m of open line, and a tunnel mouth at each
# end. A car gets to the pavement in front of the building and no further.
# Metres of the map. City_plan.gd keeps the lot free of everything else.
const Brush = preload("brush.gd")
const Train = preload("train.gd")
const People = preload("people.gd")
const Relief = preload("../roads/relief.gd")
const PAINT = preload("station.gdshader")
const BreakableProps = preload("../breakable_props.gd")
var breakable: BreakableProps
var paint: Material

# The floor of the station, a little over the highest ground of the lot.
const H := 0.7
const FOOT := -2.0
# Ends of the line: the faces of the two tunnel walls.
const WEST := -681.4
const EAST := -586.0
# Where the shed ends and the open line begins.
const SHED := -634.0
# The building: its front, its back.
const FRONT := -546.0
const BACK := -560.0
const X0 := -682.0
const X1 := -584.0
const TOWER := -633.0
# The shed, across: south, north.
const SOUTH := -562.0
const NORTH := -601.0
const EAVES := H+11.0
const RISE := 13.0
const TRACKS := [-569.25,-581.25,-593.25]
# The platforms, across.
const PLATFORMS := [[-567.0,-560.0],[-579.0,-571.5],[-591.0,-583.5],[-601.0,-595.5]]
const DECK := H+1.1

const BRICK := Color("b23f2b")
const BRICK_D := Color("8a2f24")
const CREAM := Color("e8c988")
const STONE := Color("c4a87c")
const SLATE := Color("4a4f70")
const IRON := Color("333749")
const RUST := Color("6e3f36")
const GLASS := Color("5578b8")
const WARM := Color("ffc75a")
const GREEN := Color("2f6158")
const DOOR := Color("5a3425")
# The old lamps of the pavement, and how far out they stand.
const LAMPS := [-663.0,-643.0,-623.0,-603.0]
const KERB := -535.5
const YELLOW := Color("ffc61a")
const PAVE := Color("b9a7ab")
const BALLAST := Color("8b7a78")

func _init(drawn := true,br: BreakableProps = null) -> void:
	breakable = br
	Relief.open()
	solid()
	if not drawn:
		if br:
			for x: float in LAMPS:
				br.register(Vector3(x,Relief.height(x,KERB),KERB),0.3,5.5,160.0,true,BreakableProps.Style.LAMP)
		return
	var material := ShaderMaterial.new()
	material.shader = PAINT
	paint = material
	var b := Brush.new()
	line(b)
	building(b)
	tower(b)
	marquee(b)
	forecourt(b)
	save(b,material)
	b = Brush.new()
	shed(b)
	open_line(b)
	mouths(b)
	save(b,material)
	add_child(Train.new(H+0.22,TRACKS,WEST,EAST,-649.0))
	add_child(People.new(DECK,H+7.0))
	label("ESTAÇÃO DA LUZ",Vector3(TOWER,H+8.6,FRONT+2.75),0.0,1.25,CREAM)

func save(b: Brush,material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = b.mesh(material)
	add_child(node)

func label(words: String,at: Vector3,turn: float,high: float,ink: Color) -> void:
	var text := TextMesh.new()
	text.text = words
	text.font_size = 64
	text.pixel_size = high/64
	text.depth = 0.08
	var paint := StandardMaterial3D.new()
	paint.albedo_color = ink
	paint.emission_enabled = true
	paint.emission = ink
	paint.emission_energy_multiplier = 0.5
	text.material = paint
	var node := MeshInstance3D.new()
	node.mesh = text
	node.position = at
	node.rotation.y = turn
	node.visibility_range_end = 220
	add_child(node)

# One block over everything that is the station, and the posts of the canopy.
func solid() -> void:
	var body := StaticBody3D.new()
	var parts := [[X0-0.6,X1+0.6,NORTH-2.6,FRONT+0.3]]
	for x: float in posts():
		parts.append([x-0.2,x+0.2,FRONT+2.8,FRONT+3.2])
	# Os postes da calçada só são parede onde não caem.
	for x: float in (LAMPS if not breakable else []):
		parts.append([x-0.3,x+0.3,KERB-0.3,KERB+0.3])
	for p: Array in parts:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(p[1]-p[0],12,p[3]-p[2])
		shape.position = Vector3((p[0]+p[1])/2,4,(p[2]+p[3])/2)
		body.add_child(shape)
	add_child(body)

static func posts() -> Array:
	var out := []
	for i in 6:
		out.append(TOWER-7.0-i*5.6)
		out.append(TOWER+7.0+i*5.6)
	return out

# --- the line ------------------------------------------------------------------

func line(b: Brush) -> void:
	b.box(WEST,EAST,FOOT,H,NORTH,SOUTH+2.0,BALLAST,Brush.GRAVEL)
	for z: float in TRACKS:
		var x := WEST+0.5
		while x<EAST:
			b.box(x,x+0.32,H,H+0.08,z-1.35,z+1.35,Color("5d4038"))
			x += 0.95
		for rail: float in [-0.8,0.8]:
			b.box(WEST,EAST,H+0.08,H+0.22,z+rail-0.07,z+rail+0.07,Color("b9b4c4"))
	for p: Array in PLATFORMS:
		b.box(WEST,EAST,H,DECK-0.18,p[0]+0.15,p[1]-0.15,STONE,Brush.STONE)
		b.box(WEST,EAST,DECK-0.18,DECK,p[0],p[1],PAVE,Brush.FLOOR)
		# The yellow strip along every edge that has a track.
		for edge: Array in [[p[0],1.0],[p[1],-1.0]]:
			if edge[0]!=-560.0 and edge[0]!=NORTH:
				b.box(WEST,EAST,DECK,DECK+0.02,minf(edge[0]+edge[1]*0.45,edge[0]+edge[1]*0.85),maxf(edge[0]+edge[1]*0.45,edge[0]+edge[1]*0.85),YELLOW)
	for p: Array in [PLATFORMS[1],PLATFORMS[2]]:
		var z: float = (p[0]+p[1])/2
		var x := WEST+7.0
		while x<EAST-3.0:
			lamp(b,Vector3(x,DECK,z),4.4)
			b.box(x+4.0,x+6.4,DECK+0.32,DECK+0.44,z-0.3,z+0.4,DOOR)
			b.box(x+4.0,x+6.4,DECK+0.42,DECK+0.98,z+0.3,z+0.4,DOOR)
			b.box(x+4.2,x+4.4,DECK,DECK+0.32,z-0.35,z+0.35,IRON)
			b.box(x+6.0,x+6.2,DECK,DECK+0.32,z-0.35,z+0.35,IRON)
			x += 12.0

# A green iron post with three globes.
func lamp(b: Brush,at: Vector3,high: float) -> void:
	b.turned(at,[[0.0,0.28],[0.5,0.14],[high,0.08]],8,GREEN)
	b.box(at.x-0.75,at.x+0.75,at.y+high-0.35,at.y+high-0.23,at.z-0.05,at.z+0.05,GREEN)
	for o: Vector3 in [Vector3(-0.75,high,0),Vector3(0,high+0.45,0),Vector3(0.75,high,0)]:
		b.ball(at+o,0.3,Color("fff1c4"),Brush.LIT)

# --- the building ---------------------------------------------------------------

# Arches below, pairs of windows above, between piers of stone, from x0 to x1.
func facade(b: Brush,x0: float,x1: float,z: float,out: Vector3) -> void:
	var many := maxi(1,roundi((x1-x0)/5.6))
	var bay := (x1-x0)/many
	for i in many:
		var x := x0+bay*(i+0.5)
		b.arch(Vector3(x,H,z),out,3.4,3.6,DOOR,Brush.PLAIN,CREAM,0.55)
		b.arch(Vector3(x,H+0.2,z+out.z*0.03),out,2.6,3.3,WARM,Brush.LIT,DOOR,0.12)
		b.box(x-0.07,x+0.07,H+0.2,H+4.6,z+out.z*0.05,z+out.z*0.16,DOOR)
		b.ball(Vector3(x,H+6.4,z+out.z*0.3),0.28,WARM,Brush.LIT)
		for s: float in [-1.05,1.05]:
			b.arch(Vector3(x+s,H+8.3,z),out,1.45,2.9,GLASS,Brush.GLASS,CREAM,0.3)
		b.box(x-2.1,x+2.1,H+8.0,H+8.3,z-0.1+out.z*0.25,z+0.1+out.z*0.25,CREAM)
	for i in many+1:
		var x := x0+bay*i
		b.box(x-0.45,x+0.45,H,H+14.0,z-0.2+out.z*0.1,z+0.2+out.z*0.1,CREAM,Brush.STONE)

func cornices(b: Brush,x0: float,x1: float,z0: float,z1: float,y: float) -> void:
	b.box(x0-0.5,x1+0.5,y,y+0.55,z0-0.5,z1+0.5,CREAM,Brush.STONE)
	b.box(x0-0.25,x1+0.25,y-0.35,y,z0-0.25,z1+0.25,STONE)

func balustrade(b: Brush,x0: float,x1: float,y: float,z: float) -> void:
	b.box(x0,x1,y+0.9,y+1.15,z-0.18,z+0.18,CREAM)
	var x := x0+0.3
	while x<x1:
		b.turned(Vector3(x,y,z),[[0.0,0.14],[0.35,0.2],[0.9,0.08]],6,CREAM)
		x += 0.75

func urn(b: Brush,at: Vector3) -> void:
	b.box(at.x-0.4,at.x+0.4,at.y,at.y+0.7,at.z-0.4,at.z+0.4,CREAM)
	b.ball(at+Vector3.UP*1.15,0.45,CREAM)
	b.turned(at+Vector3.UP*1.4,[[0.0,0.14],[0.7,0.0]],6,STONE)

func building(b: Brush) -> void:
	# The two wings.
	for wing: Array in [[X0+13.0,TOWER-5.5],[TOWER+5.5,X1-13.0]]:
		var a: float = wing[0]
		var z: float = wing[1]
		b.box(a,z,FOOT,H+14.0,BACK,FRONT,BRICK,Brush.BRICK)
		b.box(a,z,FOOT,H+0.9,FRONT,FRONT+0.25,STONE,Brush.STONE)
		facade(b,a,z,FRONT,Vector3.BACK)
		facade(b,a,z,BACK,Vector3.FORWARD)
		cornices(b,a,z,BACK,FRONT,H+7.0)
		cornices(b,a,z,BACK,FRONT,H+14.0)
		balustrade(b,a,z,H+14.55,FRONT)
		b.hip((a+z)/2,(FRONT+BACK)/2,H+14.55,z-a,FRONT-BACK-0.8,H+18.0,z-a-5.0,4.0,SLATE)
		var x := a
		while x<=z+0.1:
			urn(b,Vector3(x,H+14.55,FRONT))
			x += (z-a)/3.0
	# The pavilions at the corners, taller and a little forward.
	for x: float in [X0+6.5,X1-6.5]:
		var z0 := BACK-0.8
		var z1 := FRONT+1.2
		b.box(x-6.5,x+6.5,FOOT,H+17.5,z0,z1,BRICK,Brush.BRICK)
		b.box(x-6.6,x+6.6,FOOT,H+3.0,z0-0.1,z1+0.1,STONE,Brush.STONE)
		for s: float in [-1.0,1.0]:
			b.box(x+s*6.6-0.55,x+s*6.6+0.55,H,H+17.5,z1-0.9,z1+0.2,CREAM,Brush.STONE)
			b.box(x+s*6.6-0.55,x+s*6.6+0.55,H,H+17.5,z0-0.2,z0+0.9,CREAM,Brush.STONE)
		for face: Array in [[z1,Vector3.BACK],[z0,Vector3.FORWARD]]:
			var z: float = face[0]
			var out: Vector3 = face[1]
			b.arch(Vector3(x,H,z+out.z*0.12),out,4.2,3.4,WARM,Brush.LIT,CREAM,0.7)
			for s: float in [-2.3,2.3]:
				b.arch(Vector3(x+s,H+8.6,z),out,2.6,4.2,WARM,Brush.LIT,CREAM,0.55)
				b.box(x+s-0.06,x+s+0.06,H+8.6,H+14.0,z+out.z*0.05,z+out.z*0.15,DOOR)
		cornices(b,x-6.5,x+6.5,z0,z1,H+7.0)
		cornices(b,x-6.5,x+6.5,z0,z1,H+17.5)
		balustrade(b,x-6.5,x+6.5,H+18.05,z1)
		b.hip(x,(z0+z1)/2,H+18.05,11.6,z1-z0-1.4,H+25.5,4.0,4.0,SLATE)
		b.box(x-2.2,x+2.2,H+25.5,H+26.0,(z0+z1)/2-2.2,(z0+z1)/2+2.2,CREAM)
		b.turned(Vector3(x,H+26.0,(z0+z1)/2),[[0.0,0.5],[0.8,0.2],[2.6,0.0]],8,SLATE)
		b.box(x-1.3,x+1.3,H+18.05,H+21.2,z1-1.6,z1-0.4,CREAM,Brush.STONE)
		b.arch(Vector3(x,H+18.6,z1-0.4),Vector3.BACK,1.2,1.2,GLASS,Brush.GLASS,STONE,0.2)
		b.hip(x,z1-1.0,H+21.2,3.0,1.6,H+22.8,0.2,0.2,SLATE)
		for sx: float in [-6.5,6.5]:
			for z: float in [z0,z1]:
				urn(b,Vector3(x+sx,H+18.05,z))

func clock(b: Brush,at: Vector3,out: Vector3) -> void:
	var side := Vector3.UP.cross(out)
	var p := func(a: float,r: float,d: float) -> Vector3: return at+side*sin(a)*r+Vector3.UP*cos(a)*r+out*d
	for i in 24:
		var a := TAU*i/24
		var c := TAU*(i+1)/24
		b.triangle(at+out*0.25,p.call(a,2.7,0.25),p.call(c,2.7,0.25),out,Color("fff6e0"),Brush.LIT)
		b.quad(p.call(a,2.7,0.35),p.call(a,3.15,0.35),p.call(c,3.15,0.35),p.call(c,2.7,0.35),out,CREAM)
	for i in 12:
		var a := TAU*i/12
		b.beam(p.call(a,2.0,0.3),p.call(a,2.5,0.3),0.16 if i%3 else 0.28,IRON)
	b.beam(at+out*0.36,p.call(TAU*10/12.0,1.5,0.36),0.24,IRON)
	b.beam(at+out*0.4,p.call(TAU*2/12.0,2.2,0.4),0.16,IRON)

# 50 m to the tip, the clock faces about 6 m across.
func tower(b: Brush) -> void:
	var x := TOWER
	var z0 := FRONT-9.0
	var z1 := FRONT+2.0
	var mid := (z0+z1)/2
	b.box(x-5.5,x+5.5,FOOT,H+33.0,z0,z1,BRICK,Brush.BRICK)
	for sx: float in [-5.3,5.3]:
		for z: float in [z0+0.2,z1-0.2]:
			b.box(x+sx-0.6,x+sx+0.6,FOOT,H+33.0,z-0.6,z+0.6,CREAM,Brush.STONE)
	# The entrance.
	b.arch(Vector3(x,H,z1+0.1),Vector3.BACK,6.0,5.0,Color("2a2440"),Brush.PLAIN,CREAM,1.1)
	for s: float in [-2.0,0.0,2.0]:
		b.box(x+s-0.08,x+s+0.08,H,H+7.0,z1+0.17,z1+0.3,IRON)
	b.box(x-3.0,x+3.0,H+4.9,H+5.15,z1+0.17,z1+0.3,IRON)
	b.arch(Vector3(x,H+0.1,z1+0.14),Vector3.BACK,3.0,2.6,WARM,Brush.LIT)
	for s: float in [-2.6,0.0,2.6]:
		b.box(x+s-0.35,x+s+0.35,H+10.5,H+21.0,z1,z1+0.3,CREAM,Brush.STONE)
	for s: float in [-1.3,1.3]:
		b.arch(Vector3(x+s,H+11.0,z1),Vector3.BACK,1.6,6.0,GLASS,Brush.GLASS,CREAM,0.25)
	for s: float in [-2.6,0.0,2.6]:
		b.arch(Vector3(x+s,H+21.8,z1),Vector3.BACK,1.7,1.6,GLASS,Brush.GLASS,CREAM,0.35)
	for y: float in [9.5,21.0,25.0,33.0]:
		cornices(b,x-5.5,x+5.5,z0,z1,H+y)
	for face: Array in [[Vector3(x,0,z1),Vector3.BACK],[Vector3(x,0,z0),Vector3.FORWARD],[Vector3(x+5.5,0,mid),Vector3.RIGHT],[Vector3(x-5.5,0,mid),Vector3.LEFT]]:
		clock(b,face[0]+Vector3.UP*(H+29.2)+face[1]*0.1,face[1])
	# The belfry.
	b.box(x-4.2,x+4.2,H+33.55,H+40.0,mid-4.2,mid+4.2,BRICK,Brush.BRICK)
	for face: Array in [[Vector3(x,0,mid+4.2),Vector3.BACK],[Vector3(x,0,mid-4.2),Vector3.FORWARD],[Vector3(x+4.2,0,mid),Vector3.RIGHT],[Vector3(x-4.2,0,mid),Vector3.LEFT]]:
		var at: Vector3 = face[0]+Vector3.UP*(H+34.2)
		b.arch(at,face[1],3.2,3.0,Color("2a2440"),Brush.PLAIN,CREAM,0.6)
		b.turned(at+face[1]*0.3+Vector3.UP*2.0,[[0.0,0.85],[0.4,0.6],[1.3,0.35],[1.5,0.0]],8,Color("c9912f"))
	for sx: float in [-4.2,4.2]:
		for sz: float in [-4.2,4.2]:
			b.box(x+sx-0.55,x+sx+0.55,H+33.55,H+40.0,mid+sz-0.55,mid+sz+0.55,CREAM,Brush.STONE)
			urn(b,Vector3(x+sx*1.3,H+33.55,mid+sz*1.3))
	cornices(b,x-4.2,x+4.2,mid-4.2,mid+4.2,H+40.0)
	b.hip(x,mid,H+40.55,8.6,8.6,H+46.0,2.4,2.4,SLATE)
	b.box(x-1.4,x+1.4,H+46.0,H+46.4,mid-1.4,mid+1.4,CREAM)
	b.turned(Vector3(x,H+46.4,mid),[[0.0,0.6],[0.7,0.18],[3.6,0.02]],8,Color("c9912f"))

# The iron canopy over the pavement, on both sides of the tower.
func marquee(b: Brush) -> void:
	for x: float in posts():
		b.turned(Vector3(x,H-0.4,FRONT+3.0),[[0.0,0.3],[0.9,0.16],[6.3,0.11]],8,IRON)
		b.beam(Vector3(x,H+5.0,FRONT+3.0),Vector3(x,H+6.3,FRONT+1.6),0.14,IRON)
		for s: float in [-1.3,1.3]:
			b.beam(Vector3(x,H+5.0,FRONT+3.0),Vector3(x+s,H+6.3,FRONT+3.0),0.14,IRON)
		b.ball(Vector3(x,H+5.4,FRONT+1.5),0.35,Color("ffe39a"),Brush.LIT)
	for wing: Array in [[TOWER-37.0,TOWER-5.8],[TOWER+5.8,TOWER+37.0]]:
		b.box(wing[0],wing[1],H+6.3,H+6.55,FRONT,FRONT+3.4,IRON)
		b.box(wing[0],wing[1],H+7.05,H+7.2,FRONT+3.2,FRONT+3.4,IRON)
		var x: float = wing[0]
		while x<wing[1]-0.5:
			b.beam(Vector3(x,H+6.5,FRONT+3.3),Vector3(x+0.7,H+7.1,FRONT+3.3),0.08,IRON)
			b.beam(Vector3(x+0.7,H+7.1,FRONT+3.3),Vector3(x+1.4,H+6.5,FRONT+3.3),0.08,IRON)
			x += 1.4
	b.box(TOWER-5.8,TOWER+5.8,H+7.9,H+9.35,FRONT+2.4,FRONT+2.7,GREEN)
	for s: float in [-5.4,5.4]:
		b.beam(Vector3(TOWER+s,H+7.9,FRONT+2.5),Vector3(TOWER+s,H+7.0,FRONT+2.0),0.25,IRON)

# Old lamps between the canopy and the street.
func forecourt(b: Brush) -> void:
	for x: float in LAMPS:
		var at := Vector3(x,Relief.height(x,KERB),KERB)
		if not breakable:
			lamp(b,at,5.0)
			continue
		var one := Brush.new()
		lamp(one,Vector3.ZERO,5.0)
		var node := MeshInstance3D.new()
		node.mesh = one.mesh(paint)
		node.position = at
		add_child(node)
		breakable.register(at,0.3,5.5,160.0,true,BreakableProps.Style.LAMP).nodes.append(node)

# --- the train shed ---------------------------------------------------------------

# A point of the arch of the roof, t from 0 (south) to 1 (north).
func roof(x: float,t: float,under := 0.0) -> Vector3:
	var a := PI*t
	var half := (SOUTH-NORTH)/2
	return Vector3(x,EAVES+sin(a)*(RISE-under),(SOUTH+NORTH)/2+cos(a)*(half-under))

func shed(b: Brush) -> void:
	const PARTS := 18
	for i in PARTS:
		var t0 := float(i)/PARTS
		var t1 := float(i+1)/PARTS
		var out := (roof(0,(t0+t1)/2)-Vector3(0,EAVES-4,(SOUTH+NORTH)/2)).normalized()
		var light := i>=7 and i<=10
		b.quad(roof(WEST,t0),roof(SHED,t0),roof(SHED,t1),roof(WEST,t1),out,Color("a9cdf5") if light else SLATE,Brush.GLASS if light else Brush.ROOF)
	# Iron ribs, every 6 m, and the two ridges of the skylight.
	var x := WEST+0.3
	while x<=SHED:
		for i in PARTS:
			var a := roof(x,float(i)/PARTS,0.35)
			var c := roof(x,float(i+1)/PARTS,0.35)
			var d := roof(x,float(i)/PARTS,1.5)
			var e := roof(x,float(i+1)/PARTS,1.5)
			b.beam(a,c,0.3,IRON)
			b.beam(d,e,0.22,IRON)
			b.beam(a,e,0.12,IRON)
			b.beam(d,a,0.12,IRON)
		# Columns between the tracks and at the walls.
		for z: float in [SOUTH-0.3,-575.25,-587.25,NORTH+0.4]:
			var top := EAVES+sin(acos((z-(SOUTH+NORTH)/2)/((SOUTH-NORTH)/2+0.01)))*(RISE-1.5) if z!=SOUTH-0.3 and z!=NORTH+0.4 else EAVES
			if top==EAVES:
				b.turned(Vector3(x,DECK,z),[[0.0,0.4],[0.8,0.22],[EAVES-DECK,0.2]],8,IRON)
		x += 5.95
	for t: float in [7.0/PARTS,11.0/PARTS]:
		b.beam(roof(WEST,t),roof(SHED,t),0.4,IRON)
	for z: float in [SOUTH,NORTH]:
		b.box(WEST,SHED,EAVES-0.5,EAVES+0.2,z-0.25,z+0.25,IRON)
	# The north wall, with windows to the Pinacoteca and arches inside.
	b.box(WEST,SHED,FOOT,EAVES-0.5,NORTH-1.6,NORTH,BRICK,Brush.BRICK)
	x = WEST+4.0
	while x<SHED-2.0:
		for face: Array in [[NORTH-1.6,Vector3.FORWARD],[NORTH,Vector3.BACK]]:
			b.arch(Vector3(x,DECK+0.4,face[0]),face[1],3.0,3.2,GLASS,Brush.GLASS,CREAM,0.5)
			b.arch(Vector3(x,DECK+6.2,face[0]),face[1],1.8,1.4,GLASS,Brush.GLASS,CREAM,0.35)
		x += 5.95
	cornices(b,WEST,SHED,NORTH-1.6,NORTH,EAVES-1.0)
	gable(b,SHED,1.0)
	gable(b,WEST,-1.0)
	# The footbridge over the lines.
	var deck := H+7.0
	b.box(-659.0,-655.0,deck-0.4,deck,NORTH,SOUTH+2.0,IRON)
	for at: float in [-658.8,-655.2]:
		b.box(at-0.12,at+0.12,deck+1.3,deck+1.55,NORTH,SOUTH+2.0,IRON)
		var z := NORTH
		while z<SOUTH:
			b.beam(Vector3(at,deck,z),Vector3(at,deck+1.4,z+1.9),0.12,IRON)
			b.beam(Vector3(at,deck+1.4,z),Vector3(at,deck,z+1.9),0.12,IRON)
			b.beam(Vector3(at,deck,z),Vector3(at,deck+1.4,z),0.16,IRON)
			z += 1.9

# The glazed arch that closes an end of the shed, over an iron lattice girder.
func gable(b: Brush,x: float,way: float) -> void:
	var out := Vector3(way,0,0)
	const PARTS := 24
	for i in PARTS:
		var a := roof(x,float(i)/PARTS,0.2)
		var c := roof(x,float(i+1)/PARTS,0.2)
		b.quad(Vector3(x,EAVES,a.z),Vector3(x,EAVES,c.z),c,a,out,GLASS,Brush.GLASS)
		var o := roof(x+way*0.25,float(i)/PARTS,-0.5)
		var p := roof(x+way*0.25,float(i+1)/PARTS,-0.5)
		var q := roof(x+way*0.25,float(i)/PARTS,0.9)
		var r := roof(x+way*0.25,float(i+1)/PARTS,0.9)
		b.beam(o,p,0.55,RUST)
		b.beam(q,r,0.4,RUST)
		b.beam(q,o,0.22,RUST)
		b.beam(o,r,0.22,RUST)
	for t: float in [0.15,0.27,0.39,0.5,0.61,0.73,0.85]:
		var top := roof(x+way*0.15,t,0.5)
		b.beam(Vector3(top.x,EAVES,top.z),top,0.3,RUST)
	var low := EAVES-2.6
	for y: float in [low,EAVES]:
		b.box(x-0.3+way*0.2,x+0.3+way*0.2,y-0.25,y+0.25,NORTH-0.5,SOUTH+0.5,RUST)
	var z := NORTH
	while z<SOUTH-1.0:
		var next := minf(z+3.25,SOUTH)
		b.beam(Vector3(x+way*0.2,low,z),Vector3(x+way*0.2,EAVES,next),0.28,RUST)
		b.beam(Vector3(x+way*0.2,EAVES,z),Vector3(x+way*0.2,low,next),0.28,RUST)
		b.beam(Vector3(x+way*0.2,low,z),Vector3(x+way*0.2,EAVES,z),0.34,RUST)
		z += 3.25
	for at: float in [NORTH,SOUTH]:
		b.box(x-0.45,x+0.45,DECK,EAVES,at-0.45,at+0.45,RUST)

# --- the open line and the tunnels --------------------------------------------------

func railing(b: Brush,x0: float,x1: float,y: float,z: float) -> void:
	b.box(x0,x1,y+1.0,y+1.14,z-0.08,z+0.08,GREEN)
	b.box(x0,x1,y+0.15,y+0.25,z-0.06,z+0.06,GREEN)
	var x := x0
	while x<x1-0.9:
		b.beam(Vector3(x,y,z),Vector3(x,y+1.1,z),0.14,GREEN)
		b.beam(Vector3(x,y+0.2,z),Vector3(x+1.2,y+1.0,z),0.07,GREEN)
		b.beam(Vector3(x,y+1.0,z),Vector3(x+1.2,y+0.2,z),0.07,GREEN)
		x += 1.2

# The retaining wall of brick arches on the north side of the open line.
func open_line(b: Brush) -> void:
	var top := H+5.5
	b.box(SHED,EAST,FOOT,top,NORTH-1.6,NORTH,BRICK,Brush.BRICK)
	var x := SHED+3.5
	while x<EAST-2.0:
		b.arch(Vector3(x,DECK,NORTH),Vector3.BACK,3.8,1.8,BRICK_D,Brush.BRICK,CREAM,0.5)
		b.arch(Vector3(x,DECK,NORTH-1.6),Vector3.FORWARD,3.8,1.8,BRICK_D,Brush.BRICK,CREAM,0.5)
		x += 5.8
	cornices(b,SHED,EAST,NORTH-1.6,NORTH,top)
	railing(b,SHED,EAST,top+0.55,NORTH-0.8)
	b.box(EAST,X1,FOOT,H,BACK-2.0,BACK,STONE)

# A wall across the line with a dark arch for each track: the train goes in and is gone.
func mouths(b: Brush) -> void:
	for end: Array in [[EAST,-1.0,H+9.0,EAST+3.6],[WEST,1.0,EAVES-2.6,X0-0.6]]:
		var x: float = end[0]
		var out := Vector3(end[1],0,0)
		var top: float = end[2]
		b.box(minf(x,end[3]),maxf(x,end[3]),FOOT,top,NORTH-1.6,BACK,BRICK,Brush.BRICK)
		for z: float in TRACKS:
			b.arch(Vector3(x,H,z),out,5.4,3.9,Color.BLACK,Brush.DARK,CREAM,0.85)
		cornices(b,minf(x,end[3]),maxf(x,end[3]),NORTH-1.6,BACK,top)
	railing(b,EAST,EAST+3.6,H+9.55,NORTH-0.8)
	b.box(EAST-0.1,EAST+0.1,H+10.5,H+10.65,NORTH-0.8,BACK,GREEN)
	var z := NORTH-0.8
	while z<BACK:
		b.beam(Vector3(EAST,H+9.55,z),Vector3(EAST,H+10.6,z),0.14,GREEN)
		z += 1.2
	# The ring side of the western wall: windows to the street.
	z = NORTH+3.0
	while z<SOUTH:
		b.arch(Vector3(X0-0.6,H+1.2,z),Vector3.LEFT,3.0,3.4,GLASS,Brush.GLASS,CREAM,0.5)
		b.arch(Vector3(EAST+3.6,H+1.2,z),Vector3.RIGHT,3.0,3.4,GLASS,Brush.GLASS,CREAM,0.5)
		z += 5.6
