extends Node3D
const Body = preload("traffic_body.gd")
const Flow = preload("flow.gd")
const Signals = preload("signals.gd")
const C = preload("circuit.gd")
const COLORS := [Color("e34936"),Color("158887"),Color("f9edca"),Color("2874ce"),Color("bdc3c9"),Color("942d53")]
const HATCH := Vector3(1.85,1.5,4.1)
# Chaos budget: past it, props topple whole instead of splitting.
const MAX_PIECES := 45
const MAX_BREAKS := 4
var flow := Flow.new()
var lights := Signals.new()
var fleet: Array[Body] = []
var broken: Array[Body] = []
var props: Array[Body] = []
var cards := true
var turn := 0
var probe := PhysicsShapeQueryParameters3D.new()
var room := PhysicsShapeQueryParameters3D.new()
var impacts := 0
var breaks := 0
# Microseconds spent in step(), read and cleared by metrics.gd.
var cost := 0

func _ready() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.89,1.48,4.95)
	probe.shape = shape
	probe.collision_mask = 26
	room.shape = BoxShape3D.new()
	room.collision_mask = 22
	add_child(lights)
	for lane in 4:
		var count := 14 if lane<2 else 6
		for i in count:
			var type: int = [1,0,2,1,3,1,2,1,0,1][i%10]
			var npc := spawn(type,COLORS[(i+lane*3)%COLORS.size()])
			npc.lane = lane
			flow.groups[lane].append(npc)
			npc.preferred_lane = Flow.OUTER if i%3==0 else Flow.INNER
			npc.baseline = (18.0 if lane<2 else 12.0) + i*flow.lengths[lane]/count
	for item in preload("layout.gd").props():
		place(item[0],Transform3D(Basis(Vector3.UP,item[3]),C.point(item[1],item[2])))
	for post in Signals.posts():
		var body := place(Body.Kind.SIGNAL,post[1])
		lights.mount(body.model,body.size.y,post[0])
	reset()

func spawn(kind: int,paint: Color) -> Body:
	var npc := Body.new()
	npc.setup(kind,paint)
	add_child(npc)
	fleet.append(npc)
	return npc

func place(kind: int,ground: Transform3D) -> Body:
	var prop := spawn(kind,Color.WHITE)
	prop.original = ground.translated(Vector3.UP*(prop.size.y/2+0.015))
	prop.next_slot = prop.original
	props.append(prop)
	return prop

func restore(npc: Body) -> void:
	npc.repair()
	npc.transform = npc.next_slot

func reset() -> void:
	impacts = 0
	breaks = 0
	broken.clear()
	lights.reset()
	flow.reset()
	for npc in fleet:
		npc.motion = Vector3.ZERO
		restore(npc)

# Cards seen from straight above would vanish, so the aerial view keeps models.
func billboards(on: bool) -> void:
	cards = on
	if not on:
		for prop in props:
			prop.stand_in(false)

# A few props per tick are enough to follow the camera.
func detail(cam: Camera3D) -> void:
	turn = (turn+1)%16
	for i in range(turn,props.size(),16):
		var away := cam.position.distance_to(props[i].position)
		props[i].stand_in(cards and away>Body.FAR-(6.0 if props[i].distant else 0.0),cam.position)

func can_break() -> bool:
	var pieces := 0
	for npc in broken:
		pieces += npc.fragments.size()
	breaks += 1
	return breaks<=MAX_BREAKS and pieces<MAX_PIECES

func step(dt: float,car: CharacterBody3D,cam: Camera3D) -> void:
	var began := Time.get_ticks_usec()
	breaks = 0
	broken.clear()
	var hazards: Array = [Flow.Hazard.new(car.transform,HATCH,car.velocity,car)]
	for npc in fleet:
		if npc.loose:
			broken.append(npc)
			if npc.lane>=0:
				hazards.append(Flow.Hazard.new(npc.transform,npc.size,npc.linear_velocity,npc))
	lights.step(dt)
	flow.advance(dt,lights,hazards)
	for group in flow.groups:
		for npc: Body in group:
			npc.next_slot = flow.slot(npc)
			if not npc.loose:
				npc.motion = (npc.next_slot.origin-npc.position)/dt
				npc.transform = npc.next_slot
	for npc in broken:
		recover(npc,dt,car,cam)
	detail(cam)
	hit(car)
	cost += Time.get_ticks_usec()-began

# Wrecks and debris return to their place only far away and out of sight.
func recover(npc: Body,dt: float,car: Node3D,cam: Camera3D) -> void:
	# Thrown over the boundary: stop simulating it, the usual rules bring it back.
	if npc.position.y<-14 and not npc.freeze:
		npc.freeze = true
	var seen := npc.detector.is_on_screen() or car.position.distance_to(npc.position)<32
	for piece in npc.fragments:
		if cam.is_position_in_frustum(piece.position) or car.position.distance_to(piece.position)<32:
			seen = true
	npc.unseen = 0.0 if seen else npc.unseen+dt
	if npc.unseen<(30.0 if npc.lane<0 else 5.0) or car.position.distance_to(npc.next_slot.origin)<40:
		return
	for end in [-0.5,0.0,0.5]:
		if cam.is_position_in_frustum(npc.next_slot*Vector3(0,0,npc.size.z*end)):
			return
	room.shape.size = npc.size+Vector3(0.4,-0.1,0.4)
	room.transform = npc.next_slot
	room.exclude = [npc.get_rid()]
	if get_world_3d().direct_space_state.intersect_shape(room,1).is_empty():
		restore(npc)

func hit(car: CharacterBody3D) -> void:
	var origin := car.position+Vector3.UP*0.8
	probe.transform = Transform3D(car.basis,origin)
	for result in get_world_3d().direct_space_state.intersect_shape(probe,16):
		var npc := result.collider as Body
		if not npc:
			# Loose debris is kicked aside, out of the view, and never slows the driver.
			var piece: RigidBody3D = result.collider
			if piece.linear_velocity.length()<car.speed*0.5:
				var side := 1.0 if (piece.position-origin).dot(car.basis.x)>=0 else -1.0
				piece.linear_velocity = car.velocity*0.6+car.basis.x*side*(3+car.speed*0.25)+Vector3.UP
		elif npc.loose:
			car.velocity -= npc.shove(car.velocity,origin)
		else:
			npc.strike(car.velocity,origin)
			if npc.loose:
				impacts += 1
				car.velocity *= 1-npc.resistance()
