extends Node3D
# A Praça da Sé por cima do mapa: palmeiras imperiais, canteiros, jacarandás, árvores,
# postes verdes e o marco zero, e os bancos, carrinhos e lixeiras no mesmo estilo.
# O piso com a rosa dos ventos é do shader das ruas. Tudo é montado aqui, sem arquivos.
# O servidor só precisa dos colisores.
const Layout = preload("layout.gd")
const Relief = preload("../city_relief.gd")
const Kind = preload("../traffic_body.gd").Kind
const BreakableProps = preload("../breakable_props.gd")
# A mesma camada dos troncos de world/scenery.gd.
const TRUNKS := 64
const SEEN := 240.0

const STONE := Color("e3d3bd")
const STONE_D := Color("bfae9d")
const SOIL := Color("5a3f30")
const IRON := Color("1f4a3a")
const IRON_L := Color("2f6650")
const WOOD := Color("c9712f")
const WOOD_D := Color("a9551f")
const TRUNK := Color("93705a")
const TRUNK_D := Color("775845")
const SHAFT := Color("5f8f24")
const LEAF := [Color("24661f"),Color("357f24"),Color("52972a")]
const BARK := Color("6e4430")
const GREEN := [Color("2f6e24"),Color("47892a"),Color("6aa631")]
const PURPLE := [Color("8f37ad"),Color("b44fcb"),Color("d273de")]
const RED := [Color("9c1f4a"),Color("c22d5c"),Color("7c1638")]
const GOLD := Color("d9a93c")
const LIGHT := Color("ffd88a")

static var props := {}

var points := PackedVector3Array()
var normals := PackedVector3Array()
var inks := PackedColorArray()
var luck := RandomNumberGenerator.new()
var paint: StandardMaterial3D

func _init(drawn := true, breakable: BreakableProps = null) -> void:
	if not breakable:
		solids()
	if not drawn:
		if breakable:
			for p in Layout.palms():
				breakable.register(foot(p), 0.36, 11.0, 220.0, true, BreakableProps.Style.PALM)
			for p in Layout.jacarandas():
				breakable.register(foot(p), 0.42, 7.0, 220.0, true, BreakableProps.Style.PURPLE_TREE)
			for p in Layout.trees():
				breakable.register(foot(p), 0.42, 6.5, 220.0, true, BreakableProps.Style.GREEN_TREE)
			for p in Layout.lamps():
				breakable.register(foot(p), 0.24, 4.5, 160.0, true, BreakableProps.Style.LAMP)
			for r in Layout.planters():
				var c := r.get_center()
				var z := r.position.y+0.8
				while z<r.end.y-0.6:
					for s: float in [-1.0,1.0]:
						breakable.register(foot(Vector2(c.x+s*(r.size.x/2-0.8),z)), 0.48, 0.7, 8.0, false, BreakableProps.Style.BUSH)
					z += 0.95
				for s: float in [-1.0,1.0]:
					breakable.register(foot(Vector2(c.x,c.y+s*r.size.y*0.27)), 0.65, 0.9, 10.0, false, BreakableProps.Style.BLOOM)
		return
	paint = material()
	luck.seed = 1554
	for p in Layout.palms():
		var at := foot(p)
		palm(at)
		var ent := breakable.register(at, 0.36, 11.0, 220.0, true, BreakableProps.Style.PALM) if breakable else null
		_commit_prop(ent)
	for r in Layout.planters():
		planter(r, breakable)
	commit()
	for p in Layout.jacarandas():
		var at := foot(p)
		tree(at,PURPLE,1.15)
		var ent := breakable.register(at, 0.42, 7.0, 220.0, true, BreakableProps.Style.PURPLE_TREE) if breakable else null
		_commit_prop(ent)
		petals(p)
	commit()
	for p in Layout.trees():
		var at := foot(p)
		tree(at,GREEN,0.9)
		var ent := breakable.register(at, 0.42, 6.5, 220.0, true, BreakableProps.Style.GREEN_TREE) if breakable else null
		_commit_prop(ent)
	for p in Layout.lamps():
		var at := foot(p)
		lamp(at)
		var ent := breakable.register(at, 0.24, 4.5, 160.0, true, BreakableProps.Style.LAMP) if breakable else null
		_commit_prop(ent)
	monument()
	commit()
	shine()

func _commit_prop(ent: BreakableProps.Entry) -> void:
	if points.is_empty():
		return
	var node := MeshInstance3D.new()
	node.mesh = baked()
	node.material_override = paint
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
	if ent:
		ent.nodes.append(node)

