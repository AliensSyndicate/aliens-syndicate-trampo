extends Node3D
const C = preload("circuit.gd")
const ROAD := Color("394457")
const WHITE := Color("fff5db")
const GOLD := Color("ffbc2d")
const WALK := Color("c1baad")
const GLASS := Color("375670")
# Visuals are split into sectors so that only the ones in view are drawn.
const SECTOR := 60.0
var sectors := {}
var faces := PackedVector3Array()
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 904
	streets()
	quad(Vector3(-350,-7,-350),Vector3(350,-7,-350),Vector3(350,-7,350),Vector3(-350,-7,350),Color("858b92"))
	blocks()
	# Optional launch ramp on the outer eastbound lane.
	quad(Vector3(-12,-5,141),Vector3(-4,-3,141),Vector3(-4,-3,146),Vector3(-12,-5,146),GOLD,true)
	for i in 4:
		var a := Vector3(-11+i*2,-4.72+i*0.5,141)
		var b := a+Vector3(0.48,0.12,0)
		quad(a,b,b+Vector3.BACK*5,a+Vector3.BACK*5,ROAD)
	boundaries()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.88
	for tool: SurfaceTool in sectors.values():
		tool.generate_normals()
		tool.index()
		var visual := MeshInstance3D.new()
		visual.mesh = tool.commit()
		visual.mesh.surface_set_material(0,mat)
		add_child(visual)
	# Collision stays in one piece, exactly as drawn.
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var ground := StaticBody3D.new()
	ground.add_child(collider)
	add_child(ground)

func sector(at: Vector3) -> SurfaceTool:
	var cell := Vector2i(floori(at.x/SECTOR),floori(at.z/SECTOR))
	if not sectors.has(cell):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		sectors[cell] = tool
	return sectors[cell]

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,solid := false) -> void:
	var tool := sector((a+c)/2)
	tool.set_color(tint)
	tool.set_smooth_group(-1)
	for v in [a,b,c,a,c,d]:
		tool.add_vertex(v)
		if solid:
			faces.append(v)

func slab(x: float,z: float,w: float,l: float,tint: Color,y := 0.0,solid := false) -> void:
	var up := Vector3.UP*y
	quad(C.point(x,z)+up,C.point(x+w,z)+up,C.point(x+w,z+l)+up,C.point(x,z+l)+up,tint,solid)

func box(base: Vector3,size: Vector3,tint: Color,solid := false) -> void:
	var x := Vector3.RIGHT*size.x
	var z := Vector3.BACK*size.z
	var y := Vector3.UP*size.y
	var a := base-(x+z)*0.5
	var corners := [a,a+x,a+x+z,a+z]
	quad(a+y,a+x+y,a+x+z+y,a+z+y,tint,solid)
	for i in 4:
		var b: Vector3 = corners[i]
		var c: Vector3 = corners[(i+1)%4]
		quad(b,c,c+y,b+y,tint,solid)

func streets() -> void:
	for x in [-80,0,80]:
		for z in range(-100,100,2):
			slab(x-8,z,16,2,ROAD,0,true)
			if z >= -8 and z < 8:
				continue
			for dx in [-0.22,0.10,-7.65,7.5]:
				slab(x+dx,z,0.13,2,GOLD if absf(dx)<1 else WHITE,0.025)
			if z%6 == 0 and abs(z)>14:
				for dx in [-4,4]:
					slab(x+dx,z,0.14,2,WHITE,0.03)
		for side in [-1,1]:
			for n in 14:
				slab(x-6.8+n,side*10-1.4,0.55,2.8,WHITE,0.035)
	for x in [-72,8]:
		slab(x,-8,64,16,ROAD,0,true)
		for dz in [-0.22,0.1,-7.65,7.5]:
			slab(x,dz,64,0.14,GOLD if absf(dz)<1 else WHITE,0.025)
		for n in 14:
			for offset in [1,60]:
				slab(x+offset,n-6.8,3,0.55,WHITE,0.035)
		for dx in range(6,58,6):
			for dz in [-4,4]:
				slab(x+dx,dz,2,0.14,WHITE,0.03)
	for side in [-1,1]:
		for end in [-1,1]:
			var center := C.point(side*C.R,end*C.END)
			for i in 64:
				var a := Vector3(cos(i*PI/64),0,end*sin(i*PI/64))
				var b := Vector3(cos((i+1)*PI/64),0,end*sin((i+1)*PI/64))
				if end < 0:
					var swap := a
					a = b
					b = swap
				var inside: bool = (side == 1 and i >= 32) or (side == -1 and i < 32)
				ring(center,a,b,32,40 if inside else 48,ROAD,0,true)
				ring(center,a,b,0,32,WALK,0,true)
				if inside:
					continue
				for r in [32.4,39.8,40.1,47.5]:
					ring(center,a,b,r,r+0.14,GOLD if absf(r-40)<1 else WHITE,0.03)
				if i%3 == 0:
					for r in [36,44]:
						ring(center,a,b,r,r+0.15,WHITE,0.03)
				var p := center+a*48
				var q := center+b*48
				var up := Vector3.UP*1.6
				quad(q,p,p+up,q+up,GOLD if i%4<2 else ROAD,true)
				quad(p,q,q+up,p+up,ROAD,true)

