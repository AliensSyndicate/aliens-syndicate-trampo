extends Node3D
# The police car, a Hyundai Creta modelled for this game (tools/creta/creta.py): three
# levels of detail, each a body in one mesh and four wheels apart. The wheels roll with
# the road covered, the front ones turn with the bend and the light bar blinks red and
# blue. Only for the eyes: the vehicle is the body of the traffic that holds it.
const FILES := ["res://art/police/creta_police.glb","res://art/police/creta_police_lod1.glb",
	"res://art/police/creta_police_lod2.glb"]
# Up to how far each level is drawn, in metres. The last one has no end.
const REACH := [35.0,80.0,0.0]
const RADIUS := 0.3449
# Where the wheels turn, as in the model: front left, front right, rear left, rear right.
const HUBS := [Vector3(-0.780,0.3449,-1.305),Vector3(0.780,0.3449,-1.305),
	Vector3(-0.782,0.3449,1.305),Vector3(0.782,0.3449,1.305)]
const LOCK := 0.55

# For each level: the body, the two sides of the light bar and one wheel.
static var levels: Array[Dictionary] = []

# One hub for each wheel: it steers, and the wheels inside it roll.
var hubs: Array[Node3D] = []
var last := Vector3.INF
var nose := 0.0
var turn := 0.0
var steer := 0.0
# The two sides of the light bar, at each level, lit one at a time.
var sirens: Array = [[],[]]
var lit: Array[StandardMaterial3D] = []
var clock := 0.0

static func open() -> void:
	if not levels.is_empty():
		return
	# Every level is painted with the same atlas: keep one copy of each material.
	var shared := {}
	for file: String in FILES:
		var scene: Node3D = load(file).instantiate()
		var tools := {}
		for found: Node in scene.find_children("*","MeshInstance3D",true,false):
			var piece := found as MeshInstance3D
			var group := "body"
			var place := Transform3D.IDENTITY
			var node: Node = piece
			while node!=scene:
				place = (node as Node3D).transform*place
				node = node.get_parent()
			var name_ := String(piece.name)
			if name_.begins_with("pneu") or name_.begins_with("aro") or name_.begins_with("disco"):
				# One wheel is enough: the front left one, around its own axle.
				if not name_.ends_with("de"):
					continue
				group = "wheel"
				place = piece.transform
			for surface in piece.mesh.get_surface_count():
				var material: Material = piece.mesh.surface_get_material(surface)
				if material:
					material = shared.get_or_add(material.resource_name,material)
				var into := group
				if material and material.resource_name.begins_with("creta_siren"):
					into = "red" if material.resource_name.ends_with("red") else "blue"
				var key := [into,material]
				if not tools.has(key):
					tools[key] = SurfaceTool.new()
				(tools[key] as SurfaceTool).append_from(piece.mesh,surface,place)
		scene.free()
		var made := {}
		for key: Array in tools:
			var into: String = key[0]
			made[into] = (tools[key] as SurfaceTool).commit(made.get(into))
			(made[into] as ArrayMesh).surface_set_material((made[into] as ArrayMesh).get_surface_count()-1,key[1])
		levels.append(made)

func _init() -> void:
	open()
	for spot: Vector3 in HUBS:
		var hub := Node3D.new()
		hub.position = spot
		add_child(hub)
		hubs.append(hub)
	for side in 2:
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color("ff3a3a") if side==0 else Color("4a8cff")
		lit.append(glow)
	for level in levels.size():
		var made: Dictionary = levels[level]
		_draw(self,made.body,level)
		for side in 2:
			sirens[side].append(_draw(self,made[["red","blue"][side]],level))
		for i in hubs.size():
			var tyre := _draw(hubs[i],made.wheel,level)
			# The model is a left wheel: on the right it is turned about.
			tyre.basis = Basis(Vector3.UP,PI if i%2 else 0.0)

func _draw(under: Node3D,mesh: Mesh,level: int) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.visibility_range_begin = REACH[level-1] if level>0 else 0.0
	instance.visibility_range_end = REACH[level]
	# The far level is too small to be worth its shadow.
	if level==2:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	under.add_child(instance)
	return instance

func _process(dt: float) -> void:
	if not is_visible_in_tree():
		last = Vector3.INF
		return
	clock += dt
	var half := 0 if fposmod(clock,0.6)<0.3 else 1
	for side in 2:
		for lamp: MeshInstance3D in sirens[side]:
			lamp.material_override = lit[side] if side==half else null
	var at := global_position
	var forward := -global_basis.z
	var yaw := atan2(forward.x,forward.z)
	var moved := at-last
	# Put somewhere else at once, or seen for the first time: nothing to roll.
	if last!=Vector3.INF and moved.length_squared()<16:
		var covered := moved.dot(forward)
		turn = fposmod(turn-covered/RADIUS,TAU)
		if absf(covered)>0.02 and dt>0:
			# The angle of the front wheels that would give this bend.
			var bend := atan(wrapf(yaw-nose,-PI,PI)/covered*(HUBS[2].z-HUBS[0].z))
			steer = lerpf(steer,clampf(bend,-LOCK,LOCK),1-exp(-10*dt))
	last = at
	nose = yaw
	for i in hubs.size():
		if i<2:
			hubs[i].rotation.y = steer
		for tyre: MeshInstance3D in hubs[i].get_children():
			tyre.basis = Basis(Vector3.RIGHT,turn)*Basis(Vector3.UP,PI if i%2 else 0.0)
