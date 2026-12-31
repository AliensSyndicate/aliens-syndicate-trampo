class_name TestBlocks
extends SceneTree
# The blocks of the city: solid from corner to corner, open only where that was
# planned, and with nothing on their fronts that stops a car. Parts: planned openings
# seen roofs (measured by rays), scrape corners visits (driven with the car of the game).
const Car = preload("../world/car.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")
const Sector = preload("../world/roads/sector.gd")
const Atlas = preload("../world/roads/atlas.gd")
const Relief = preload("../world/roads/relief.gd")
const Landmarks = preload("../world/roads/landmarks.gd")
const FRAME := 1.0/60
const CARS := 40
# As fast as a car still follows a street with bends, without a driver who thinks ahead.
const PACE := 15.0
# The car is 1.86 m wide: what is open lets it in and out again.
const WIDE := 5.0
# How far from each other a wall that is seen and the one that is touched may be.
const OFF := 0.2
# Layers of what is touched and of what is seen.
const SOLID := 1
const SEEN := 512
var failed := false
var net: Network
var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var random := RandomNumberGenerator.new()
# Middle lines and half widths of all that is not level with the ground.
var steep := []
var running := 0
var driven := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	random.seed = 2503
	var words := preload("phone.gd").words()
	var parts := Array(words) if not words.is_empty() else ["planned","openings","seen","roofs","scrape","corners","visits","sunk"]
	net = load(Network.HERE)
	Relief.open()
	for e in net.edges:
		if e.structure!="solo":
			var line := PackedVector2Array()
			for p: Vector3 in e.path:
				line.append(Vector2(p.x,p.z))
			var box := Rect2(line[0],Vector2.ZERO)
			for p in line:
				box = box.expand(p)
			steep.append([line,e.width/2.0,box.grow(e.width/2.0+8)])
	for x in Plan.COUNT:
		for z in Plan.COUNT:
			var sector: Sector = load(Sector.file(Vector2i(x,z)))
			for shape: Shape3D in [sector.ground,sector.walls]:
				solid(shape,SOLID)
			if "seen" in parts or "roofs" in parts:
				for mesh: ArrayMesh in [sector.roads,sector.volumes]:
					solid(mesh.create_trimesh_shape() if mesh else null,SEEN)
	for i in 3:
		await physics_frame
	space = root.get_world_3d().direct_space_state
	for part: String in parts:
		var began := Time.get_ticks_msec()
		await call(part)
		print("[blocks] %s in %.1f s" % [part,(Time.get_ticks_msec()-began)/1000.0])
	quit(int(failed))

func solid(shape: Shape3D,layer: int) -> void:
	if not shape:
		return
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var part := CollisionShape3D.new()
	part.shape = shape
	body.add_child(part)
	root.add_child(body)

# How far from a ramp, a viaduct or a tunnel, up to 8 m.
func from_steep(p: Vector2) -> float:
	var best := 8.0
	for s: Array in steep:
		if not s[2].has_point(p):
			continue
		for i in s[0].size()-1:
			best = minf(best,Geometry2D.get_closest_point_to_segment(p,s[0][i],s[0][i+1]).distance_to(p)-s[1])
	return best

# Distance along a level ray, or -1. A second one beside it, since a ray that goes exactly
# between two triangles may miss them both.
func level(from: Vector2,to: Vector2,high: float,layer: int) -> float:
	var found := probe(from,to,high,layer)
	if found<0:
		var aside := (to-from).normalized().orthogonal()*0.03
		found = probe(from+aside,to+aside,high+0.01,layer)
	return found

func probe(from: Vector2,to: Vector2,high: float,layer: int) -> float:
	ray.from = Vector3(from.x,high,from.y)
	ray.to = Vector3(to.x,high,to.y)
	ray.collision_mask = layer
	ray.hit_back_faces = false
	var hit := space.intersect_ray(ray)
	return -1.0 if hit.is_empty() else ray.from.distance_to(hit.position)

