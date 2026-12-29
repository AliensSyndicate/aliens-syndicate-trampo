class_name TestBlocks
extends SceneTree
# The blocks of the city: solid from corner to corner, open only where that was
# planned, and with nothing on their fronts that stops a car. Parts: planned openings
# seen roofs (measured by rays), scrape corners (driven with the car of the game).
const Car = preload("../world/car.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")
const Sector = preload("../world/roads/sector.gd")
const Atlas = preload("../world/roads/atlas.gd")
const Relief = preload("../world/roads/relief.gd")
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
	var parts := Array(words) if not words.is_empty() else ["planned","openings","seen","roofs","scrape","corners"]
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
				for high: float in [0.6,2.5,7.0]:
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
					for layer in [SOLID,SEEN]:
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