func ring(o: Vector3,a: Vector3,b: Vector3,r: float,s: float,tint: Color,y: float,solid := false) -> void:
	o.y += y
	quad(o+a*r,o+a*s,o+b*s,o+b*r,tint,solid)

func blocks() -> void:
	for x in [-40,40]:
		for z in range(-100,100,2):
			if z < -8 or z >= 8:
				slab(x-32,z,64,2,WALK,0,true)
		for end in [-1,1]:
			for side in [-1,1]:
				for j in 5:
					tower(x+side*19,end*(20+j*18),18,16,rng.randi_range(4,11))
			tower(x,end*109,29,19,13)
	for side in [-1,1]:
		for j in range(-6,7):
			tower(side*104,j*19,22,18,rng.randi_range(5,14))
		for j in range(-7,8):
			tower(j*19,side*177,17,21,rng.randi_range(6,20))

func tower(x: float,z: float,w: float,l: float,floors: int) -> void:
	var base := C.point(x,z)
	var tint: Color = [Color("e7ce9b"),Color("e5845b"),Color("b4c6cc"),Color("efe5cd"),Color("78aba9")][rng.randi_range(0,4)]
	box(base-Vector3.UP*2,Vector3(w,5,l),GLASS,true)
	box(base+Vector3.UP*3,Vector3(w+0.8,0.55,l+0.8),tint)
	box(base+Vector3.UP*3.5,Vector3(w,floors*3,l),tint,true)
	for i in floors:
		box(base+Vector3.UP*(4.1+3*i),Vector3(w+0.08,1.55,l+0.08),GLASS)
	for k in [-0.43,-0.2,0.2,0.43]:
		box(base+Vector3(w*k,3.5,0),Vector3(0.45,floors*3,l+0.22),tint)
		box(base+Vector3(0,3.5,l*k),Vector3(w+0.22,floors*3,0.45),tint)
	box(base+Vector3.UP*(3.5+3*floors),Vector3(w*0.4,2,l*0.4),WALK)

func boundaries() -> void:
	for end in [-1,1]:
		# Fill the interior of each fork up to the straight outer connector.
		for side in [-1,1]:
			var center := C.point(side*40,end*100)
			for i in 32:
				var a := center+Vector3(-side*cos(i*PI/64),0,end*sin(i*PI/64))*40
				var b := center+Vector3(-side*cos((i+1)*PI/64),0,end*sin((i+1)*PI/64))*40
				var c := C.point(b.x,end*140)
				var d := C.point(a.x,end*140)
				if side == end:
					quad(a,b,c,d,ROAD,true)
				else:
					quad(d,c,b,a,ROAD,true)
		slab(-40,140 if end==1 else -148,80,8,ROAD,0,true)
		for x in range(-40,40,2):
			box(C.point(x+1,end*148.4),Vector3(2,1.6,0.8),GOLD if x%4==0 else ROAD,true)
		slab(-40,end*147.6,80,0.15,WHITE,0.03)
		for x in range(-36,37,6):
			slab(x,end*140,2,0.16,WHITE,0.03)
	for side in [-1,1]:
		for z in range(-100,100,2):
			box(C.point(side*88.4,z+1)-Vector3.UP,Vector3(0.8,2.5,2.02),GOLD if z%6==0 else WALK,true)