static func material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.75
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	return m

static func foot(p: Vector2) -> Vector3:
	return Vector3(p.x,Relief.terrain(p.x,p.y),p.y)

func solids() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = TRUNKS
	body.collision_mask = 0
	add_child(body)
	var put := func(p: Vector2,radius: float,tall: float) -> void:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = tall
		var part := CollisionShape3D.new()
		part.shape = shape
		part.position = foot(p)+Vector3.UP*tall/2
		body.add_child(part)
	for p in Layout.palms():
		put.call(p,0.36,6.0)
	for p in Layout.jacarandas()+Layout.trees():
		put.call(p,0.42,4.0)
	for p in Layout.lamps():
		put.call(p,0.22,4.0)
	put.call(Vector2.ZERO,Layout.MONUMENT,2.4)

# --- formas -------------------------------------------------------------------

func commit(seen := SEEN,shadows := true) -> void:
	if points.is_empty():
		return
	var node := MeshInstance3D.new()
	node.mesh = baked()
	node.material_override = paint
	node.visibility_range_end = seen
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func baked() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_COLOR] = inks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	points = PackedVector3Array()
	normals = PackedVector3Array()
	inks = PackedColorArray()
	return mesh

# A frente é o lado para onde `out` aponta.
func tri(a: Vector3,b: Vector3,c: Vector3,ink: Color,out: Vector3) -> void:
	var n := (c-a).cross(b-a)
	if n.length_squared()<1e-10:
		return
	if n.dot(out)<0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	for v: Vector3 in [a,b,c]:
		points.append(v)
		normals.append(n)
		inks.append(ink)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,ink: Color,out: Vector3) -> void:
	tri(a,b,c,ink,out)
	tri(a,c,d,ink,out)

func box(at: Vector3,size: Vector3,ink: Color,turn := 0.0) -> void:
	var b := Basis(Vector3.UP,turn)
	var h := size/2
	for axis in 3:
		for s: float in [-1.0,1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			var v := Vector3.ZERO
			u[(axis+1)%3] = 1
			v[(axis+2)%3] = 1
			var p := func(i: float,j: float) -> Vector3: return at+b*((n+u*i+v*j)*h)
			quad(p.call(-1,-1),p.call(1,-1),p.call(1,1),p.call(-1,1),ink,b*n)

# Tronco de cone de `a` a `b`.
func tube(a: Vector3,b: Vector3,r0: float,r1: float,ink: Color,sides := 7,lid := true) -> void:
	var way := (b-a).normalized()
	var x := way.cross(Vector3.RIGHT if absf(way.x)<0.9 else Vector3.BACK).normalized()
	var y := way.cross(x)
	for i in sides:
		var u := x*cos(i*TAU/sides)+y*sin(i*TAU/sides)
		var v := x*cos((i+1)*TAU/sides)+y*sin((i+1)*TAU/sides)
		quad(a+u*r0,a+v*r0,b+v*r1,b+u*r1,ink,u+v)
		if lid and r1>0.01:
			tri(b,b+u*r1,b+v*r1,ink,way)

# Uma bola de folhas, um pouco torta.
func clump(at: Vector3,radius: float,ink: Color,flat := 0.8,fine := true) -> void:
	var t := (1.0+sqrt(5.0))/2.0
	var c: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1,t,0),Vector3(1,t,0),Vector3(-1,-t,0),Vector3(1,-t,0),Vector3(0,-1,t),Vector3(0,1,t),
			Vector3(0,-1,-t),Vector3(0,1,-t),Vector3(t,0,-1),Vector3(t,0,1),Vector3(-t,0,-1),Vector3(-t,0,1)]:
		c.append(v.normalized())
	var faces := [[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],
		[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1]]
	var seed_ := luck.randf()*9.0
	var out := func(v: Vector3) -> Vector3:
		var bump := 1.0+0.14*sin(v.x*5.0+seed_)*sin(v.z*4.0-seed_)+0.08*sin(v.y*7.0+seed_)
		return at+v*Vector3(radius,radius*flat,radius)*bump
	for f: Array in faces:
		var a: Vector3 = c[f[0]]
		var b: Vector3 = c[f[1]]
		var d: Vector3 = c[f[2]]
		var ab := (a+b).normalized()
		var bd := (b+d).normalized()
		var da := (d+a).normalized()
		for s: Array in ([[a,ab,da],[b,bd,ab],[d,da,bd],[ab,bd,da]] if fine else [[a,b,d]]):
			var mid: Vector3 = s[0]+s[1]+s[2]
			var from := points.size()
			tri(out.call(s[0]),out.call(s[1]),out.call(s[2]),ink.lightened(clampf(mid.y/3.0,0,1)*0.12).darkened(clampf(-mid.y/3.0,0,1)*0.18),mid)
			for i in range(from,points.size()):
				normals[i] = (points[i]-at).normalized().lerp(Vector3.UP,0.15).normalized()

