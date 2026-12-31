extends Node3D
# The look of the two tunnels, laid over the plain concrete of world/roads/paving.gd:
# inside, a vault with two rows of lamps over blue tiles, a yellow and black barrier on
# one side and a kerb with a handrail on the other; at each mouth, a front with twin
# arches, windows and a planted island; along the open cuts, cream walls.
# Only the pillar and the island are solid, and a server has those too.
const Network = preload("roads/network.gd")
const Relief = preload("roads/relief.gd")
const INSIDE = preload("tunnels.gdshader")
const OUTSIDE = preload("tunnel_front.gdshader")
# As in paving.gd.
const WALL := 0.4
const PARAPET := 1.15
const ROOM := 6.5
# How far in front of the concrete the new faces stand.
const OVER := 0.08
const STATION := 2.5
# Length of each piece of mesh, and how far it is drawn.
const CHUNK := 40.0
const SEEN := 320.0
const SPRING := 3.2
const CROWN := 6.45
const LAMPS := 2.3
const LAMP_STEP := 6.0
# Half the pillar between the arches, and the island in front of it.
const PIER := 0.6
const ISLAND := 4.5
# Kinds of face for the inside shader.
const TILE := 0.0
const VAULT := 1.0
const BARRIER := 2.0
const PAINT := 3.0
const GLOW := 4.0

const STUCCO := Color("e6c794")
const TRIM := Color("f6e3bd")
const STONE := Color("d9cbb4")
const GLASS := Color("26405c")
const FRAME := Color("232a35")
const LEAF := Color("5f8f2e")
const FROND := Color("3f7a2a")
const TRUNK := Color("7a5332")
const KERBSTONE := Color("b9aba6")
const METAL := Color("8a8698")
const DARK := Color("23252f")
const ASPHALT := Color("e8e4ee")

# The faces being built.
var points := PackedVector3Array()
var normals := PackedVector3Array()
var colours := PackedColorArray()
var uvs := PackedVector2Array()
var extra := PackedVector2Array()
var inside: ShaderMaterial
var outside: ShaderMaterial

func _init(screen := false) -> void:
	var net = load(Network.HERE)
	if screen:
		inside = ShaderMaterial.new()
		inside.shader = INSIDE
		outside = ShaderMaterial.new()
		outside.shader = OUTSIDE
	for e: Dictionary in net.edges:
		if e.structure=="tunel":
			var line := samples(e.path)
			for end: int in [0,line.size()-1]:
				var at: Vector3 = line[end].at
				# Out of the mouth.
				var out: Vector3 = line[end].ahead*(-1.0 if end==0 else 1.0)
				solid(at,out)
				if screen:
					front(at,out,e.width/2)
					save(at,outside)
			if screen:
				interior(line,e.width/2)
		elif e.structure=="corte" and e.level<0 and screen:
			cut(samples(e.path),e.width/2)

# The line of an edge every few metres: where, which way, to which side and how far in.
func samples(path: PackedVector3Array) -> Array:
	var whole := 0.0
	for i in path.size()-1:
		whole += path[i].distance_to(path[i+1])
	var steps := maxi(1,ceili(whole/STATION))
	var curve := PackedVector3Array()
	var k := 0
	var before := 0.0
	for n in steps+1:
		var d := whole*n/steps
		while k<path.size()-2 and before+path[k].distance_to(path[k+1])<d:
			before += path[k].distance_to(path[k+1])
			k += 1
		curve.append(path[k].lerp(path[k+1],clampf((d-before)/path[k].distance_to(path[k+1]),0,1)))
	var out := []
	for n in curve.size():
		var ahead := curve[mini(n+1,steps)]-curve[maxi(n-1,0)]
		ahead = Vector3(ahead.x,0,ahead.z).normalized()
		out.append({"at":curve[n],"ahead":ahead,"side":ahead.cross(Vector3.UP),"d":whole*n/steps,"mouth":minf(whole*n/steps,whole-whole*n/steps)})
	return out

# A point x metres to the side and y above a sample.
func spot(s: Dictionary,x: float,y: float) -> Vector3:
	return s.at+s.side*x+Vector3.UP*y

