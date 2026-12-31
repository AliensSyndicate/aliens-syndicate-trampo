extends Node3D
# O que se vê e o que segura o carro no Parque Ibirapuera: grade com portões abertos,
# lago cercado, Oca, Auditório, marquise, obelisco, ponte, fonte, cisnes e ciclovia.
# Um servidor não tem tela: recebe só os corpos.
const Layout = preload("layout.gd")
const Relief = preload("../city_relief.gd")
const Network = preload("../roads/network.gd")
const Sector = preload("../roads/sector.gd")
const Plan = preload("../city_plan.gd")
# A mesma camada dos troncos, em que os carros batem.
const SOLID := 64
const SEEN := 420.0

const IRON := Color("24332b")
const WHITE := Color("ece7e2")
const SHADE := Color("c9c2c4")
const RED := Color("d5181c")
const GLASS := Color("1d2630")
const STONE := Color("d9cdb4")
const PATH_RED := Color("a63a3c")
const WATER := Color(0.08,0.42,0.68)

var body: StaticBody3D
var st: SurfaceTool
var paint: StandardMaterial3D
var water: StandardMaterial3D
var drawn := true
var swans: Array[Node3D] = []
var jets: Array[Node3D] = []
var clock := 0.0

func _init(seen := true) -> void:
	drawn = seen
	body = StaticBody3D.new()
	body.collision_layer = SOLID
	body.collision_mask = 0
	add_child(body)
	paint = StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.75
	paint.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	water = StandardMaterial3D.new()
	water.albedo_color = WATER
	water.roughness = 0.08
	water.metallic = 0.3
	water.cull_mode = BaseMaterial3D.CULL_DISABLED
	var outline := Layout.outline(load(Network.HERE))
	if outline.is_empty():
		return
	survey()
	park_fence(outline)
	lake()
	oca()
	auditorio()
	marquise()
	obelisco()
	if not drawn:
		set_process(false)
		return
	cycle_path()
	bridge()
	fountain()
	birds()

# --- formas ------------------------------------------------------------------

# O chão é de triângulos grandes e entre os cantos deles não é bem o relevo: o que se
# deita sobre ele mede a altura neles.
const BUCKET := 8.0
static var soil := {}

static func survey() -> void:
	if not soil.is_empty():
		return
	var low := Plan.sector(Vector3(Layout.BOX.position.x,0,Layout.BOX.position.y))
	var high := Plan.sector(Vector3(Layout.BOX.end.x,0,Layout.BOX.end.y))
	for x in range(low.x,high.x+1):
		for z in range(low.y,high.y+1):
			var sector: Sector = load(Sector.file(Vector2i(x,z)))
			var p := sector.ground.get_faces()
			for i in range(0,p.size(),3):
				var box := Rect2(p[i].x,p[i].z,0,0).expand(Vector2(p[i+1].x,p[i+1].z)).expand(Vector2(p[i+2].x,p[i+2].z))
				if not box.intersects(Layout.BOX):
					continue
				for u in range(floori(box.position.x/BUCKET),floori(box.end.x/BUCKET)+1):
					for v in range(floori(box.position.y/BUCKET),floori(box.end.y/BUCKET)+1):
						soil.get_or_add(Vector2i(u,v),[]).append([p[i],p[i+1],p[i+2]])

static func height(at: Vector2) -> float:
	var best := -INF
	for t: Array in soil.get(Vector2i((at/BUCKET).floor()),[]):
		var a: Vector3 = t[0]
		var u := Vector2(t[1].x-a.x,t[1].z-a.z)
		var v := Vector2(t[2].x-a.x,t[2].z-a.z)
		var whole := u.cross(v)
		if absf(whole)<1e-6:
			continue
		var w := at-Vector2(a.x,a.z)
		var k := w.cross(v)/whole
		var l := u.cross(w)/whole
		if k>-1e-4 and l>-1e-4 and k+l<1.0001:
			best = maxf(best,a.y+(t[1].y-a.y)*k+(t[2].y-a.y)*l)
	return best if best>-INF else Relief.terrain(at.x,at.y)

