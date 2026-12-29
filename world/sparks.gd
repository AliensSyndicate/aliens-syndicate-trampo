extends MultiMeshInstance3D
# Chips, dust and tire smoke of the player's car. They are drawn together, with the
# material that vehicles and props already use, so they bring no shader of their own.
# There is never more than ROOM of them, they are small and gone within a second:
# nothing here may hide the street. Only for the eyes: they touch nothing.
const Mesher = preload("mesher.gd")
const Profile = preload("view/profile.gd")
const ROOM := 72
const DUST := Color("b9b2a4")
const SMOKE := Color("d8d8dc")
const HOT := Color("ffb347")
const PULL := 14.0

class Bit:
	var at: Vector3
	var speed: Vector3
	var size: float
	var age := 0.0
	var life: float
	var paint: Color
	# Smoke and dust hang in the air and grow. Chips fall.
	var light: bool
	var turn: Basis

var bits: Array[Bit] = []
var share := 1.0
var random := RandomNumberGenerator.new()
var buffer := PackedFloat32Array()

func _ready() -> void:
	var tool := Mesher.new()
	tool.box(Vector3.ZERO,Vector3.ONE,Color.WHITE)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = tool.commit()
	multimesh.instance_count = ROOM
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB(Vector3(-2000,-200,-2000),Vector3(4000,500,4000))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	buffer.resize(ROOM*16)
	share = Profile.open().particles

func clear() -> void:
	bits.clear()

func add(at: Vector3,speed: Vector3,size: float,life: float,paint: Color,light: bool) -> void:
	if bits.size()>=ROOM:
		return
	var bit := Bit.new()
	bit.at = at
	bit.speed = speed
	bit.size = size
	bit.life = life
	bit.paint = paint.srgb_to_linear()
	bit.light = light
	bit.turn = Basis(Vector3(random.randf(),random.randf(),random.randf()+0.1).normalized(),random.randf()*TAU)
	bits.append(bit)

# Chips that fly the way of the blow, more of them the harder it was.
func burst(at: Vector3,push: Vector3,paint: Color) -> void:
	var force := push.length()
	if force<3:
		return
	var way := push/force
	for i in int(clampf(force*0.7,3,18)*share):
		var loose := Vector3(random.randf_range(-1,1),random.randf_range(0.1,1),random.randf_range(-1,1))
		add(at+loose*0.2,way*force*random.randf_range(0.2,0.6)+loose*(2+force*0.16),random.randf_range(0.05,0.13),random.randf_range(0.35,0.75),HOT if i%3==0 else paint,false)

func puff(at: Vector3,speed: Vector3,paint: Color,size := 0.3) -> void:
	add(at,speed+Vector3(random.randf_range(-0.6,0.6),random.randf_range(0.5,1.2),random.randf_range(-0.6,0.6)),size*random.randf_range(0.7,1.2),random.randf_range(0.4,0.7),paint,true)

func _process(dt: float) -> void:
	if bits.is_empty():
		if multimesh.visible_instance_count!=0:
			multimesh.visible_instance_count = 0
		return
	var k := 0
	var kept: Array[Bit] = []
	for bit in bits:
		bit.age += dt
		if bit.age>=bit.life:
			continue
		kept.append(bit)
		if bit.light:
			bit.speed *= exp(-2.5*dt)
		else:
			bit.speed.y -= PULL*dt
		bit.at += bit.speed*dt
		var u := bit.age/bit.life
		var size := bit.size*(sin(minf(u*1.6+0.15,1)*PI*0.5)*(1-u*u)*1.6 if bit.light else 1-u*0.7)
		var b := bit.turn
		buffer[k] = b.x.x*size; buffer[k+1] = b.y.x*size; buffer[k+2] = b.z.x*size; buffer[k+3] = bit.at.x
		buffer[k+4] = b.x.y*size; buffer[k+5] = b.y.y*size; buffer[k+6] = b.z.y*size; buffer[k+7] = bit.at.y
		buffer[k+8] = b.x.z*size; buffer[k+9] = b.y.z*size; buffer[k+10] = b.z.z*size; buffer[k+11] = bit.at.z
		buffer[k+12] = bit.paint.r; buffer[k+13] = bit.paint.g; buffer[k+14] = bit.paint.b; buffer[k+15] = 1
		k += 16
	bits = kept
	multimesh.buffer = buffer
	multimesh.visible_instance_count = bits.size()