func built() -> Array:
	return net.blocks.filter(func(b): return not b.outside and b.kind!="parque")

static func turned(line: PackedVector2Array) -> float:
	return -1.0 if Geometry2D.is_polygon_clockwise(line) else 1.0

# Points along a closed line, one every so many metres: [place, way into the outline].
static func along(line: PackedVector2Array,step: float) -> Array:
	var out := []
	var turn := turned(line)
	for i in line.size():
		var a := line[i]
		var b := line[(i+1)%line.size()]
		var count := maxi(1,roundi(a.distance_to(b)/step))
		var u := (b-a).normalized()
		if a.distance_to(b)<0.01:
			continue
		for k in count:
			out.append([a.lerp(b,(k+0.5)/count),Vector2(-u.y,u.x)*turn])
	return out

# --- the plan ----------------------------------------------------------------

# Everything that is not built has a name, and only the names that were planned.
func planned() -> void:
	var names := Atlas.PASSAGES.map(func(w): return w[0])
	for place: Array in Plan.PLACES:
		if place[1]!="axis":
			names.append(place[0])
	for e in net.edges:
		if e.structure=="viaduto":
			names.append("sob o "+e.name)
		# Nor beside the mouth of a tunnel or of any other way that leaves the ground.
		names.append("ao lado do "+e.name)
	var strange := []
	var count := 0
	var mass := 0.0
	var whole := 0.0
	for b in built():
		whole += area(b.outline)
		for m: PackedVector2Array in b.masses:
			mass += area(m)
		for o: Array in b.open:
			count += 1
			# Between the corner of the sidewalk and the round corner of a front there is less.
			if area(o[1])>12 and (o[0].is_empty() or o[0].any(func(n): return n not in names)):
				strange.append([o[0],roundi(area(o[1])),o[1][0].round()])
	check(built().size()>100 and count>10 and strange.is_empty(),"nothing is open that was not planned","%d blocks, %d open places, %.1f%% built %s" % [built().size(),count,mass/whole*100,strange.slice(0,8)])