# Uma folhinha ou flor, vista dos dois lados.
func leaf(at: Vector3,u: Vector3,v: Vector3,ink: Color) -> void:
	var n := u.cross(v)
	for s: float in [1.0,-1.0]:
		tri(at-u,at+v,at+u,ink,n*s)
		tri(at-u,at+u,at-v,ink,n*s)

# --- as coisas -----------------------------------------------------------------

func palm(at: Vector3) -> void:
	var tall := luck.randf_range(9.0,10.2)
	var rings := 12
	for k in rings:
		var a := tall*k/rings
		var b := tall*(k+1)/rings
		var r := lerpf(0.44,0.26,float(k)/rings)
		tube(at+Vector3.UP*(a-0.05),at+Vector3.UP*(b-0.12),r,r*0.93,TRUNK,8,false)
		tube(at+Vector3.UP*(b-0.12),at+Vector3.UP*b,r*1.07,r*1.07,TRUNK_D,8)
	tube(at+Vector3.UP*tall,at+Vector3.UP*(tall+1.1),0.34,0.38,SHAFT,8,false)
	tube(at+Vector3.UP*(tall+1.1),at+Vector3.UP*(tall+2.3),0.38,0.14,SHAFT.lightened(0.15),8)
	var top := at+Vector3.UP*(tall+2.1)
	var turn := luck.randf()*TAU
	for f in 13:
		var angle := turn+f*TAU/13.0
		var out := Vector3(cos(angle),0,sin(angle))
		var side := Vector3(-out.z,0,out.x)
		var lift: float = [1.15,0.45,0.05][f%3]+luck.randf_range(-0.12,0.12)
		var length := luck.randf_range(4.2,5.0)
		var from := top
		for i in 9:
			var t := (i+1)/9.0
			var to := top+out*(length*t*(1.0-0.12*t))+Vector3.UP*(lift*length*0.55*t-(0.35+lift*0.22)*length*t*t)
			var ink: Color = LEAF[(f+1)%3]
			var wide := 1.15*sin(PI*clampf(t*0.92,0.05,1.0))+0.12
			var mid := from.lerp(to,0.5)
			for s: float in [-1.0,1.0]:
				var tip := mid+side*s*wide+(to-from)*0.7-Vector3.UP*wide*0.38
				for o: float in [1.0,-1.0]:
					tri(from,to,tip,ink if s>0 else ink.darkened(0.14),Vector3.UP*o)
			for o: float in [1.0,-1.0]:
				quad(from-side*0.05,from+side*0.05,to+side*0.04,to-side*0.04,LEAF[0],Vector3.UP*o)
			from = to

func _commit_plant(ent: BreakableProps.Entry, origin: Vector3) -> void:
	if points.is_empty():
		return
	# Shift vertices relative to plant base so the same mesh can launch cleanly as a RigidBody3D.
	var shifted := PackedVector3Array()
	shifted.resize(points.size())
	for i in points.size():
		shifted[i] = points[i] - origin
	points = shifted
	var mesh := baked()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = origin
	node.material_override = paint
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(node)
	if ent:
		ent.nodes.append(node)
		ent.fly_mesh = mesh

