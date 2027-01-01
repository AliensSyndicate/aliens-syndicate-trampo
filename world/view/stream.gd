extends Node3D
# Keeps in memory only the squares of the city that are needed: the solid ground and
# the complete streets and buildings around every player. The rest is drawn with the
# distant version, which is always there (see distance.gd). Whoever goes fast gets
# the squares ahead of them earlier.
const Plan = preload("../city_plan.gd")
const Sector = preload("../roads/sector.gd")
const City = preload("../city.gd")
const Distance = preload("distance.gd")
const Profile = preload("profile.gd")
const Materials = preload("../materials/city_surface_materials.gd")
# Every square closer than this to a player is in memory, whatever the profile.
const SOLID := 300.0
# And up to here it is solid: farther than vehicles, people and wreckage live. See
# Traffic.GONE. A profile that sees farther has more squares in memory, but never in the
# world of the physics: one body more is enough for a match to go another way.
const FIRM := 280.0
# A square stays until it is this much farther than what brought it.
const KEEP := 70.0
# Seconds of the way ahead that are asked for. With nitro, 31 m/s, that is 125 m more.
const AHEAD := 4.0
# Added to the need of the squares that must be solid.
const FIRST := 10000.0
# Physics steps between looks at the map.
const EVERY := 6
# Nobody goes this far in one step: it is another place, and it cannot wait.
const JUMP := 40.0
# Metres from top to bottom of the screen, seen from above, that call for the complete
# city. With more than that the distant one is just as good.
const CLOSE_UP := 500.0
# Where near and distant take turns there is a margin, so that they do not flicker.
const MARGIN := 10.0
# When the phone runs out of memory the complete squares end here, as in the lowest profile.
const LEAN := 260.0

class Cell:
	var id: Vector2i
	var bounds: Rect2
	var box: AABB
	var far: MeshInstance3D
	# What place() has put there while the square is loaded.
	var parts: Array[Node] = []
	var looks: Array[MeshInstance3D] = []
	var bodies: Array[Node] = []
	var ready := false
	var firm := false
	var asked := false
	# How badly it is needed, the last time that somebody looked. See need().
	var need := 0.0
	# Its file while only half of it is in place.
	var half: Sector

var city: Node3D
var cells: Dictionary[Vector2i,Cell] = {}
var paint := StandardMaterial3D.new()
var last := PackedVector3Array()
var beat := 0
# Remote parts of a local match need only the collision shapes, no scenery.
var driver_bodies: Dictionary[Vector2i,StaticBody3D] = {}
# Seen from above, where distance to the camera means nothing.
var aerial := false
# The tests can have all of the city, complete, to compare.
var pinned := false
# The phone has complained about its memory in this match.
var lean := false
var map := Rect2()
# For the diagnosis: how many times the game had to wait for a square, the most that each
# part of putting one in place took, in milliseconds, and how many came and went.
var stalls := 0
var longest := {}
var arrivals := 0
var departures := 0

func setup(owner: Node3D) -> void:
	city = owner
	name = "Distance"
	# The map can be looked at while the match is paused.
	process_mode = PROCESS_MODE_ALWAYS
	var all: Distance = load(Distance.HERE)
	if all.stamp!=city.road_graph.stamp or all.look!=Distance.looks():
		push_error("world/view/distance.res is out of date; run: tools/godot --headless -s tools/view.gd")
	# The picture of the ground, which already has the colours of the materials.
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.88
	for id: Vector2i in city.sectors:
		var c := Cell.new()
		var i := id.x*Plan.COUNT+id.y
		c.id = id
		c.bounds = Plan.bounds(id)
		c.box = all.boxes[i]
		c.far = MeshInstance3D.new()
		c.far.mesh = all.meshes[i]
		c.far.set_surface_override_material(0,paint)
		if c.far.mesh.get_surface_count()>1:
			c.far.set_surface_override_material(1,Materials.buildings())
		c.far.custom_aabb = c.box
		c.far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c.far)
		var hides := OccluderInstance3D.new()
		hides.occluder = all.occluders[i]
		add_child(hides)
		cells[id] = c
	adjust()

# After a change of profile.
func adjust() -> void:
	paint.albedo_texture = Profile.open().fit_texture(load(Distance.GROUND))
	for c: Cell in cells.values():
		dress(c)

# Metres up to where the complete squares are seen.
func detail() -> float:
	return minf(Profile.open().detail,LEAN) if lean else Profile.open().detail

