extends MultiMeshInstance3D
# Simple shadows under the vehicles that are beyond the real ones. The people have
# their own, see crowd/cast.gd.
const Profile = preload("profile.gd")
const Body = preload("../traffic_body.gd")
# How much wider than the vehicle, and how far above the street.
const SPREAD := 0.35
const LIFT := 0.05
# Metres above its place at which the shadow of a flying one is gone.
const HIGH := 5.0
var paint := ShaderMaterial.new()
var buffer := PackedFloat32Array()

func setup(room: int) -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	paint.shader = preload("shade.gdshader")
	quad.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	multimesh.instance_count = room
	multimesh.custom_aabb = AABB(Vector3(-2000,-200,-2000),Vector3(4000,500,4000))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	buffer.resize(room*12)

func adjust(profile: Profile) -> void:
	paint.set_shader_parameter("from",profile.shadows*0.9)

# Where the vehicles are now. The car has its origin on the ground, the others in
# their middle.
func follow(vehicles: Array[Body],car: Node3D,size: Vector3) -> void:
	buffer.fill(0)
	lay(0,car.transform,car.position.y,size)
	for i in vehicles.size():
		var npc := vehicles[i]
		if npc.visible and not npc.loose:
			lay(i+1,npc.transform,npc.position.y-npc.size.y/2,npc.size)
	multimesh.buffer = buffer

func lay(i: int,frame: Transform3D,low: float,size: Vector3) -> void:
	var x := frame.basis.x*(size.x+SPREAD)
	var z := frame.basis.z*(size.z+SPREAD)
	var y := frame.basis.y
	var at := frame.origin
	var k := i*12
	buffer[k] = x.x; buffer[k+1] = y.x; buffer[k+2] = z.x; buffer[k+3] = at.x
	buffer[k+4] = x.y; buffer[k+5] = y.y; buffer[k+6] = z.y; buffer[k+7] = low+LIFT
	buffer[k+8] = x.z; buffer[k+9] = y.z; buffer[k+10] = z.z; buffer[k+11] = at.z