static func area(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size():
		sum += line[i].cross(line[(i+1)%line.size()])
	return absf(sum)/2

# Seen from the sidewalk: where is there no wall?
func openings() -> void:
	var narrow := []
	var strange := []
	var looked := 0
	var count := 0
	for b in built():
		var line := along(b.outline,0.5)
		var free := []
		var mouth := []
		for s: Array in line:
			var p: Vector2 = s[0]
			looked += 1
			var high := Relief.height(p.x,p.y)+1.0
			var deep := level(p-s[1]*0.5,p+s[1]*3,high,SOLID)
			free.append(deep<0 and from_steep(p)>5)
			# Fronts stand 0.6 m behind the sidewalk.
			mouth.append(deep<0 or deep>1.6)
			# Past the tip of a block that ends in a point there is no wall either.
			for far: float in [1.5,3.0,4.5,6.0]:
				free[-1] = free[-1] and Geometry2D.is_point_in_polygon(p+s[1]*far,b.outline)
		await physics_frame
		for r: Array in runs(free):
			count += 1
			var k: int = (r[0]+r[1]/2)%line.size()
			var p: Vector2 = line[k][0]+line[k][1]*1.5
			var wide: float = r[1]*0.5
			var m := 0
			for way: int in [-1,1]:
				m = (r[0]-1 if way<0 else r[0]+r[1])%line.size()
				while wide<WIDE and mouth[m]:
					wide += 0.5
					m = (m+way)%line.size()
			if wide<WIDE:
				narrow.append([snappedf(wide,0.1),p.round()])
			if not b.get("open",[]).any(func(o): return Geometry2D.is_point_in_polygon(p,o[1])):
				strange.append([snappedf(wide,0.1),p.round()])
	check(looked>50000 and narrow.is_empty(),"no crack between two buildings","%d places, %d openings, %d narrower than %d m %s" % [looked,count,narrow.size(),WIDE,narrow.slice(0,8)])
	check(count>10 and strange.is_empty(),"every opening is a planned one","%d others %s" % [strange.size(),strange.slice(0,8)])

# Stretches of a closed list that are true: [first, how many].
static func runs(list: Array) -> Array:
	var out := []
	var size := list.size()
	if not false in list:
		return [[0,size]]
	var first := list.find(false)
	var began := -1
	for n in range(1,size+1):
		var k := (first+n)%size
		if list[k] and began<0:
			began = n
		elif not list[k] and began>=0:
			out.append([(first+began)%size,n-began])
			began = -1
	return out

# --- what is seen and what is touched -----------------------------------------

static func landmark(p: Vector2) -> bool:
	return Plan.PLACES.any(func(s): return s[1]=="site" and s[0] in Landmarks.WHO and s[0]!="Impostômetro" and absf(p.x-s[2])<s[4]/2.0+0.3 and absf(p.y-s[3])<s[5]/2.0+0.3)

# At the height of the car, of a van and of a jump: all fronts are where they look.
func seen() -> void:
	var bad := []
	var holes := []
	var looked := 0
	var worst := 0.0
	for b in built():
		for m: PackedVector2Array in b.masses:
			for s: Array in along(m,0.5):
				var p: Vector2 = s[0]
				var ground := Relief.height(p.x,p.y)
				# A landmark stands on a terrace, and only that is where cars touch it.
				for high: float in ([0.6] if landmark(p) else [0.6,2.5,7.0]):
					# Something else may stand in front, such as the deck of a viaduct.
					var touch := level(p-s[1]*0.6,p+s[1]*1.5,ground+high,SOLID)
					var look := level(p-s[1]*0.6,p+s[1]*1.5,ground+high,SEEN)
					looked += 1
					if touch<0 or look<0:
						if touch<0 and from_steep(p)<1 and look<0:
							continue
						holes.append(["solid" if touch>=0 else "seen" if look>=0 else "neither",high,p.snapped(Vector2.ONE*0.1)])
					elif from_steep(p)>1:
						worst = maxf(worst,absf(touch-look))
						if absf(touch-look)>OFF:
							bad.append([snappedf(touch-look,0.01),high,p.snapped(Vector2.ONE*0.1)])
		await physics_frame
	check(looked>100000 and holes.is_empty(),"no hole in a front","%d rays, %d wrong %s" % [looked,holes.size(),holes.slice(0,8)])
	check(bad.is_empty(),"cars touch the fronts where they are seen","at most %.2f m apart, %d wrong %s" % [worst,bad.size(),bad.slice(0,8)])

func roofs() -> void:
	var holes := []
	var looked := 0
	ray.hit_back_faces = false
	for b in built():
		for m: PackedVector2Array in b.masses:
			var from := Vector2.INF
			var to := -Vector2.INF
			for p in m:
				from = from.min(p)
				to = to.max(p)
			var x := from.x+0.7
			while x<to.x:
				var z := from.y+0.7
				while z<to.y:
					var p := Vector2(x,z)
					z += 3.1
					# Well inside, which is also sure where one place alone is counted wrong.
					if not [Vector2(0.3,0.1),Vector2(-0.1,0.3),Vector2(-0.3,-0.1),Vector2(0.1,-0.3)].all(func(o): return Geometry2D.is_point_in_polygon(p+o,m)) or from_steep(p)<1:
						continue
					var ground := Relief.height(p.x,p.y)
					# The roofs of a landmark are its own, and some are open.
					for layer in ([SOLID] if landmark(p) else [SOLID,SEEN]):
						looked += 1
						ray.from = Vector3(p.x,ground+200,p.y)
						ray.to = Vector3(p.x,ground-1,p.y)
						ray.collision_mask = layer
						var hit := space.intersect_ray(ray)
						if hit.is_empty() or hit.position.y<ground+4:
							holes.append(["solid" if layer==SOLID else "seen",p.round()])
				x += 3.1
		await physics_frame
	check(looked>100000 and holes.is_empty(),"no hole in a roof","%d rays, %d wrong %s" % [looked,holes.size(),holes.slice(0,8)])

# --- driving -------------------------------------------------------------------

# Along every front from one end to the other, both ways, always steering into it.
var jobs := []
var stops := []

func scrape() -> void:
	await along_fronts(0,1)

# In three parts, to be run at the same time.
func scrape_1() -> void:
	await along_fronts(0,3)

func scrape_2() -> void:
	await along_fronts(1,3)

func scrape_3() -> void:
	await along_fronts(2,3)

func along_fronts(part: int,of: int) -> void:
	var list := built()
	for n in range(part,list.size(),of):
		var b: Dictionary = list[n]
		var line := along(b.outline,2.0)
		var size := line.size()
		var good := []
		for k in size:
			# A front ends where the street turns the corner.
			var bend: float = line[(k+2)%size][1].angle_to(line[k-2][1])
			# And at a square: what is deeper than a car is a place of its own.
			var p: Vector2 = line[k][0]
			var wall := level(p-line[k][1]*0.5,p+line[k][1]*5,Relief.height(p.x,p.y)+1,SOLID)
			good.append(wall>=0 and from_steep(p)>7 and bend*turned(b.outline)<0.5)
		for r: Array in runs(good):
			if r[1]<12:
				continue
			var path := []
			for k in r[1]:
				path.append(line[(r[0]+k)%size])
			for way in 2:
				jobs.append(path.duplicate())
				path.reverse()
	stops.clear()
	driven = 0
	await drive_all(follow)
	check(driven>40000/of and stops.is_empty(),"no front stops a car that scrapes along it","%.1f km, stopped %d times %s" % [driven/1000,stops.size(),stops.slice(0,10)])

func drive_all(how: Callable) -> void:
	while not jobs.is_empty() or running>0:
		while running<CARS and not jobs.is_empty():
			how.call(jobs.pop_back())
		await physics_frame

func new_car(at: Vector2,way: Vector2,speed: float) -> Car:
	var car := Car.new()
	car.collision_layer = 4
	car.collision_mask = 1
	root.add_child(car)
	place(car,at,way,speed)
	return car

func place(car: Car,at: Vector2,way: Vector2,speed: float) -> void:
	car.position = Vector3(at.x,Relief.height(at.x,at.y)+0.5,at.y)
	car.rotation = Vector3(0,atan2(-way.x,-way.y),0)
	car.velocity = Vector3(way.x,0,way.y)*speed
	car.speed = speed

func follow(path: Array) -> void:
	running += 1
	var car := new_car(path[0][0]-path[0][1]*1.6,(path[1][0]-path[0][0]).normalized(),12)
	var k := 0
	var slow := 0.0
	var mark := car.position
	while k<path.size()-4:
		await physics_frame
		var at := Vector2(car.position.x,car.position.z)
		# The closest place of the front, never one that was passed already.
		for n in range(k+1,mini(k+10,path.size()-3)):
			if at.distance_to(path[n][0])<at.distance_to(path[k][0]):
				k = n
		# A metre and a half behind the front.
		var aim: Vector2 = path[k+3][0]+path[k+3][1]*1.5-at
		var ahead := Vector2(-car.basis.z.x,-car.basis.z.z)
		var before := car.position
		# Without the brake: whoever only holds the wheel should come along.
		car.drive(FRAME,clampf(ahead.angle_to(aim)*3,-1,1),false,false)
		driven += minf(before.distance_to(car.position),1)
		if car.speed>PACE:
			car.velocity *= PACE/car.speed
			car.speed = PACE
		slow += FRAME
		if car.position.distance_to(mark)>2:
			slow = 0
			mark = car.position
		elif slow>1.5:
			stops.append(at.snapped(Vector2.ONE*0.1))
			slow = 0
			k += 6
			if k>=path.size()-4:
				break
			place(car,path[k][0]-path[k][1]*1.6,(path[k+1][0]-path[k][0]).normalized(),12)
			mark = car.position
	car.queue_free()
	running -= 1

# Every place that people come to see can be reached by car: into the middle of a square
# or of a landmark that stands on open ground, and up to the front of a building. A car
# drives there from the street and back again.
const STEP := 2.0

func visits() -> void:
	stops.clear()
	var far := []
	var shut := []
	var routes := []
	for place: Array in Plan.PLACES:
		# On the other side of the ring there is only the front of the houses.
		if place[1] in ["axis","metro"] or absf(place[3])>Plan.HALF:
			continue
		var at := Vector2(place[2],place[3])
		var size := Vector2(place[4],place[5])
		var lot := Rect2(at-size/2,size)
		var open: Rect2 = lot if place[1]=="park" else Plan.halves(place)[1]
		var streets := PackedVector2Array()
		for e in net.edges:
			if e.structure!="solo":
				continue
			for p: Vector3 in e.path:
				var q := Vector2(p.x,p.z)
				if lot.grow(70).has_point(q) and from_steep(q)>4 and roomy(q):
					streets.append(q)
		var known := reached(streets,lot.grow(70))
		var spots := known.keys().filter(func(c): return open.has_point(Vector2(c)*STEP))
		if open.has_area():
			# The rest are pillars, kiosks and monuments, and what is too close to them.
			var share: float = spots.size()/(open.get_area()/STEP/STEP)
			if share<0.5:
				shut.append([place[0],snappedf(share,0.01)])
		var goal := Vector2i.ZERO
		var least := INF
		for c: Vector2i in known:
			var p := Vector2(c)*STEP
			var away := p.distance_to(open.get_center()) if open.has_area() else p.distance_to(p.clamp(lot.position,lot.end))
			if away<least:
				least = away
				goal = c
		if least>(8.0 if open.has_area() else 5.0):
			far.append([place[0],snappedf(least,0.1)])
			continue
		var line := [Vector2(goal)*STEP]
		while known[goal]!=goal:
			goal = known[goal]
			line.append(Vector2(goal)*STEP)
		# Ten metres are enough to steer the car into the direction of the way.
		if line.size()>5:
			routes.append([place[0],line])
	await physics_frame
	check(routes.size()>20 and far.is_empty(),"a car reaches every place that people come to see","%d places, too far from %s" % [routes.size(),far])
	check(shut.is_empty(),"squares and open landmarks are open to it","less than half of %s" % [shut])
	for r: Array in routes:
		jobs.append(r)
		var back: Array = r[1].duplicate()
		back.reverse()
		jobs.append([r[0]+", there",back])
	await drive_all(travel)
	check(stops.is_empty(),"and drives there and back","stuck at %s" % [stops])

func roomy(p: Vector2) -> bool:
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = 1.9
	shape.collision_mask = SOLID
	var high := Relief.height(p.x,p.y)
	shape.transform.origin = Vector3(p.x,high+2.5,p.y)
	if not space.intersect_shape(shape,1).is_empty():
		return false
	# And ground on all sides, not the open cut of a ramp.
	ray.collision_mask = SOLID
	ray.hit_back_faces = false
	for off: Vector2 in [Vector2.ZERO,Vector2(1.5,0),Vector2(-1.5,0),Vector2(0,1.5),Vector2(0,-1.5)]:
		ray.from = Vector3(p.x+off.x,high+1,p.y+off.y)
		ray.to = Vector3(p.x+off.x,high-1,p.y+off.y)
		if space.intersect_ray(ray).is_empty():
			return false
	return true

# All that a car gets to from the streets without leaving `area`: each cell and the one before.
func reached(streets: PackedVector2Array,area: Rect2) -> Dictionary:
	var out := {}
	for p in streets:
		var first := Vector2i((p/STEP).round())
		if roomy(Vector2(first)*STEP):
			out[first] = first
	var queue := out.keys()
	var i := 0
	while i<queue.size():
		var c: Vector2i = queue[i]
		i += 1
		for way: Vector2i in [Vector2i.RIGHT,Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN,Vector2i(1,1),Vector2i(-1,1),Vector2i(1,-1),Vector2i(-1,-1)]:
			var n := c+way
			var p := Vector2(n)*STEP
			if out.has(n) or not area.has_point(p) or not roomy(p) or not roomy(p-Vector2(way)*STEP/2):
				continue
			out[n] = c
			queue.append(n)
	return out

func travel(job: Array) -> void:
	running += 1
	var line: Array = job[1]
	var car := new_car(line[0],(line[2]-line[0]).normalized(),4)
	var k := 0
	var time := 0.0
	var mark := car.position
	var still := 0.0
	var back := 0.0
	while k<line.size()-2 and time<line.size()*STEP/2+12:
		await physics_frame
		var at := Vector2(car.position.x,car.position.z)
		for n in range(k+1,mini(k+6,line.size())):
			if at.distance_to(line[n])<at.distance_to(line[k])+0.5:
				k = n
		var aim: Vector2 = line[mini(k+3,line.size()-1)]-at
		var ahead := Vector2(-car.basis.z.x,-car.basis.z.z)
		var turn := clampf(ahead.angle_to(aim)*3,-1,1)
		# With its nose against a wall it goes back a little, as anybody would.
		still = 0.0 if car.position.distance_to(mark)>1 else still+FRAME
		if still==0:
			mark = car.position
		if still>0.8:
			back = 1.2
			still = 0
			mark = car.position
		back -= FRAME
		car.drive(FRAME,-turn if back>0 else turn,back>0,false)
		if car.speed>7:
			car.velocity *= 7/car.speed
			car.speed = 7
		time += FRAME
	if k<line.size()-2:
		stops.append([job[0],Vector2(car.position.x,car.position.z).round()])
	car.queue_free()
	running -= 1

# Something heavy on top of a car may press it through the asphalt, which has nothing
# under it. It comes back up where it was: see world/car.gd.
func sunk() -> void:
	var lost := []
	for at: Vector2 in [Vector2(-79,172),Vector2(0,17),Vector2(-300,690)]:
		var car := new_car(at,Vector2.RIGHT,0)
		car.position.y -= 2.4
		for i in 90:
			await physics_frame
			car.drive(FRAME,0,false,false)
		var off := car.position.y-Relief.height(car.position.x,car.position.z)
		if absf(off)>0.3 or Vector2(car.position.x,car.position.z).distance_to(at)>30:
			lost.append([at,car.position.round(),snappedf(off,0.1)])
		car.queue_free()
	check(lost.is_empty(),"a car pressed through the ground comes back on top of it",lost)

# Straight into every inner corner at full speed, and out of it backwards.
func corners() -> void:
	stops.clear()
	var count := 0
	for b in built():
		for m: PackedVector2Array in b.masses:
			var turn := turned(m)
			for i in m.size():
				var u := (m[i]-m[i-1]).normalized()
				var v := (m[(i+1)%m.size()]-m[i]).normalized()
				if u.cross(v)*turn> -0.2 or from_steep(m[i])<6:
					continue
				# Out of the corner, between both walls.
				var out := (v-u).normalized()
				count += 1
				for lean: float in [-0.5,0.0,0.5]:
					jobs.append([m[i],out.rotated(lean)])
	await drive_all(ram)
	check(count>20 and stops.is_empty(),"a car driven into a corner comes out again","%d corners, stuck in %d %s" % [count,stops.size(),stops.slice(0,10)])

func ram(job: Array) -> void:
	running += 1
	var out: Vector2 = job[1]
	var car := new_car(job[0]+out*5,-out,22)
	for i in 50:
		await physics_frame
		car.drive(FRAME,0,false,false)
	var inside := car.position
	var away := 0.0
	for i in 150:
		await physics_frame
		car.drive(FRAME,0.4 if i>70 else 0.0,true,false)
		away = maxf(away,car.position.distance_to(inside))
	if away<2:
		stops.append(job[0].snapped(Vector2.ONE*0.1))
	car.queue_free()
	running -= 1
