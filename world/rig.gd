extends Node3D
# A vehicle made of parts, modelled for this game (tools/vehicles): the body in one
# mesh, every wheel on a hub of its own, the fork of a motorbike and the bed of the tow
# truck. Three levels of detail. All of them are painted by the fleet material, with the
# colours of each one in instance parameters. Only for the eyes: the vehicle is the body
# of the traffic that holds it.
const VehicleMaterials = preload("materials/vehicle_materials.gd")
const PATH := "res://art/vehicles/%s%s.glb"
const SUFFIX := ["","_lod1","_lod2"]
# Up to how far each level is drawn, in metres. The last one has no end.
const REACH := {"moto_scooter":[25.0,60.0,0.0],"moto_street":[25.0,60.0,0.0],"spin_taxi":[35.0,80.0,0.0],
	"vuc_bongo":[40.0,90.0,0.0],"bus_eletrico":[50.0,110.0,0.0],"guincho_accelo":[45.0,100.0,0.0]}
const LOCK := 0.6

# For each model: the levels, each with the meshes and where they go.
static var library := {}

var id: String
var lean := Node3D.new()
var skins: Array[MeshInstance3D] = []
# The hubs that steer and, for each wheel, what turns: see _wheel().
var wheels: Array[Dictionary] = []
var fork: Node3D
var axis := Vector3.UP
var bed: Node3D
var wheelbase := 2.6
var last := Vector3.INF
var nose := 0.0
var turn := 0.0
var steer := 0.0
var tip := 0.0

# The parts of one file, by what moves them.
static func _read(file: String,far: bool) -> Dictionary:
	var scene: Node3D = load(file).instantiate()
	var still := SurfaceTool.new()
	var folding := SurfaceTool.new()
	var forked := SurfaceTool.new()
	var made := {wheels=[],head=Vector3.ZERO,hinge=Vector3.ZERO}
	var forks := false
	var beds := false
	for found: Node in scene.find_children("*","Node3D",true,false):
		var piece := found as MeshInstance3D
		var place := Transform3D.IDENTITY
		var node: Node = found
		var steered := false
		var folds := false
		# The riders of the files gave way to the people of the crowd: see rider.gd.
		var ridden := false
		while node!=scene:
			ridden = ridden or node.name==&"rider"
			place = (node as Node3D).transform*place
			steered = steered or node.name==&"steer"
			folds = folds or node.name==&"bed"
			node = node.get_parent()
		if ridden:
			continue
		if found.name==&"steer":
			made.head = place.origin
		if found.name==&"bed":
			made.hinge = place.origin
		if not piece:
			continue
		var name_ := String(piece.name)
		if name_.begins_with("wheel") and not far:
			made.wheels.append({name=name_,mesh=piece.mesh,place=place,steered=steered})
			continue
		for surface in piece.mesh.get_surface_count():
			if steered and not far:
				forked.append_from(piece.mesh,surface,place)
				forks = true
			elif folds:
				# Around its own hinge.
				folding.append_from(piece.mesh,surface,place)
				beds = true
			else:
				still.append_from(piece.mesh,surface,place)
	made.body = still.commit()
	if beds:
		var back := Transform3D(Basis.IDENTITY,-made.hinge)
		var around := SurfaceTool.new()
		around.append_from(folding.commit(),0,back)
		made.bed = around.commit()
	if forks:
		var back := Transform3D(Basis.IDENTITY,-made.head)
		var around := SurfaceTool.new()
		around.append_from(forked.commit(),0,back)
		made.fork = around.commit()
	for part: String in ["body","bed","fork"]:
		if made.has(part):
			(made[part] as ArrayMesh).surface_set_material(0,VehicleMaterials.master())
	for wheel: Dictionary in made.wheels:
		(wheel.mesh as ArrayMesh).surface_set_material(0,VehicleMaterials.master())
	scene.free()
	return made

static func open(model: String) -> Array:
	if not library.has(model):
		var levels := []
		for level in 3:
			# Far away nobody sees a wheel turn: there the wheels are part of the body.
			levels.append(_read(PATH%[model,SUFFIX[level]],level==2))
		library[model] = levels
	return library[model]

