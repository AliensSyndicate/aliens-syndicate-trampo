extends RefCounted
# Builds the faces of the Estação da Luz into one mesh, see station.gdshader for the kinds.
const PLAIN := 0
const BRICK := 1
const STONE := 2
const GLASS := 3
const LIT := 4
const ROOF := 5
const GRAVEL := 6
const FLOOR := 7
const DARK := 8

var points := PackedVector3Array()
var normals := PackedVector3Array()
var inks := PackedColorArray()
var uvs := PackedVector2Array()
var kinds := PackedVector2Array()

# Seen from the side n points to.
func triangle(a: Vector3,b: Vector3,c: Vector3,n: Vector3,ink: Color,kind: int) -> void:
	if (c-a).cross(b-a).dot(n)<0:
		var t := b
		b = c
		c = t
	for p: Vector3 in [a,b,c]:
		points.append(p)
		normals.append(n)
		inks.append(ink)
		kinds.append(Vector2(kind,0))
		if absf(n.y)>0.75:
			uvs.append(Vector2(p.x,p.z))
		elif absf(n.x)>absf(n.z):
			uvs.append(Vector2(p.z,p.y))
		else:
			uvs.append(Vector2(p.x,p.y))

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3,ink: Color,kind := PLAIN) -> void:
	triangle(a,b,c,n,ink,kind)
	triangle(a,c,d,n,ink,kind)

# From one corner to the other; the bottom is left out.
func box(x0: float,x1: float,y0: float,y1: float,z0: float,z1: float,ink: Color,kind := PLAIN) -> void:
	var p := func(i: int,j: int,k: int) -> Vector3: return Vector3([x0,x1][i],[y0,y1][j],[z0,z1][k])
	quad(p.call(0,0,1),p.call(1,0,1),p.call(1,1,1),p.call(0,1,1),Vector3.BACK,ink,kind)
	quad(p.call(1,0,0),p.call(0,0,0),p.call(0,1,0),p.call(1,1,0),Vector3.FORWARD,ink,kind)
	quad(p.call(1,0,1),p.call(1,0,0),p.call(1,1,0),p.call(1,1,1),Vector3.RIGHT,ink,kind)
	quad(p.call(0,0,0),p.call(0,0,1),p.call(0,1,1),p.call(0,1,0),Vector3.LEFT,ink,kind)
	quad(p.call(0,1,1),p.call(1,1,1),p.call(1,1,0),p.call(0,1,0),Vector3.UP,ink,kind)

# A square bar from a to b.
func beam(a: Vector3,b: Vector3,thick: float,ink: Color) -> void:
	var way := (b-a).normalized()
	var u := way.cross(Vector3.UP if absf(way.y)<0.95 else Vector3.RIGHT).normalized()*thick/2
	var v := way.cross(u).normalized()*thick/2
	for f: Array in [[u,v],[-u,v],[v,u],[-v,u]]:
		quad(a+f[0]-f[1],b+f[0]-f[1],b+f[0]+f[1],a+f[0]+f[1],f[0].normalized(),ink)

# A round thing around the upright through `at`: rings as [height, radius].
func turned(at: Vector3,rings: Array,sides: int,ink: Color,kind := PLAIN) -> void:
	for i in rings.size()-1:
		for k in sides:
			var a := TAU*k/sides
			var b := TAU*(k+1)/sides
			var u := Vector3(cos(a),0,sin(a))
			var v := Vector3(cos(b),0,sin(b))
			var low: Vector3 = at+Vector3.UP*rings[i][0]
			var high: Vector3 = at+Vector3.UP*rings[i+1][0]
			quad(low+u*rings[i][1],low+v*rings[i][1],high+v*rings[i+1][1],high+u*rings[i+1][1],(u+v).normalized(),ink,kind)

func ball(at: Vector3,r: float,ink: Color,kind := PLAIN) -> void:
	turned(at,[[-r,0.0],[-r*0.7,r*0.72],[0.0,r],[r*0.7,r*0.72],[r,0.0]],8,ink,kind)

# A four-sided roof: the eaves, and a smaller rectangle at the top.
func hip(x: float,z: float,y0: float,w: float,d: float,y1: float,tw: float,td: float,ink: Color,kind := ROOF) -> void:
	var at := func(i: int,a: float,b: float,y: float) -> Vector3:
		var s: Array = [[-1,1],[1,1],[1,-1],[-1,-1]][i%4]
		return Vector3(x+s[0]*a/2,y,z+s[1]*b/2)
	for i in 4:
		var n: Vector3 = [Vector3.BACK,Vector3.RIGHT,Vector3.FORWARD,Vector3.LEFT][i]
		quad(at.call(i,w,d,y0),at.call(i+1,w,d,y0),at.call(i+1,tw,td,y1),at.call(i,tw,td,y1),(n+Vector3.UP*0.6).normalized(),ink,kind)
	quad(at.call(0,tw,td,y1),at.call(1,tw,td,y1),at.call(2,tw,td,y1),at.call(3,tw,td,y1),Vector3.UP,ink,kind)

# An arched opening on a wall: `at` is the middle of its foot, `out` leaves the wall,
# `wide` across, the arch starts `spring` up. `rim` is the stone around it, if any.
func arch(at: Vector3,out: Vector3,wide: float,spring: float,ink: Color,kind: int,rim := Color.TRANSPARENT,thick := 0.4) -> void:
	var side := Vector3.UP.cross(out)
	var r := wide/2
	var p := func(x: float,y: float,d: float) -> Vector3: return at+side*x+Vector3.UP*y+out*d
	quad(p.call(-r,0,0.06),p.call(r,0,0.06),p.call(r,spring,0.06),p.call(-r,spring,0.06),out,ink,kind)
	for i in 10:
		var a := PI*i/10
		var b := PI*(i+1)/10
		triangle(p.call(0,spring,0.06),p.call(cos(a)*r,spring+sin(a)*r,0.06),p.call(cos(b)*r,spring+sin(b)*r,0.06),out,ink,kind)
		if rim.a>0:
			var o := r+thick
			quad(p.call(cos(a)*r,spring+sin(a)*r,0.18),p.call(cos(a)*o,spring+sin(a)*o,0.18),p.call(cos(b)*o,spring+sin(b)*o,0.18),p.call(cos(b)*r,spring+sin(b)*r,0.18),out,rim,STONE if thick>0.3 else PLAIN)
	if rim.a>0:
		for s: int in [-1,1]:
			quad(p.call(s*r,0,0.18),p.call(s*(r+thick),0,0.18),p.call(s*(r+thick),spring,0.18),p.call(s*r,spring,0.18),out,rim,STONE if thick>0.3 else PLAIN)

func mesh(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = inks
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = kinds
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	out.surface_set_material(0,material)
	return out