func triangle(p: Array,n: Vector3,colour: Color,uv: Array,more: Array) -> void:
	# Godot shows the side from which the corners go clockwise.
	var order := [0,1,2] if (p[2]-p[0]).cross(p[1]-p[0]).dot(n)>=0 else [0,2,1]
	for i: int in order:
		points.append(p[i])
		normals.append(n)
		colours.append(colour)
		uvs.append(uv[i])
		extra.append(more[i])

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3,colour: Color,uv := [Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],more := [Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]) -> void:
	triangle([a,b,c],n,colour,[uv[0],uv[1],uv[2]],[more[0],more[1],more[2]])
	triangle([a,c,d],n,colour,[uv[0],uv[2],uv[3]],[more[0],more[2],more[3]])

# A box from its middle, with its own three half sides.
func block(at: Vector3,x: Vector3,y: Vector3,z: Vector3,colour: Color,kind := PAINT,mouth := 100.0) -> void:
	var more := Vector2(mouth,kind)
	for face: Array in [[x,y,z],[-x,y,z],[y,x,z],[-y,x,z],[z,x,y],[-z,x,y]]:
		var m: Vector3 = at+face[0]
		var u: Vector3 = face[1]
		var v: Vector3 = face[2]
		quad(m-u-v,m+u-v,m+u+v,m-u+v,face[0].normalized(),colour,
			[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],[more,more,more,more])

func save(around: Vector3,material: Material) -> void:
	if points.is_empty():
		return
	var moved := PackedVector3Array()
	for p in points:
		moved.append(p-around)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = moved
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = extra
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = around
	node.visibility_range_end = SEEN
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	points.clear()
	normals.clear()
	colours.clear()
	uvs.clear()
	extra.clear()

# --- inside ------------------------------------------------------------------

# A band that follows the line, between two points of the cross section.
func band(a: Dictionary,b: Dictionary,from: Vector2,to: Vector2,n: Vector2,kind: float,colour: Color,v0 := 0.0,v1 := 0.0) -> void:
	quad(spot(a,from.x,from.y),spot(b,from.x,from.y),spot(b,to.x,to.y),spot(a,to.x,to.y),
		(a.side*n.x+Vector3.UP*n.y).normalized(),colour,
		[Vector2(a.d,v0),Vector2(b.d,v0),Vector2(b.d,v1),Vector2(a.d,v1)],
		[Vector2(a.mouth,kind),Vector2(b.mouth,kind),Vector2(b.mouth,kind),Vector2(a.mouth,kind)])