func planter(r: Rect2, breakable: BreakableProps = null) -> void:
	var c := r.get_center()
	var at := foot(c)
	for s: float in [-1.0,1.0]:
		# Em pedaços, para acompanhar a ladeira.
		var many := ceili(r.size.y/1.5)
		for i in many:
			var z := r.position.y+r.size.y*(i+0.5)/many
			var p := foot(Vector2(c.x+s*(r.size.x/2-0.18),z))
			box(p+Vector3.UP*0.14,Vector3(0.36,0.62,r.size.y/many+0.01),STONE)
		var q := foot(Vector2(c.x,c.y+s*(r.size.y/2-0.18)))
		box(q+Vector3.UP*0.14,Vector3(r.size.x-0.72,0.62,0.36),STONE)
	box(at+Vector3.UP*0.1,Vector3(r.size.x-0.6,0.44,r.size.y-0.6),SOIL)
	commit()
	# Arbustos na beirada e touceiras vermelhas em volta do tronco — saem voando ao passar o carro.
	var z := r.position.y+0.8
	while z<r.end.y-0.6:
		for s: float in [-1.0,1.0]:
			var p := foot(Vector2(c.x+s*(r.size.x/2-0.8),z+luck.randf_range(-0.2,0.2)))
			var base := p + Vector3.UP * 0.16
			clump(p+Vector3.UP*0.46,luck.randf_range(0.42,0.56),GREEN[1+luck.randi()%2],0.62,false)
			if breakable:
				var ent := breakable.register(base, 0.48, 0.7, 8.0, false, BreakableProps.Style.BUSH)
				_commit_plant(ent, base)
		z += 0.95
	for s: float in [-1.0,1.0]:
		var p := foot(Vector2(c.x,c.y+s*r.size.y*0.27))+Vector3.UP*0.32
		var base := p - Vector3.UP * 0.16
		var ink: Color = RED[luck.randi()%3]
		for i in 26:
			var a := i*2.4
			var lean := 0.25+0.75*(i/26.0)
			var tip := p+Vector3(cos(a)*lean,1.15-lean*0.65,sin(a)*lean)
			var side := Vector3(-sin(a),0,cos(a))*0.13
			var mid := p.lerp(tip,0.55)+Vector3.UP*0.14
			for o: float in [1.0,-1.0]:
				tri(p,mid-side,mid+side,ink,Vector3.UP*o)
				tri(mid-side,tip,mid+side,ink.lightened(0.14),Vector3.UP*o)
		if breakable:
			var ent := breakable.register(base, 0.65, 0.9, 10.0, false, BreakableProps.Style.BLOOM)
			_commit_plant(ent, base)

func tree(at: Vector3,greens: Array,size: float) -> void:
	var s := size*luck.randf_range(0.92,1.1)
	var fork := at+Vector3(luck.randf_range(-0.3,0.3),2.4*s,luck.randf_range(-0.3,0.3))
	tube(at-Vector3.UP*0.2,at+Vector3.UP*0.5,0.7*s,0.45*s,BARK,9,false)
	tube(at+Vector3.UP*0.5,fork,0.45*s,0.34*s,BARK,9)
	var turn := luck.randf()*TAU
	var heads: Array[Vector3] = [fork+Vector3(0,4.2,0)*s]
	for k in 5:
		var a := turn+k*TAU/5
		heads.append(fork+Vector3(cos(a)*2.7,2.1+luck.randf_range(-0.4,0.5),sin(a)*2.7)*s)
	for h in heads:
		var elbow := fork.lerp(h,0.5)+Vector3.UP*0.5*s
		tube(fork,elbow,0.26*s,0.17*s,BARK,6,false)
		tube(elbow,h,0.17*s,0.07*s,BARK,6)
		clump(h,1.6*s,greens[0],0.72)
		for i in 5:
			var d := Vector3(luck.randf_range(-1,1),luck.randf_range(-0.3,1),luck.randf_range(-1,1)).normalized()
			clump(h+d*1.4*s,luck.randf_range(0.65,0.95)*s,greens[luck.randi()%3],0.78)
		for i in 90:
			var d := Vector3(luck.randf_range(-1,1),luck.randf_range(-0.55,1),luck.randf_range(-1,1)).normalized()
			var p := h+d*Vector3(1.92,1.56,1.92)*s*luck.randf_range(0.92,1.08)
			var u := d.cross(Vector3.UP).normalized()
			leaf(p,u*0.12*s,u.cross(d).normalized()*0.22*s,greens[luck.randi()%3].lightened(0.08))

func petals(at: Vector2) -> void:
	for i in 130:
		var p := at+Vector2.from_angle(luck.randf()*TAU)*sqrt(luck.randf())*7.0
		var q := foot(p)+Vector3.UP*0.035
		var a := luck.randf()*TAU
		leaf(q,Vector3(cos(a),0,sin(a))*0.13,Vector3(-sin(a),0,cos(a))*0.09,PURPLE[1+luck.randi()%2])