static func foot(p: Vector2,lift := 0.0) -> Vector3:
	return Vector3(p.x,height(p)+lift,p.y)

func tri(a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	for p: Vector3 in [a,b,c]:
		st.set_color(color)
		st.set_normal(n)
		st.add_vertex(p)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	tri(a,b,c,color)
	tri(a,c,d,color)

func box(center: Vector3,size: Vector3,color: Color,turn := Basis.IDENTITY) -> void:
	var h := size/2
	var c := func(x: float,y: float,z: float) -> Vector3: return center+turn*(Vector3(x,y,z)*h)
	for f: Array in [[[-1,1,1],[1,1,1],[1,1,-1],[-1,1,-1]],[[-1,-1,1],[1,-1,1],[1,1,1],[-1,1,1]],
			[[1,-1,-1],[-1,-1,-1],[-1,1,-1],[1,1,-1]],[[1,-1,1],[1,-1,-1],[1,1,-1],[1,1,1]],[[-1,-1,-1],[-1,-1,1],[-1,1,1],[-1,1,-1]]]:
		var p := f.map(func(v: Array) -> Vector3: return c.call(v[0],v[1],v[2]))
		quad(p[0],p[1],p[2],p[3],color)

func begin() -> void:
	if not drawn:
		return
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func commit(seen := SEEN,shadows := true,material: Material = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	st.set_material(material if material else paint)
	node.mesh = st.commit()
	node.visibility_range_end = seen+node.mesh.get_aabb().size.length()/2
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func solid(shape: Shape3D,at: Vector3,turn := Basis.IDENTITY) -> void:
	var part := CollisionShape3D.new()
	part.shape = shape
	part.transform = Transform3D(turn,at)
	body.add_child(part)

func solid_box(center: Vector3,size: Vector3,turn := Basis.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	solid(shape,center,turn)

func solid_post(at: Vector2,radius: float,height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	solid(shape,foot(at,height/2))

# --- as grades ---------------------------------------------------------------

# Um trecho reto de grade de ferro, acompanhando o chão.
func rail(a: Vector2,b: Vector2,high: float) -> void:
	var from := foot(a)
	var to := foot(b)
	var way := to-from
	var turn := Basis.looking_at(way.normalized(),Vector3.UP)
	var middle := (from+to)/2
	solid_box(middle+Vector3.UP*high/2,Vector3(0.25,high,way.length()),turn)
	if not drawn:
		return
	for y: float in [0.25,high-0.15]:
		box(middle+Vector3.UP*y,Vector3(0.07,0.09,way.length()),IRON,turn)
	var bars := maxi(1,int(way.length()/0.55))
	for i in bars:
		var p := from.lerp(to,(i+0.5)/bars)
		box(p+Vector3.UP*high/2,Vector3(0.05,high,0.05),IRON,turn)

# Grade em toda a volta, com um portão aberto a cada tanto.
func park_fence(outline: PackedVector2Array) -> void:
	var inner := Geometry2D.offset_polygon(outline,-Layout.FENCE_IN)
	if inner.is_empty():
		return
	var line: PackedVector2Array = inner[0]
	line.append(line[0])
	var total := 0.0
	for i in line.size()-1:
		total += line[i].distance_to(line[i+1])
	var cycles := maxi(1,roundi(total/(Layout.FENCE_RUN+Layout.GATE)))
	var cycle := total/cycles
	var run := cycle-Layout.GATE
	var at_length := func(d: float) -> Vector2:
		var left := d
		for i in line.size()-1:
			var length := line[i].distance_to(line[i+1])
			if left<=length:
				return line[i].lerp(line[i+1],left/length)
			left -= length
		return line[-1]
	for k in cycles:
		begin()
		var start := k*cycle
		var d := 0.0
		while d<run-0.01:
			var next := minf(d+2.75,run)
			var a: Vector2 = at_length.call(start+d)
			var b: Vector2 = at_length.call(start+next)
			if a.distance_to(b)>0.1:
				rail(a,b,1.7)
			d = next
		# Pilares do portão, com as folhas abertas para dentro.
		for end: float in [run,cycle]:
			var p: Vector2 = at_length.call(start+end if end<cycle else fposmod(start+end,total))
			solid_post(p,0.3,2.4)
			if drawn:
				box(foot(p,1.2),Vector3(0.55,2.4,0.55),IRON)
				box(foot(p,2.5),Vector3(0.75,0.22,0.75),STONE)
				var q: Vector2 = at_length.call(fposmod(start+end+(1.0 if end==run else -1.0),total))
				var inward := (q-p).normalized().orthogonal()
				if not Geometry2D.is_point_in_polygon(p+inward*2,outline):
					inward = -inward
				var turn := Basis.looking_at(Vector3(inward.x,0,inward.y),Vector3.UP)
				var mid := p+inward*2.0
				for y: float in [0.25,1.55]:
					box(foot(mid,y),Vector3(0.07,0.09,3.4),IRON,turn)
				for i in 7:
					box(foot(p+inward*(0.5+i*0.5),0.9),Vector3(0.05,1.6,0.05),IRON,turn)
		if drawn:
			commit(160.0,false)

# --- o lago ------------------------------------------------------------------

func lake() -> void:
	var line := Layout.shore(0.0,48)
	begin()
	for i in line.size():
		rail(line[i],line[(i+1)%line.size()],1.1)
	if not drawn:
		return
	commit(220.0,false)
	begin()
	# A água em anéis, deitada sobre o chão.
	line = Layout.shore(0.0,96)
	const RINGS := 24
	for r in RINGS:
		for i in line.size():
			var j := (i+1)%line.size()
			var a := foot(Layout.LAKE.lerp(line[i],float(r)/RINGS),0.14)
			var b := foot(Layout.LAKE.lerp(line[i],float(r+1)/RINGS),0.14)
			var c := foot(Layout.LAKE.lerp(line[j],float(r+1)/RINGS),0.14)
			var d := foot(Layout.LAKE.lerp(line[j],float(r)/RINGS),0.14)
			quad(a,b,c,d,WATER)
	commit(SEEN,false,water)

func cycle_path() -> void:
	begin()
	var inside := Layout.shore(Layout.CYCLE-Layout.CYCLE_WIDTH/2,192)
	var outside := Layout.shore(Layout.CYCLE+Layout.CYCLE_WIDTH/2,192)
	var middle := Layout.shore(Layout.CYCLE,192)
	for i in inside.size():
		var j := (i+1)%inside.size()
		for k in 4:
			var a := k/4.0
			var b := (k+1)/4.0
			quad(foot(inside[i].lerp(outside[i],a),0.09),foot(inside[i].lerp(outside[i],b),0.09),
				foot(inside[j].lerp(outside[j],b),0.09),foot(inside[j].lerp(outside[j],a),0.09),PATH_RED)
		if i%4<2:
			var side := (middle[j]-middle[i]).normalized().orthogonal()*0.09
			quad(foot(middle[i]-side,0.12),foot(middle[i]+side,0.12),foot(middle[j]+side,0.12),foot(middle[j]-side,0.12),WHITE)
	commit(200.0,false)

# A ponte em arco, só de enfeite: fica dentro da grade do lago.
func bridge() -> void:
	begin()
	var z := Layout.LAKE.y+14.0
	var from := Layout.LAKE.x-Layout.LAKE_RADII.x+1.0
	var to := Layout.LAKE.x+Layout.LAKE_RADII.x-1.0
	var level := Relief.terrain(Layout.LAKE.x,z)
	const PIECES := 24
	var deck := func(t: float,dz: float,lift: float) -> Vector3:
		var x := lerpf(from,to,t)
		return Vector3(x,lerpf(Relief.terrain(x,z),level,sin(PI*t))+0.3+sin(PI*t)*2.2+lift,z+dz)
	for i in PIECES:
		var a := float(i)/PIECES
		var b := float(i+1)/PIECES
		quad(deck.call(a,-2.0,0.0),deck.call(a,2.0,0.0),deck.call(b,2.0,0.0),deck.call(b,-2.0,0.0),STONE)
		for dz: float in [-2.0,2.0]:
			quad(deck.call(a,dz,-0.55),deck.call(b,dz,-0.55),deck.call(b,dz,0.0),deck.call(a,dz,0.0),SHADE)
			quad(deck.call(a,dz,0.95),deck.call(b,dz,0.95),deck.call(b,dz,1.08),deck.call(a,dz,1.08),WHITE)
			box(deck.call(a,dz,0.5),Vector3(0.1,1.0,0.1),WHITE)
	for t: float in [0.3,0.7]:
		var top: Vector3 = deck.call(t,0.0,-0.5)
		box(Vector3(top.x,(top.y+level)/2,z),Vector3(1.6,maxf(0.4,top.y-level),3.2),SHADE)
	commit()

func fountain() -> void:
	var at := foot(Layout.LAKE+Vector2(6,-26),0.1)
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Color(0.92,0.97,1.0,0.7)
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.emission_enabled = true
	foam.emission = Color(0.5,0.6,0.7)
	foam.emission_energy_multiplier = 0.4
	for k in 9:
		var mesh := CylinderMesh.new()
		var high := 12.0 if k==0 else 4.5
		mesh.height = high
		mesh.bottom_radius = 0.55 if k==0 else 0.3
		mesh.top_radius = 0.08
		mesh.radial_segments = 7
		mesh.rings = 1
		mesh.material = foam
		var jet := MeshInstance3D.new()
		jet.mesh = mesh
		var away := Vector3.ZERO if k==0 else Vector3(cos(k*TAU/8),0,sin(k*TAU/8))*2.6
		jet.position = at+away+Vector3.UP*high/2
		jet.set_meta("high",high)
		jet.set_meta("foot",at.y)
		if k>0:
			jet.rotation = Vector3(away.z,0,-away.x)*0.14
		jet.visibility_range_end = 320.0
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(jet)
		jets.append(jet)

# Cisnes negros, de bico vermelho.
func birds() -> void:
	for k in 4:
		var swan := Node3D.new()
		var holder := st
		begin()
		var black := Color("17161a")
		box(Vector3(0,0.35,0),Vector3(0.75,0.5,1.25),black)
		box(Vector3(0,0.62,0.55),Vector3(0.45,0.3,0.45),black,Basis(Vector3.RIGHT,0.5))
		box(Vector3(0,0.95,-0.55),Vector3(0.18,0.95,0.18),black,Basis(Vector3.RIGHT,-0.2))
		box(Vector3(0,1.45,-0.72),Vector3(0.24,0.22,0.38),black)
		box(Vector3(0,1.42,-1.0),Vector3(0.11,0.11,0.24),RED)
		st.set_material(paint)
		var mesh := MeshInstance3D.new()
		mesh.mesh = st.commit()
		mesh.visibility_range_end = 140.0
		swan.add_child(mesh)
		add_child(swan)
		swan.set_meta("turn",k*TAU/4)
		swans.append(swan)
		st = holder
	_process(0.0)

# --- as construções -----------------------------------------------------------

func oca() -> void:
	var at := foot(Layout.OCA)
	var radius := Layout.OCA_RADIUS
	const HIGH := 12.0
	var shape := CylinderShape3D.new()
	shape.radius = radius-1.0
	shape.height = 8.0
	solid(shape,at+Vector3.UP*3.0)
	if not drawn:
		return
	begin()
	const AROUND := 40
	const UP := 8
	var point := func(i: int,k: int) -> Vector3:
		var a := TAU*i/AROUND
		var t := PI/2*k/UP
		var p := Layout.OCA+Vector2(cos(a),sin(a))*radius*cos(t)
		return Vector3(p.x,(Relief.terrain(p.x,p.y)-0.6 if k==0 else at.y+HIGH*sin(t)),p.y)
	for i in AROUND:
		for k in UP:
			quad(point.call(i,k),point.call(i+1,k),point.call(i+1,k+1),point.call(i,k+1),WHITE)
	# Janelas redondas.
	for w in 16:
		var a := TAU*(w+0.5)/16
		var out := Vector3(cos(a),0,sin(a))
		var t := 0.2
		var p := at+out*radius*cos(t)+Vector3.UP*HIGH*sin(t)
		var normal := (out*cos(t)/radius+Vector3.UP*sin(t)/HIGH).normalized()
		var side := normal.cross(Vector3.UP).normalized()
		var up := side.cross(normal).normalized()
		p += normal*0.18
		for i in 12:
			var u := TAU*i/12
			var v := TAU*(i+1)/12
			tri(p,p+(side*cos(u)+up*sin(u))*1.3,p+(side*cos(v)+up*sin(v))*1.3,GLASS)
	commit()

# Cunha branca: alta na frente (sul), descendo até o chão atrás, com a língua vermelha.
func auditorio() -> void:
	var r := Layout.AUDITORIO
	const HIGH := 15.0
	var base := minf(minf(Relief.terrain(r.position.x,r.position.y),Relief.terrain(r.end.x,r.end.y)),
		minf(Relief.terrain(r.end.x,r.position.y),Relief.terrain(r.position.x,r.end.y)))
	var level := Relief.terrain(r.get_center().x,r.end.y)
	var l := r.position.x
	var right := r.end.x
	var back := r.position.y
	var front := r.end.y
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([Vector3(l,base-1,back),Vector3(right,base-1,back),Vector3(l,base-1,front),Vector3(right,base-1,front),
		Vector3(l,level+1.5,back),Vector3(right,level+1.5,back),Vector3(l,level+HIGH,front),Vector3(right,level+HIGH,front)])
	solid(shape,Vector3.ZERO)
	if not drawn:
		return
	begin()
	var p := shape.points
	quad(p[4],p[6],p[7],p[5],WHITE)
	quad(p[2],p[3],p[7],p[6],WHITE)
	quad(p[0],p[4],p[5],p[1],SHADE)
	quad(p[0],p[2],p[6],p[4],SHADE)
	quad(p[1],p[5],p[7],p[3],SHADE)
	# Porta de vidro.
	var z := front+0.06
	quad(Vector3(l+5,level-0.5,z),Vector3(right-7,level-0.5,z),Vector3(right-7,level+4.6,z),Vector3(l+5,level+4.6,z),GLASS)
	for i in 10:
		box(Vector3(l+5+i*2.0,level+2.2,z+0.05),Vector3(0.12,4.8,0.05),SHADE)
	# A língua: uma fita que ondula e avança para fora.
	const PIECES := 24
	var tongue := func(t: float,edge: int) -> Vector3:
		var x := lerpf(l+4,right+3,t)
		var y := level+6.6+sin(t*TAU*0.85-0.4)*1.1+t*t*2.4
		var out := 0.1 if edge<2 else 1.0+sin(PI*minf(t*1.1,1.0))*7.0
		var thick := 0.5*(1.0-t)+0.12
		return Vector3(x,y+(thick*4 if edge==0 else (-thick if edge==1 or edge==2 else thick)),front+out)
	for i in PIECES:
		var a := float(i)/PIECES
		var b := float(i+1)/PIECES
		quad(tongue.call(a,0),tongue.call(b,0),tongue.call(b,3),tongue.call(a,3),RED)
		quad(tongue.call(a,3),tongue.call(b,3),tongue.call(b,2),tongue.call(a,2),RED)
		quad(tongue.call(a,2),tongue.call(b,2),tongue.call(b,1),tongue.call(a,1),Color("8e0f14"))
	commit()

# Cobertura ondulada sobre pilares finos: o carro passa por baixo.
func marquise() -> void:
	var line: Array = Layout.MARQUISE
	var half := Layout.MARQUISE_WIDTH/2
	var high := Layout.MARQUISE_HIGH
	begin()
	for i in line.size()-1:
		var a: Vector2 = line[i]
		var b: Vector2 = line[i+1]
		var side := (b-a).normalized().orthogonal()*half
		var pieces := ceili(a.distance_to(b)/10.0)
		for k in pieces:
			for s: float in [-0.8,0.8]:
				var p := a.lerp(b,(k+0.5)/pieces)+side*s
				solid_post(p,0.35,high)
				if drawn:
					box(foot(p,high/2),Vector3(0.6,high,0.6),WHITE)
		if not drawn:
			continue
		for k in pieces:
			var from := a.lerp(b,float(k)/pieces)
			var to := a.lerp(b,float(k+1)/pieces)
			var under := [foot(from-side,high),foot(from+side,high),foot(to+side,high),foot(to-side,high)]
			var over := under.map(func(v: Vector3) -> Vector3: return v+Vector3.UP*0.7)
			quad(under[0],under[1],under[2],under[3],SHADE)
			quad(over[0],over[1],over[2],over[3],WHITE)
			quad(under[0],under[3],over[3],over[0],WHITE)
			quad(under[1],under[2],over[2],over[1],WHITE)
		# Cantos arredondados nas emendas.
		for end: Vector2 in [a,b]:
			for k in 16:
				var u := end+Vector2.from_angle(TAU*k/16)*half
				var v := end+Vector2.from_angle(TAU*(k+1)/16)*half
				tri(foot(end,high+0.69),foot(u,high+0.69),foot(v,high+0.69),WHITE)
				tri(foot(end,high+0.01),foot(u,high+0.01),foot(v,high+0.01),SHADE)
	if drawn:
		commit()

func obelisco() -> void:
	var at := foot(Layout.OBELISCO)
	solid_box(at+Vector3.UP*2.0,Vector3(7,6,7))
	if not drawn:
		return
	begin()
	box(at+Vector3.UP*0.3,Vector3(9,1.4,9),STONE)
	box(at+Vector3.UP*1.6,Vector3(7,1.4,7),STONE)
	var corners := func(half: float,y: float) -> Array:
		return [at+Vector3(-half,y,half),at+Vector3(half,y,half),at+Vector3(half,y,-half),at+Vector3(-half,y,-half)]
	var low: Array = corners.call(2.4,2.3)
	var top: Array = corners.call(1.3,40.0)
	var tip := at+Vector3.UP*45.0
	for i in 4:
		var j := (i+1)%4
		var color := STONE if i%2==0 else STONE.darkened(0.12)
		quad(low[i],low[j],top[j],top[i],color)
		tri(top[i],top[j],tip,color.lightened(0.15))
	commit(1200.0)

func _process(delta: float) -> void:
	clock += delta
	for swan in swans:
		var turn: float = swan.get_meta("turn")
		var a := turn+clock*0.05
		var p := Layout.LAKE+Vector2(cos(a)*Layout.LAKE_RADII.x*0.62,sin(a)*Layout.LAKE_RADII.y*0.55)
		var ahead := Vector2(-sin(a)*Layout.LAKE_RADII.x,cos(a)*Layout.LAKE_RADII.y)
		swan.position = foot(p,0.02)
		swan.rotation.y = atan2(-ahead.x,-ahead.y)
	for i in jets.size():
		var jet := jets[i]
		var sc := 1.0+0.07*sin(clock*3.1+i)
		jet.scale.y = sc
		jet.position.y = float(jet.get_meta("foot"))+float(jet.get_meta("high"))*sc/2
