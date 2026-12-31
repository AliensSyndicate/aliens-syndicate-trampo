extends Node3D
# Whoever rides a motorbike: one of the grown-ups of the crowd, sitting on it. A blow
# that sets the bike loose throws them off, to fly, roll, lie for a while and get up.
# Back on the seat when the bike is repaired. Only for the eyes: nothing collides with
# them and the match does not depend on where they end up.
const Cast = preload("crowd/cast.gd")
const Profile = preload("view/profile.gd")

enum State { SEATED, FLY, SLIDE, DOWN, UP }
# Layer of the ground and of the walls.
const SOLID := 1
const GRAVITY := 9.8
# Metres per second lost in each second of rolling on the ground.
const DRAG := 7.0
# Slower than this, they only topple over.
const TOPPLE := 3.0
const LIE := 1.6
# Share of the clip of the fall that is skipped by who is already rolling.
const LOW := 0.55

static var pack: Resource
static var material: ShaderMaterial

var body: RigidBody3D
var seat: String
var clips: Dictionary
var state := State.SEATED
var velocity := Vector3.ZERO
var clock := 0.0
var clip := ""
var frame := 0.0
var old := 0.0
var left := 0.0
var row := 0
var manys: Array[MultiMesh] = []

static func _open() -> void:
	if pack:
		return
	Cast.library()
	pack = load("res://world/crowd/rider.res")
	material = Cast.material.duplicate()
	material.set_shader_parameter("bones",pack.get_meta("bones"))
	material.set_shader_parameter("pages",Profile.open().fit_pages(load("res://world/crowd/pages.png")))

# Who it is and how they are dressed come from the number of the vehicle, so that
# every player of the match sees the same.
func _init(seed_id: int,model: String,bike: RigidBody3D,reach: Array) -> void:
	_open()
	name = "Rider"
	body = bike
	seat = model
	var riders: Array = pack.get_meta("riders")
	var who: Dictionary = riders[posmod(seed_id*7+3,riders.size())]
	clips = who.clips
	var type: Dictionary = Cast.library()[who.type]
	row = int(type.look)+posmod(seed_id*5,int(type.looks))
	for level in 3:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = type.meshes[level]
		many.instance_count = 1
		many.set_instance_transform(0,Transform3D.IDENTITY)
		many.custom_aabb = AABB(Vector3(-1.2,-0.4,-1.2),Vector3(2.4,2.6,2.4))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = material
		node.visibility_range_begin = reach[level-1] if level>0 else 0.0
		node.visibility_range_end = reach[level]
		if level>0:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		manys.append(many)
	_sit()

func _sit() -> void:
	state = State.SEATED
	top_level = false
	# The people of the crowd face +z and the vehicles -z.
	transform = Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
	clip = seat
	frame = float(clips[seat][0])
	left = 0.0
	_show()

func _play(title: String,from := 0.0) -> void:
	old = frame
	left = 0.999
	clip = title
	clock = from
	_advance(0.0,false)

func _advance(dt: float,looped: bool) -> void:
	clock += dt
	left = maxf(0.0,left-dt*6.0)
	var data: Array = clips[clip]
	var count := int(data[1])
	var at := int(clock*float(data[2]))
	frame = float(data[0])+float(posmod(at,count) if looped else mini(at,count-1))

func _length(title: String) -> float:
	return float(clips[title][1])/float(clips[title][2])

func _show() -> void:
	var custom := Color(frame,old,minf(left,0.999),row)
	for many in manys:
		many.set_instance_custom_data(0,custom)

func throw_off() -> void:
	var here := global_position
	var push := body.linear_velocity
	var flat := Vector3(push.x,0,push.z).limit_length(13.0)
	var speed := flat.length()
	top_level = true
	global_position = here
	var way := flat/speed if speed>0.1 else -body.global_basis.x
	# Feet behind, head first the way of the blow.
	global_basis = Basis(Vector3.UP,atan2(way.x,way.z))
	if speed<TOPPLE:
		velocity = way*1.2+Vector3.UP*1.0
		state = State.FLY
		_play("down")
		return
	velocity = way*(speed*0.85+1.0)+Vector3.UP*clampf(2.0+speed*0.22,2.5,4.8)
	state = State.FLY
	_play("roll")

func _floor(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*1.2,at+Vector3.DOWN*30.0,SOLID)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position.y if hit else at.y

# Moves them, stopping at walls, and lets them fall. True when on the ground.
func _move(dt: float) -> bool:
	var at := global_position
	velocity.y -= GRAVITY*dt
	var step := Vector3(velocity.x,0,velocity.z)*dt
	if step.length_squared()>0.00001:
		var chest := at+Vector3.UP*0.6
		var query := PhysicsRayQueryParameters3D.create(chest,chest+step+step.normalized()*0.35,SOLID)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit and absf(hit.normal.y)<0.7:
			velocity.x = 0.0
			velocity.z = 0.0
			step = Vector3.ZERO
	at += step
	var ground := _floor(at)
	at.y += velocity.y*dt
	var down := at.y<=ground
	if down:
		at.y = ground
		velocity.y = 0.0
	global_position = at
	return down

func _physics_process(dt: float) -> void:
	if state==State.SEATED:
		visible = not body.parked
		if not body.loose or body.parked:
			return
		throw_off()
	elif not body.loose:
		_sit()
		return
	else:
		var flat := Vector2(velocity.x,velocity.z)
		match state:
			State.FLY:
				_advance(dt,clip=="roll")
				if _move(dt):
					if clip=="roll":
						state = State.SLIDE
					else:
						state = State.DOWN
			State.SLIDE:
				var speed := flat.length()
				var slower := maxf(0.0,speed-DRAG*dt)
				velocity.x *= slower/maxf(speed,0.001)
				velocity.z *= slower/maxf(speed,0.001)
				# The faster they go, the faster they turn over.
				_advance(dt*clampf(speed/6.0,0.6,1.5),true)
				_move(dt)
				if slower<1.5:
					state = State.DOWN
					_play("down",_length("down")*LOW)
			State.DOWN:
				velocity.x = move_toward(velocity.x,0.0,DRAG*dt)
				velocity.z = move_toward(velocity.z,0.0,DRAG*dt)
				_move(dt)
				_advance(dt,false)
				if clock>_length("down")+LIE:
					state = State.UP
					_play("up")
			State.UP:
				_advance(dt,false)
	_show()