func lamp(at: Vector3) -> void:
	tube(at,at+Vector3.UP*0.25,0.38,0.34,IRON,10)
	tube(at+Vector3.UP*0.25,at+Vector3.UP*0.9,0.26,0.2,IRON,10)
	tube(at+Vector3.UP*0.9,at+Vector3.UP*1.05,0.26,0.26,IRON_L,10)
	tube(at+Vector3.UP*1.05,at+Vector3.UP*3.9,0.13,0.09,IRON,8)
	tube(at+Vector3.UP*3.9,at+Vector3.UP*4.5,0.09,0.03,IRON,8)
	for s: float in [-1.0,1.0]:
		var p := at+Vector3(s*0.68,3.95,0)
		tube(at+Vector3.UP*3.45,at+Vector3(s*0.42,3.4,0),0.055,0.055,IRON,5,false)
		tube(at+Vector3(s*0.42,3.4,0),p,0.055,0.05,IRON,5)
		tube(p,p+Vector3.UP*0.12,0.17,0.19,IRON,6)
		tube(p+Vector3.UP*0.6,p+Vector3.UP*0.68,0.34,0.3,IRON,6)
		tube(p+Vector3.UP*0.68,p+Vector3.UP*0.9,0.24,0.04,IRON_L,6)
		for i in 6:
			var u := Vector3(cos(i*TAU/6),0,sin(i*TAU/6))
			tube(p+u*0.19+Vector3.UP*0.12,p+u*0.27+Vector3.UP*0.6,0.025,0.025,IRON,4,false)

# Os vidros dos lampiões, que acendem sozinhos.
func shine() -> void:
	for p in Layout.lamps():
		for s: float in [-1.0,1.0]:
			var q := foot(p)+Vector3(s*0.68,4.07,0)
			tube(q,q+Vector3.UP*0.48,0.17,0.25,LIGHT,6)
	var node := MeshInstance3D.new()
	node.mesh = baked()
	var glow := material()
	glow.emission_enabled = true
	glow.emission = Color("ffc25e")
	glow.emission_energy_multiplier = 0.85
	node.material_override = glow
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func monument() -> void:
	var at := foot(Layout.CENTER)
	var turn := PI/8
	var ring := func(r: float,y: float,i: int) -> Vector3:
		return at+Vector3(cos(turn+i*TAU/8)*r,y,sin(turn+i*TAU/8)*r)
	for part: Array in [[2.4,2.4,-0.3,0.3,STONE],[1.75,1.75,0.3,0.6,STONE],[1.2,1.1,0.6,0.85,STONE_D],[0.85,0.8,0.85,2.15,STONE],[1.05,1.05,2.15,2.35,STONE_D],[0.82,0.82,2.35,2.48,GOLD]]:
		for i in 8:
			var a: Vector3 = ring.call(part[0],part[2],i)
			var b: Vector3 = ring.call(part[0],part[2],i+1)
			var c: Vector3 = ring.call(part[1],part[3],i+1)
			var d: Vector3 = ring.call(part[1],part[3],i)
			quad(a,b,c,d,part[4],a+b-at*2)
			tri(at+Vector3.UP*part[3],d,c,(part[4] as Color).lightened(0.08),Vector3.UP)
	for i in 8:
		var a := i*TAU/8
		var reach := 0.74 if i%2==0 else 0.45
		var tip := at+Vector3(cos(a)*reach,2.5,sin(a)*reach)
		var u := Vector3(-sin(a),0,cos(a))*0.12
		tri(at+Vector3.UP*2.56,tip,at+Vector3.UP*2.5+u,GOLD.lightened(0.25),Vector3.UP)
		tri(at+Vector3.UP*2.56,at+Vector3.UP*2.5-u,tip,GOLD.darkened(0.2),Vector3.UP)

# --- o que se quebra ---------------------------------------------------------------

static func holds(at: Vector2) -> bool:
	return Layout.CLEAR.has_point(at)

# O desenho de um banco, lixeira ou carrinho da praça, com o pé em y=0, ou nada.
static func prop(kind: int,at: Vector2) -> ArrayMesh:
	if not holds(at) or not kind in [Kind.BENCH,Kind.BIN,Kind.CART]:
		return null
	var code := [kind,0]
	if kind==Kind.CART:
		code[1] = posmod(int(at.x),2)
	if not props.has(code):
		var m: Node3D = new(false)
		for child in m.get_children():
			child.free()
		m.luck.seed = 3
		match kind:
			Kind.BENCH: m.bench()
			Kind.BIN: m.bin()
			_: m.cart(code[1])
		var mesh: ArrayMesh = m.baked()
		mesh.surface_set_material(0,material())
		props[code] = mesh
		m.free()
	return props[code]