func interior(line: Array,half: float) -> void:
	var wall := half-WALL-OVER
	var since := 0
	var lamp := LAMP_STEP/2
	var post := 0.0
	for i in line.size()-1:
		var a: Dictionary = line[i]
		var b: Dictionary = line[i+1]
		for s: float in [-1.0,1.0]:
			band(a,b,Vector2(s*wall,-0.1),Vector2(s*wall,SPRING),Vector2(-s,0),TILE,Color.WHITE,-0.1,SPRING)
		# The vault, half an ellipse from one wall to the other.
		var last := Vector2(-wall,SPRING)
		var round := 0.0
		for k in range(1,13):
			var t := PI*(1.0-k/12.0)
			var next := Vector2(cos(t)*wall,SPRING+sin(t)*(CROWN-SPRING))
			var long := last.distance_to(next)
			var n := Vector2(-(last.x+next.x)/2/(wall*wall),(SPRING-(last.y+next.y)/2)/pow(CROWN-SPRING,2))
			# UV: along, and how far from the middle of the road.
			quad(spot(a,last.x,last.y),spot(b,last.x,last.y),spot(b,next.x,next.y),spot(a,next.x,next.y),
				(a.side*n.x+Vector3.UP*n.y).normalized(),Color.WHITE,
				[Vector2(a.d,last.x),Vector2(b.d,last.x),Vector2(b.d,next.x),Vector2(a.d,next.x)],
				[Vector2(a.mouth,VAULT),Vector2(b.mouth,VAULT),Vector2(b.mouth,VAULT),Vector2(a.mouth,VAULT)])
			round += long
			last = next
		# The barrier: a slope, then an upright face and its top.
		var x := -wall
		band(a,b,Vector2(x+0.26,0),Vector2(x+0.2,0.3),Vector2(1,0.2),BARRIER,Color.WHITE,0.0,0.3)
		band(a,b,Vector2(x+0.2,0.3),Vector2(x+0.16,0.95),Vector2(1,0.06),BARRIER,Color.WHITE,0.3,0.95)
		band(a,b,Vector2(x+0.16,0.95),Vector2(x,0.95),Vector2(0,1),BARRIER,Color.WHITE,1.0,1.0)
		# The kerb under the handrail, and the two tubes.
		x = wall
		band(a,b,Vector2(x-0.28,0),Vector2(x-0.28,0.24),Vector2(-1,0),PAINT,KERBSTONE)
		band(a,b,Vector2(x-0.28,0.24),Vector2(x,0.24),Vector2(0,1),PAINT,KERBSTONE.lightened(0.15))
		for y: float in [0.72,1.15]:
			band(a,b,Vector2(x-0.23,y-0.05),Vector2(x-0.23,y+0.05),Vector2(-1,0),PAINT,METAL)
			band(a,b,Vector2(x-0.23,y+0.05),Vector2(x-0.14,y+0.05),Vector2(0,1),PAINT,METAL.lightened(0.35))
		# White lines beside the barrier and the kerb.
		for s: float in [-1.0,1.0]:
			band(a,b,Vector2(s*(wall-0.6),0.012),Vector2(s*(wall-0.75),0.012),Vector2(0,1),PAINT,ASPHALT)
		# The rails that carry the lamps.
		for s: float in [-1.0,1.0]:
			var y := height(s*LAMPS,wall)-0.28
			band(a,b,Vector2(s*LAMPS-0.09,y),Vector2(s*LAMPS+0.09,y),Vector2(0,-1),PAINT,DARK)
			band(a,b,Vector2(s*LAMPS-0.09,y),Vector2(s*LAMPS-0.09,y+0.1),Vector2(-1,0),PAINT,DARK)
			band(a,b,Vector2(s*LAMPS+0.09,y),Vector2(s*LAMPS+0.09,y+0.1),Vector2(1,0),PAINT,DARK)
		var basis := Basis(a.side,Vector3.UP,a.ahead)
		while lamp<b.d:
			var s := between(a,b,lamp)
			for side: float in [-1.0,1.0]:
				var top := height(side*LAMPS,wall)
				var at := spot(s,side*LAMPS,top-0.45)
				block(at,basis.x*0.36,basis.y*0.11,basis.z*0.36,DARK,PAINT,s.mouth)
				block(at+Vector3.DOWN*0.12,basis.x*0.29,basis.y*0.025,basis.z*0.29,Color.WHITE,GLOW,s.mouth)
				block(at+Vector3.UP*0.27,basis.x*0.05,basis.y*0.18,basis.z*0.05,DARK,PAINT,s.mouth)
			lamp += LAMP_STEP
		while post<b.d:
			var s := between(a,b,post)
			block(spot(s,wall-0.18,0.72),basis.x*0.045,basis.y*0.48,basis.z*0.045,METAL,PAINT,s.mouth)
			block(spot(s,wall-0.18,0.265),basis.x*0.09,basis.y*0.025,basis.z*0.09,METAL,PAINT,s.mouth)
			post += 2.5
		if b.d-line[since].d>=CHUNK or i==line.size()-2:
			save(line[(since+i+1)/2].at,inside)
			since = i+1

func between(a: Dictionary,b: Dictionary,d: float) -> Dictionary:
	var u := clampf((d-a.d)/(b.d-a.d),0,1)
	return {"at":a.at.lerp(b.at,u),"side":a.side,"ahead":a.ahead,"d":d,"mouth":lerpf(a.mouth,b.mouth,u)}

func height(x: float,wall: float) -> float:
	return SPRING+(CROWN-SPRING)*sqrt(maxf(0,1-pow(x/wall,2)))

# --- the mouths ---------------------------------------------------------------

