extends RefCounted
# How the squares are laid out: paved paths where people walk, a round place in the
# middle, and beds of grass between them. Everything stays level, so cars go anywhere.
# tools/roads.gd paints this as a picture for the ground (see city_roads.gdshader), and
# grounds.gd keeps the people on the paths.
const Plan = preload("../city_plan.gd")
const Massing = preload("massing.gd")
const Se = preload("../se/layout.gd")
const Ibirapuera = preload("../ibirapuera/layout.gd")
const HERE := "res://world/roads/gardens.png"
# Pixels on each side of the picture, which shows all of the map.
const SIDE := 1024
# Metres on each side of an edge that the picture can tell apart.
const REACH := 4.0
# Half the width of the paths, and what goes around all of the square.
const PATH := 2.7
const BORDER := 5.6
# Metres around the cars at the start of a match without any bed.
const START := 27.0

class Park:
	var line: PackedVector2Array
	var box: Rect2
	var middle: Vector2
	# Radius of the round place, and of the path that goes around farther out.
	var place: float
	var ring: float
	# Directions of the paths that lead to the streets.
	var ways: Array[Vector2] = []
	# Buildings in the square.
	var built: Array[Rect2] = []
	# A Praça da Sé tem desenho próprio: world/se.
	var se := false
	# O Parque Ibirapuera também: world/ibirapuera.
	var custom := false

var parks: Array[Park] = []

func _init(lines: Array) -> void:
	for line: PackedVector2Array in lines:
		var p := Park.new()
		p.line = line
		p.box = Rect2(line[0],Vector2.ZERO)
		for q in line:
			p.box = p.box.expand(q)
		p.middle = p.box.get_center()
		if not Geometry2D.is_point_in_polygon(p.middle,line):
			p.middle = Massing.middle(line)
		for place: Array in Plan.PLACES:
			var at := Vector2(place[2],place[3])
			if place[1]=="site" and Geometry2D.is_point_in_polygon(at,line):
				p.built.append(Rect2(at-Vector2(place[4],place[5])/2,Vector2(place[4],place[5])))
		if Geometry2D.is_point_in_polygon(Ibirapuera.MIDDLE,line):
			p.custom = true
			p.middle = Ibirapuera.MIDDLE
			parks.append(p)
			continue
		var free := edge(p,p.middle)
		var size := Massing.area(line)
		p.place = clampf(free*0.36,7,16)
		p.ring = p.place+13.0 if free>p.place+22 else 0.0
		var many := 8 if size>10000 else (6 if size>5000 else 5)
		if Geometry2D.is_point_in_polygon(Vector2.ZERO,line):
			# The Praça da Sé: the ten cars in the middle.
			p.se = true
			p.middle = Vector2.ZERO
			p.place = START
			p.ring = 0
			many = 10
		# The first one goes to the corner that is farthest away.
		var far := 0
		for i in line.size():
			if line[i].distance_to(p.middle)>line[far].distance_to(p.middle):
				far = i
		var turn := (line[far]-p.middle).angle()
		for k in many:
			p.ways.append(Vector2.from_angle(turn+k*TAU/many))
		parks.append(p)

static func edge(p: Park,at: Vector2) -> float:
	var best := INF
	for i in p.line.size():
		best = minf(best,Geometry2D.get_closest_point_to_segment(at,p.line[i],p.line[(i+1)%p.line.size()]).distance_to(at))
	return best if Geometry2D.is_point_in_polygon(at,p.line) else -best

func around(at: Vector2) -> Park:
	for p in parks:
		if p.box.has_point(at) and Geometry2D.is_point_in_polygon(at,p.line):
			return p
	return null

# Metres into a bed, or out of all of them when negative.
func bed(at: Vector2,p := around(at)) -> float:
	if not p:
		return -REACH
	if p.se:
		return Se.bed(at)
	if p.custom:
		return minf(edge(p,at)-2.5,Ibirapuera.grass(at))
	var u := at-p.middle
	var away := u.length()
	var in_ := minf(edge(p,at)-BORDER,away-p.place)
	if p.ring>0:
		in_ = minf(in_,absf(away-p.ring)-PATH)
	for way in p.ways:
		if u.dot(way)>0:
			in_ = minf(in_,absf(u.cross(way))-PATH)
	for r in p.built:
		in_ = minf(in_,at.distance_to(at.clamp(r.position,r.end))-5.0)
	return in_

# Metres into the round place, where the ground has its pattern.
func pattern(at: Vector2,p := around(at)) -> float:
	return p.place-1.2-at.distance_to(p.middle) if p and not p.se else -REACH

# Points along the paths of a square, about so far apart.
func trails(line: PackedVector2Array,step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in parks:
		if p.line!=line:
			continue
		if p.custom:
			out.append_array(Ibirapuera.walks(step))
			continue
		for way in p.ways:
			var d := step
			while d<p.box.size.length():
				out.append(p.middle+way*d)
				d += step
		for r: float in [p.place-2.0,p.ring]:
			if r>0:
				var many := ceili(TAU*r/step)
				for k in many:
					out.append(p.middle+Vector2.from_angle(k*TAU/many)*r)
	return out

# Red: the beds. Green: the pattern. Half is the edge of either.
func picture() -> Image:
	var image := Image.create_empty(SIDE,SIDE,false,Image.FORMAT_RGB8)
	image.fill(Color(0,0,0))
	var wide := Plan.GRID*2/SIDE
	for p in parks:
		var from := ((p.box.position+Vector2.ONE*Plan.GRID)/wide).floor()-Vector2.ONE*2
		var to := ((p.box.end+Vector2.ONE*Plan.GRID)/wide).ceil()+Vector2.ONE*2
		for x in range(int(from.x),int(to.x)+1):
			for y in range(int(from.y),int(to.y)+1):
				var at := (Vector2(x,y)+Vector2.ONE*0.5)*wide-Vector2.ONE*Plan.GRID
				image.set_pixel(x,y,Color(clampf(0.5+bed(at,p)/REACH/2,0,1),clampf(0.5+pattern(at,p)/REACH/2,0,1),0))
	return image