# Encosto do lado de -z, como o banco do kit: quem senta olha para +z.
func bench() -> void:
	for s: float in [-0.82,0.82]:
		box(Vector3(s,0.22,0.2),Vector3(0.1,0.46,0.09),IRON)
		box(Vector3(s,0.22,-0.24),Vector3(0.1,0.46,0.09),IRON)
		box(Vector3(s,0.41,0),Vector3(0.1,0.08,0.56),IRON)
		box(Vector3(s,0.7,-0.3),Vector3(0.1,0.6,0.07),IRON)
		box(Vector3(s,0.65,0.02),Vector3(0.11,0.07,0.6),IRON_L)
		box(Vector3(s,0.55,0.27),Vector3(0.08,0.22,0.07),IRON)
	for k in 4:
		box(Vector3(0,0.47,0.22-k*0.13),Vector3(1.8,0.05,0.11),WOOD if k%2 else WOOD_D)
	for k in 3:
		box(Vector3(0,0.66+k*0.14,-0.3-k*0.025),Vector3(1.8,0.11,0.05),WOOD if k%2==0 else WOOD_D)

func bin() -> void:
	tube(Vector3.ZERO,Vector3.UP*0.08,0.33,0.33,IRON,10)
	tube(Vector3.UP*0.08,Vector3.UP*0.85,0.27,0.31,IRON_L,10)
	for i in 10:
		var u := Vector3(cos(i*TAU/10),0,sin(i*TAU/10))
		tube(u*0.29+Vector3.UP*0.12,u*0.33+Vector3.UP*0.8,0.028,0.028,IRON,4,false)
	tube(Vector3.UP*0.85,Vector3.UP*0.98,0.36,0.34,IRON,10)

# Carrinho com guarda-sol listrado: vermelho e branco, ou amarelo e verde.
func cart(look: int) -> void:
	var a := Color("e0362f") if look==0 else Color("f4c21c")
	var b := Color("fbf3e6") if look==0 else Color("2f9a4a")
	for s: float in [-0.62,0.62]:
		tube(Vector3(s,0.28,0.42),Vector3(s,0.28,0.52),0.28,0.28,Color("2a2a30"),12)
		tube(Vector3(s,0.28,0.52),Vector3(s,0.28,0.54),0.12,0.12,STONE,8)
		box(Vector3(s,0.2,-0.4),Vector3(0.08,0.4,0.08),IRON)
	box(Vector3(0,0.75,0),Vector3(1.6,0.72,0.9),Color("d8433a") if look==0 else Color("f08a2a"))
	box(Vector3(0,0.75,0.46),Vector3(1.25,0.48,0.02),Color("5fc3c9"))
	box(Vector3(0,0.75,0.475),Vector3(0.65,0.3,0.02),Color("f8cf3a"))
	box(Vector3(0,1.15,0),Vector3(1.72,0.08,1.02),Color("c9ced4"))
	for p: Array in [[-0.55,0.19,0.16,Color("b9bec6")],[-0.18,0.15,0.13,Color("b9bec6")]]:
		tube(Vector3(p[0],1.19,0),Vector3(p[0],1.19+p[2],0),p[1],p[1],p[3],10)
	for p: Array in [[0.3,Color("f6c21a")],[0.48,Color("d8342c")],[0.66,Color("f08a2a")]]:
		tube(Vector3(p[0],1.19,0.2),Vector3(p[0],1.45,0.2),0.07,0.06,p[1],8)
		tube(Vector3(p[0],1.45,0.2),Vector3(p[0],1.55,0.2),0.03,0.01,p[1],6)
	var top := Vector3(0,2.75,-0.15)
	tube(Vector3(0,1.15,-0.15),top,0.035,0.035,STONE_D,6,false)
	for i in 12:
		var u := Vector3(cos(i*TAU/12),0,sin(i*TAU/12))*1.25
		var v := Vector3(cos((i+1)*TAU/12),0,sin((i+1)*TAU/12))*1.25
		var rim := top+Vector3.DOWN*0.45
		var ink: Color = a if i%2==0 else b
		for o: float in [1.0,-1.0]:
			tri(top,rim+u,rim+v,ink if o>0 else ink.darkened(0.2),(u+v+Vector3.UP*2.5)*o)
			quad(rim+u,rim+v,rim+v*1.02+Vector3.DOWN*0.16,rim+u*1.02+Vector3.DOWN*0.16,b if i%2==0 else a,(u+v)*o)
	tube(top,top+Vector3.UP*0.14,0.06,0.01,a,6)