# The pillar between the arches and the island before it.
func solid(at: Vector3,out: Vector3) -> void:
	var body := StaticBody3D.new()
	for part: Array in [[Vector3(PIER*2,CROWN,0.8),Vector3(0,CROWN/2,0.1)],[Vector3(1.5,0.9,ISLAND),Vector3(0,0.45,0.4+ISLAND/2)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = part[0]
		shape.position = part[1]
		body.add_child(shape)
	body.transform = Transform3D(Basis(Vector3.UP.cross(out),Vector3.UP,out),at)
	add_child(body)

# Seen from outside: x to the side, y up and z out of the tunnel.
func front(at: Vector3,out: Vector3,half: float) -> void:
	var side := Vector3.UP.cross(out)
	var p := func(x: float,y: float,z: float) -> Vector3: return at+side*x+Vector3.UP*y+out*z
	var box := func(x: float,y: float,z: float,w: float,h: float,d: float,colour: Color) -> void:
		block(p.call(x,y,z),side*w/2,Vector3.UP*h/2,out*d/2,colour)
	var edge := half-WALL-OVER
	var far := half+0.5
	# As high as the ground behind the concrete front, and its parapet.
	var top := func(x: float) -> float:
		var ground: Vector3 = p.call(x,0,0)
		return maxf(Relief.height(ground.x,ground.z)-at.y+PARAPET,CROWN+1.0)+0.05
	var wide := (edge-PIER)/2
	var middle := PIER+wide
	var spring := SPRING+0.2
	var rise := CROWN-0.1-spring
	var arch := func(x: float) -> float:
		var u := (absf(x)-middle)/wide
		return 0.0 if absf(x)<PIER or absf(x)>edge else spring+rise*sqrt(maxf(0,1-u*u))
	# The wall around the two arches, in thin upright strips.
	var cuts := PackedFloat32Array([-far,-edge])
	for s: float in [-1.0,1.0]:
		for k in 21:
			cuts.append(s*(middle-cos(PI*k/20.0)*wide))
	cuts.append_array([edge,far])
	cuts.sort()
	for i in cuts.size()-1:
		var x0 := cuts[i]
		var x1 := cuts[i+1]
		if x1-x0<0.001:
			continue
		var mid := (x0+x1)/2
		var open := absf(mid)>PIER and absf(mid)<edge
		var y0: float = arch.call(clampf(x0,-edge,edge)) if open else 0.0
		var y1: float = arch.call(clampf(x1,-edge,edge)) if open else 0.0
		if open:
			y0 = maxf(y0,spring)
			y1 = maxf(y1,spring)
		quad(p.call(x0,y0,0.12),p.call(x1,y1,0.12),p.call(x1,top.call(x1),0.12),p.call(x0,top.call(x0),0.12),out,STUCCO)
		# Coping.
		quad(p.call(x0,top.call(x0),0.35),p.call(x1,top.call(x1),0.35),p.call(x1,top.call(x1),-0.5),p.call(x0,top.call(x0),-0.5),Vector3.UP,TRIM)
		quad(p.call(x0,top.call(x0)-0.25,0.35),p.call(x1,top.call(x1)-0.25,0.35),p.call(x1,top.call(x1),0.35),p.call(x0,top.call(x0),0.35),out,TRIM)
	# The moulding around each arch, and the lining of its thickness.
	for s: float in [-1.0,1.0]:
		var inner: Array[Vector2] = [Vector2(s*(middle-wide),0)]
		var outer: Array[Vector2] = [Vector2(s*(middle-wide)-s*0.3,0)]
		for k in 25:
			var t := PI*(1.0-k/24.0)
			var c := Vector2(cos(t),sin(t))
			inner.append(Vector2(s*middle+s*c.x*wide,spring+c.y*rise))
			outer.append(Vector2(s*middle+s*c.x*(wide+0.3),spring+c.y*(rise+0.36)))
		inner.append(Vector2(s*(middle+wide),0))
		outer.append(Vector2(s*(middle+wide)+s*0.3,0))
		for k in inner.size()-1:
			var a := inner[k]
			var b := inner[k+1]
			var c := outer[k+1]
			var d := outer[k]
			quad(p.call(a.x,a.y,0.34),p.call(b.x,b.y,0.34),p.call(c.x,c.y,0.34),p.call(d.x,d.y,0.34),out,TRIM)
			quad(p.call(d.x,d.y,0.12),p.call(c.x,c.y,0.12),p.call(c.x,c.y,0.34),p.call(d.x,d.y,0.34),side*(d.x-a.x)+Vector3.UP*(d.y-a.y),TRIM)
			quad(p.call(a.x,a.y,-0.25),p.call(b.x,b.y,-0.25),p.call(b.x,b.y,0.34),p.call(a.x,a.y,0.34),side*(a.x-d.x)+Vector3.UP*(a.y-d.y),TRIM.darkened(0.12))
	# Cornice, windows between small posts, and the pillar.
	var high: float = minf(top.call(-edge),minf(top.call(0.0),top.call(edge)))
	box.call(0.0,CROWN+0.45,0.24,far*2,0.18,0.24,TRIM)
	var room := high-0.3-(CROWN+0.65)
	if room>0.6:
		var tall := minf(room-0.15,0.9)
		var y := CROWN+0.62+tall/2
		for s: float in [-1.0,1.0]:
			for k in 4:
				var x := s*(PIER+0.85+k*1.42)
				box.call(x,y,0.12,1.14,tall+0.12,0.1,TRIM)
				box.call(x,y,0.15,1.0,tall,0.1,FRAME)
				for half_pane: float in [-0.24,0.24]:
					box.call(x+half_pane,y,0.18,0.42,tall-0.14,0.06,GLASS)
				box.call(x+s*0.71,y,0.2,0.16,tall+0.24,0.16,TRIM)
	box.call(0.0,high/2,0.22,PIER*2,high,0.28,STUCCO)
	box.call(0.0,high/2,0.38,0.5,high,0.08,TRIM)
	# The island: a rounded kerb, grass, a clipped bush and a palm.
	var long := ISLAND-0.7
	box.call(0.0,0.16,0.4+long/2,1.5,0.32,long,STONE)
	box.call(0.0,0.34,0.4+long/2,1.16,0.06,long-0.3,LEAF.darkened(0.15))
	for k in 8:
		var t0 := PI*k/8.0
		var t1 := PI*(k+1)/8.0
		var a: Vector3 = p.call(cos(t0)*0.75,0.32,0.4+long+sin(t0)*0.7)
		var b: Vector3 = p.call(cos(t1)*0.75,0.32,0.4+long+sin(t1)*0.7)
		triangle([p.call(0.0,0.32,0.4+long),a,b],Vector3.UP,STONE,[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
		quad(a-Vector3.UP*0.34,b-Vector3.UP*0.34,b,a,(a+b)/2-p.call(0.0,0.32,0.4+long),STONE)
	box.call(0.0,0.72,2.1,0.95,0.72,1.9,LEAF)
	var random := RandomNumberGenerator.new()
	random.seed = 14
	# Leaves that break the edges of the bush.
	for k in 130:
		var x := random.randf_range(-0.52,0.52)
		var y := random.randf_range(0.42,1.14)
		var z := random.randf_range(1.12,3.08)
		var leaf := Basis.from_euler(Vector3(random.randf()*TAU,random.randf()*TAU,0))
		block(p.call(x,y,z),leaf.x*0.11,leaf.y*0.012,leaf.z*0.07,LEAF.lightened(random.randf()*0.25))
	box.call(0.0,1.3,1.6,0.3,0.55,0.3,TRUNK)
	var crown: Vector3 = p.call(0.0,1.55,1.6)
	for k in 18:
		var turn := Basis(Vector3.UP,TAU*k/18.0+random.randf()*0.3)
		var lift := 0.9 if k%2 else 0.4
		var mid := crown+turn.x*0.85+Vector3.UP*lift*0.55
		var tip := crown+turn.x*1.7+Vector3.UP*(lift*0.55-0.2)
		var across := turn.z*0.24
		var green := FROND.lightened(random.randf()*0.2)
		for tri: Array in [[crown,mid-across,mid+across],[mid-across,tip,mid+across]]:
			triangle(tri,Vector3.UP,green,[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])

# --- open cuts ----------------------------------------------------------------

# Cream walls with a coping, where the road is already well below the ground.
func cut(line: Array,half: float) -> void:
	var wall := half-WALL-OVER
	var since := 0
	for i in line.size()-1:
		var a: Dictionary = line[i]
		var b: Dictionary = line[i+1]
		for s: float in [-1.0,1.0]:
			var g := []
			for q: Dictionary in [a,b]:
				var edge := spot(q,s*half,0)
				g.append(Relief.height(edge.x,edge.z)-q.at.y)
			if minf(g[0],g[1])<0.8:
				continue
			var t0 := maxf(g[0],0)+PARAPET+0.03
			var t1 := maxf(g[1],0)+PARAPET+0.03
			var n: Vector3 = -a.side*s
			quad(spot(a,s*wall,-0.4),spot(b,s*wall,-0.4),spot(b,s*wall,t1),spot(a,s*wall,t0),n,STUCCO)
			quad(spot(a,s*(wall-0.1),t0-0.25),spot(b,s*(wall-0.1),t1-0.25),spot(b,s*(wall-0.1),t1),spot(a,s*(wall-0.1),t0),n,TRIM)
			quad(spot(a,s*(wall-0.1),t0),spot(b,s*(wall-0.1),t1),spot(b,s*(half+0.05),t1),spot(a,s*(half+0.05),t0),Vector3.UP,TRIM)
		if b.d-line[since].d>=CHUNK or i==line.size()-2:
			save(line[(since+i+1)/2].at,outside)
			since = i+1