func _init(model: String) -> void:
	id = model
	name = "Vehicle"
	lean.name = "Body"
	add_child(lean)
	var levels := open(model)
	var near: Dictionary = levels[0]
	if near.has("fork"):
		fork = Node3D.new()
		fork.name = "SteeringPivot"
		fork.position = near.head
		lean.add_child(fork)
	if near.has("bed"):
		bed = Node3D.new()
		bed.name = "Bed"
		bed.position = near.hinge
		lean.add_child(bed)
	var front := 0.0
	var rear := 0.0
	var count := Vector2i.ZERO
	for wheel: Dictionary in near.wheels:
		var at: Vector3 = wheel.place.origin
		var forward: bool = String(wheel.name).begins_with("wheel_f")
		if forward:
			front += at.z
			count.x += 1
		else:
			rear += at.z
			count.y += 1
		var pivot := Node3D.new()
		var spun := Node3D.new()
		var mesh_: ArrayMesh = wheel.mesh
		pivot.name = String(wheel.name).trim_prefix("wheel_").to_upper()+("Steering" if forward else "Hub")
		spun.name = "Wheel"
		if wheel.steered and fork:
			pivot.position = at-fork.position
			fork.add_child(pivot)
		else:
			pivot.position = at
			lean.add_child(pivot)
		pivot.add_child(spun)
		spun.basis = wheel.place.basis
		wheels.append({pivot=pivot,spun=spun,rest=wheel.place.basis,at=at,front=forward,
			radius=mesh_.get_aabb().size.y*0.5,forked=wheel.steered and fork!=null})
	if count.x>0 and count.y>0:
		wheelbase = rear/count.y-front/count.x
	if fork:
		# The fork leans back: the handlebar turns around it.
		for wheel: Dictionary in wheels:
			if wheel.forked:
				axis = (fork.position-wheel.at).normalized()
	for level in 3:
		var made: Dictionary = levels[level]
		_draw(lean,made.body,level)
		if made.has("fork"):
			_draw(fork,made.fork,level)
		if made.has("bed"):
			_draw(bed,made.bed,level)
		var i := 0
		for wheel: Dictionary in made.wheels:
			_draw(wheels[i].spun,wheel.mesh,level)
			i += 1

func _draw(under: Node3D,mesh_: Mesh,level: int) -> void:
	var reach: Array = REACH[id]
	var instance := MeshInstance3D.new()
	instance.mesh = mesh_
	instance.visibility_range_begin = reach[level-1] if level>0 else 0.0
	instance.visibility_range_end = reach[level]
	# The far level is too small to be worth its shadow.
	if level==2:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(instance)
	skins.append(instance)

func paint(body: Color,accent: Color) -> void:
	for skin in skins:
		VehicleMaterials.paint_instance(skin,body,accent)

func lights(braking: bool,hazard: bool) -> void:
	for skin in skins:
		VehicleMaterials.set_lights(skin,0.0,1.0 if braking else 0.0,0.0,1.0 if hazard else 0.0)

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		last = Vector3.INF
		return
	var at := global_position
	var forward := -global_basis.z
	var yaw := atan2(forward.x,forward.z)
	var moved := at-last
	# Put somewhere else at once, or seen for the first time: nothing to roll.
	if last!=Vector3.INF and moved.length_squared()<16:
		var covered := moved.dot(forward)
		turn = fposmod(turn-covered,10000.0)
		if dt>0:
			var turned := wrapf(yaw-nose,-PI,PI)
			if absf(covered)>0.02:
				# The angle of the front wheels that would give this bend.
				steer = lerpf(steer,clampf(atan(turned/covered*wheelbase),-LOCK,LOCK),1-exp(-10*dt))
			if fork:
				# A bike leans into the bend, and comes back up as it straightens.
				var into := clampf(atan(covered/dt*turned/dt/9.8),-0.55,0.55)
				tip = lerpf(tip,into,1-exp(-6*dt))
	last = at
	nose = yaw
	lean.rotation.z = tip
	if fork:
		# A leaning bike needs little handlebar.
		fork.basis = Basis(axis,steer*(1.0-minf(0.7,absf(tip)*2)))
	for wheel: Dictionary in wheels:
		if wheel.front and not wheel.forked:
			# Ackermann: the inner wheel turns more than the outer one.
			var angle := 0.0
			if absf(steer)>0.001:
				angle = atan(wheelbase/(wheelbase/tan(steer)+wheel.at.x))
			(wheel.pivot as Node3D).rotation.y = angle
		(wheel.spun as Node3D).basis = Basis(Vector3.RIGHT,fposmod(turn/wheel.radius,TAU))*wheel.rest
