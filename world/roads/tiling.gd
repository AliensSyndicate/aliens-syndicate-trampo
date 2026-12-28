extends RefCounted
# Triangles of an area: the first `rim` points are its outline, in order, and the
# others lie loose inside. Every side of the outline stays a side of a triangle, so
# whatever is on the other side of it fits. Between those limits the triangles are
# as regular as can be (Delaunay).
var points: PackedVector2Array
var rim: int
var triangles: Array[PackedInt32Array] = []
# Directed edge to its triangle.
var owner := {}

func _init(all: PackedVector2Array,outline: int) -> void:
	points = all
	rim = outline
	var ears := Geometry2D.triangulate_polygon(points.slice(0,rim))
	for i in range(0,ears.size(),3):
		put([ears[i],ears[i+1],ears[i+2]])
	var open := []
	for t in triangles:
		for k in 3:
			open.append(Vector2i(t[k],t[(k+1)%3]))
	legal(open)
	for p in range(rim,points.size()):
		insert(p)

func turn(a: int,b: int,c: int) -> float:
	return (points[b]-points[a]).cross(points[c]-points[a])

func put(t: Array) -> void:
	if turn(t[0],t[1],t[2])<0:
		t = [t[0],t[2],t[1]]
	for k in 3:
		owner[Vector2i(t[k],t[(k+1)%3])] = triangles.size()
	triangles.append(PackedInt32Array(t))

func drop(i: int) -> void:
	var t := triangles[i]
	for k in 3:
		owner.erase(Vector2i(t[k],t[(k+1)%3]))
	triangles[i] = PackedInt32Array()

func insert(p: int) -> void:
	for i in triangles.size():
		var t := triangles[i]
		if t.is_empty() or turn(t[0],t[1],p)<=0 or turn(t[1],t[2],p)<=0 or turn(t[2],t[0],p)<=0:
			continue
		drop(i)
		for k in 3:
			put([t[k],t[(k+1)%3],p])
		legal([Vector2i(t[0],t[1]),Vector2i(t[1],t[2]),Vector2i(t[2],t[0])])
		return

# Swaps the diagonal wherever the other one is better.
func legal(open: Array) -> void:
	var guard := 0
	while not open.is_empty() and guard<200000:
		guard += 1
		var e: Vector2i = open.pop_back()
		var back := Vector2i(e.y,e.x)
		if not owner.has(e) or not owner.has(back):
			continue
		var c := far(owner[e],e)
		var d := far(owner[back],back)
		if turn(e.x,d,c)<=1e-5 or turn(d,e.y,c)<=1e-5:
			continue
		var a := points[e.x]
		var b := points[e.y]
		var seen := absf((a-points[c]).angle_to(b-points[c]))+absf((a-points[d]).angle_to(b-points[d]))
		if seen<=PI+1e-5:
			continue
		drop(owner[e])
		drop(owner[back])
		put([e.x,d,c])
		put([d,e.y,c])
		open.append_array([Vector2i(e.x,d),Vector2i(d,e.y),Vector2i(e.y,c),Vector2i(c,e.x)])

func far(i: int,e: Vector2i) -> int:
	for v in triangles[i]:
		if v!=e.x and v!=e.y:
			return v
	return -1