# The system closes a game that does not give memory back when it is asked to. All that
# is not needed right now goes, and for the rest of the match less is kept. The solid
# ground is not touched: it belongs to the match.
func slim() -> void:
	lean = true
	var spots := PackedVector2Array()
	for p in last:
		spots.append(Vector2(p.x,p.z))
	for c: Cell in cells.values():
		if c.ready and not pinned and need(c,spots,detail())<0:
			drop(c)
		else:
			dress(c)

func _notification(what: int) -> void:
	if what==NOTIFICATION_OS_MEMORY_WARNING and city:
		slim()

# Which of the two versions is seen from how far.
func dress(c: Cell) -> void:
	var turn: float = 0.0 if aerial or pinned else detail()
	for look in c.looks:
		look.visibility_range_end = turn
		look.visibility_range_end_margin = MARGIN if turn else 0.0
		if look.name.begins_with("Details"):
			var near: float = City.DETAILS*Profile.open().lod
			look.visibility_range_end = minf(turn,near) if turn else near
	c.far.visible = not (turn==0 and c.ready)
	c.far.visibility_range_begin = turn if c.ready else 0.0
	c.far.visibility_range_begin_margin = MARGIN if turn and c.ready else 0.0

static func gap(area: Rect2,p: Vector2) -> float:
	return p.distance_to(p.clamp(area.position,area.end))

# Where everybody is, will be soon and a little later.
static func reached(places: PackedVector3Array,speeds: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in places.size():
		var at := Vector2(places[i].x,places[i].z)
		var way := Vector2(speeds[i].x,speeds[i].z)*AHEAD
		for part: float in [0.0,0.5,1.0]:
			out.append(at+way*part)
	return out

# How badly a square is needed: metres to spare, negative when it is not. What must be
# solid comes before anything that is only to be seen.
func need(c: Cell,spots: PackedVector2Array,far: float) -> float:
	var low := c.bounds.position
	var high := c.bounds.end
	var middle := (low+high)/2
	var beside := INF
	var away := INF
	for p in spots:
		beside = minf(beside,p.distance_squared_to(p.clamp(low,high)))
		away = minf(away,p.distance_squared_to(middle))
	var solid := SOLID-sqrt(beside)
	var seen := far+MARGIN*2-sqrt(away)
	if aerial and map.intersects(c.bounds):
		seen = maxf(seen,1.0)
	return solid+FIRST if solid>0 else maxf(solid,seen)

# Once for each physics step, with everybody whose surroundings matter here: the
# player of this phone, or on a server all of them.
func step(places: PackedVector3Array,speeds: PackedVector3Array) -> void:
	var moved := last.size()!=places.size()
	for i in places.size():
		moved = moved or places[i].distance_squared_to(last[i])>JUMP*JUMP
	if moved:
		arrive(places)
	last = places.duplicate()
	beat += 1
	if beat%EVERY==0:
		plan(places,speeds)
		harden(places)
	elif beat%EVERY==EVERY/2:
		settle()
	# Never let anybody drive into a hole, whatever happened to the reading.
	for i in places.size():
		for p: Vector3 in [places[i],places[i]+speeds[i]*0.6]:
			var c := cells[Plan.sector(p)]
			if not c.ready:
				stalls += 1
				put(c)
				harden(places)

# With the match paused nobody moves, but the map does.
func _process(_dt: float) -> void:
	if not aerial or not get_tree().paused:
		return
	beat += 1
	if beat%EVERY==0:
		var still := PackedVector3Array()
		still.resize(last.size())
		plan(last,still)
	elif beat%EVERY==EVERY/2:
		settle()

# All the solid ground of a place, now.
func arrive(places: PackedVector3Array) -> void:
	last = places.duplicate()
	var wanted: Array[Cell] = []
	for c: Cell in cells.values():
		for p in places:
			if not c.ready and gap(c.bounds,Vector2(p.x,p.z))<SOLID:
				wanted.append(c)
				break
	for c in wanted:
		put(c)
	harden(places)

# The ground becomes solid, or no longer is, by distance alone.
func harden(places: PackedVector3Array) -> void:
	var now := Time.get_ticks_usec()
	for c: Cell in cells.values():
		if not c.ready:
			continue
		var least := INF
		for p in places:
			least = minf(least,gap(c.bounds,Vector2(p.x,p.z)))
		if c.firm==(least<FIRM+(10.0 if c.firm else 0.0)):
			continue
		c.firm = not c.firm
		for body in c.bodies:
			if c.firm:
				city.sectors[c.id].add_child(body)
			else:
				city.sectors[c.id].remove_child(body)
		note("solid",now)

func ask(c: Cell) -> void:
	if not c.asked:
		c.asked = true
		ResourceLoader.load_threaded_request(Sector.file(c.id))

func plan(places: PackedVector3Array,speeds: PackedVector3Array) -> void:
	var far := detail()
	var queue := []
	var spots := reached(places,speeds)
	var dropped := 0
	var max_drop := 3 if loaded()>24 else 1
	for c: Cell in cells.values():
		var spare := need(c,spots,far)
		c.need = spare
		if spare>0 and not c.ready and not c.asked and not c.half:
			queue.append([spare,c])
		elif spare<(0.0 if lean else -KEEP) and c.ready and not pinned and dropped<max_drop:
			var now := Time.get_ticks_usec()
			drop(c)
			note("leaving",now)
			dropped += 1
	queue.sort_custom(func(a,b): return a[0]>b[0])
	for item: Array in queue.slice(0,4):
		ask(item[1])

# One of those that have finished loading takes its place: the one most needed.
func settle() -> void:
	var now := Time.get_ticks_usec()
	var next: Cell = null
	for c: Cell in cells.values():
		if c.half:
			put(c)
			note("buildings",now)
			return
		if c.asked and (not next or c.need>next.need) and ResourceLoader.load_threaded_get_status(Sector.file(c.id))!=ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			next = c
	if next:
		begin(next)
		note("ground",now)

func note(what: String,since: int) -> void:
	longest[what] = maxf(longest.get(what,0.0),(Time.get_ticks_usec()-since)/1000.0)

# First the ground, still unseen, and in another step the buildings: both at once
# would be felt while driving.
func begin(c: Cell) -> void:
	var now := Time.get_ticks_usec()
	var path := Sector.file(c.id)
	if c.asked:
		c.half = ResourceLoader.load_threaded_get(path)
		c.asked = false
	if not c.half:
		c.half = load(path)
	note("read",now)
	c.parts = City.place(city.sectors[c.id],c.half,true,false,false,city.road_graph.stamp)
	c.parts[0].hide()

func put(c: Cell) -> void:
	if not c.half:
		begin(c)
	c.parts.append_array(City.place(city.sectors[c.id],c.half,false,true,false))
	c.half = null
	c.ready = true
	c.looks.assign(c.parts.filter(func(n): return n is MeshInstance3D))
	c.bodies.assign(c.parts.filter(func(n): return n is StaticBody3D))
	for look in c.looks:
		look.show()
		look.custom_aabb = c.box
	dress(c)
	arrivals += 1

func drop(c: Cell) -> void:
	for node in c.parts:
		node.queue_free()
	c.parts.clear()
	c.looks.clear()
	c.bodies.clear()
	c.ready = false
	c.firm = false
	departures += 1
	dress(c)

# The view from above needs what is under it, unless it shows so much of the city
# that the distant version is just as good.
func look_down(on: bool,area := Rect2()) -> void:
	map = area if on and area.size.y<CLOSE_UP else Rect2()
	if on!=aerial:
		aerial = on
		for c: Cell in cells.values():
			dress(c)

# Is the solid ground there now?
func solid(at: Vector2) -> bool:
	return cells[Plan.sector(Vector3(at.x,0,at.y))].firm

func loaded() -> int:
	return cells.values().reduce(func(sum,c): return sum+int(c.ready),0)

func keep_collisions(cars: Array) -> void:
	var spots := PackedVector3Array()
	for car: Node3D in cars:
		spots.append(car.position)
	var wanted := Plan.nearby(spots,24.0)
	for id: Vector2i in driver_bodies.keys():
		if not wanted.has(id) or cells[id].firm:
			driver_bodies[id].queue_free()
			driver_bodies.erase(id)
	for id: Vector2i in wanted:
		if cells[id].firm or driver_bodies.has(id):
			continue
		var sector: Sector = load(Sector.file(id))
		var body := StaticBody3D.new()
		var owner_id := body.create_shape_owner(body)
		for shape in [sector.ground,sector.walls]:
			if shape:
				body.shape_owner_add_shape(owner_id,shape)
		driver_bodies[id] = body
		add_child(body)

# A thread may still be reading for a match that is over.
func _exit_tree() -> void:
	for c: Cell in cells.values():
		for node in c.parts:
			if not node.get_parent():
				node.free()
		if c.asked:
			ResourceLoader.load_threaded_get(Sector.file(c.id))
			c.asked = false
