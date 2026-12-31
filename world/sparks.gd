extends MultiMeshInstance3D
# Chips, dust and tire smoke of the player's car. They are drawn together, with the
# material that vehicles and props already use, so they bring no shader of their own.
# There is never more than ROOM of them, they are small and gone within a second:
# nothing here may hide the street. Only for the eyes: they touch nothing.
const Mesher = preload("mesher.gd")
const Profile = preload("view/profile.gd")
const ROOM := 160
const DUST := Color("c4baa9")
const SMOKE := Color("e6e4e0")
const EXHAUST := Color("c9c6c2")
const NITRO := Color("5ef2d6")
const SPRAY := Color("dce8f5")
const HOT := Color("ffae34")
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
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var puff_mat := ShaderMaterial.new()
	var puff_shader := Shader.new()
	puff_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec4 v_col;
void vertex() {
	v_col = COLOR;
	float s = length(MODEL_MATRIX[0].xyz);
	vec3 wpos = MODEL_MATRIX[3].xyz;
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz) * s;
	vec3 up = normalize(INV_VIEW_MATRIX[1].xyz) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos + right * VERTEX.x + up * VERTEX.y, 1.0);
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r2 = dot(d, d);
	float soft = pow(clamp(1.0 - r2, 0.0, 1.0), 1.65);
	ALBEDO = v_col.rgb;
	ALPHA = soft * v_col.a;
}"""
	puff_mat.shader = puff_shader
	quad.material = puff_mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = ROOM
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = AABB()
	visible = false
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
			multimesh.custom_aabb = AABB()
			visible = false
		return
	var k := 0
	var kept: Array[Bit] = []
	var has_box := false
	var lo := Vector3.ZERO
	var hi := Vector3.ZERO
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
		var size := bit.size*(2.6*sin(minf(u*1.4+0.12,1.0)*PI*0.5)*(0.85+0.9*u) if bit.light else 1.2*(1.0-u*0.65))
		var alpha := (0.62*(1.0-u*u) if bit.light else 0.95*(1.0-u))
		var b := bit.turn
		buffer[k] = b.x.x*size; buffer[k+1] = b.y.x*size; buffer[k+2] = b.z.x*size; buffer[k+3] = bit.at.x
		buffer[k+4] = b.x.y*size; buffer[k+5] = b.y.y*size; buffer[k+6] = b.z.y*size; buffer[k+7] = bit.at.y
		buffer[k+8] = b.x.z*size; buffer[k+9] = b.y.z*size; buffer[k+10] = b.z.z*size; buffer[k+11] = bit.at.z
		buffer[k+12] = bit.paint.r; buffer[k+13] = bit.paint.g; buffer[k+14] = bit.paint.b; buffer[k+15] = alpha
		var pad := Vector3.ONE*(size+0.1)
		if not has_box:
			lo = bit.at-pad
			hi = bit.at+pad
			has_box = true
		else:
			lo = lo.min(bit.at-pad)
			hi = hi.max(bit.at+pad)
		k += 16
	bits = kept
	multimesh.buffer = buffer
	multimesh.visible_instance_count = bits.size()
	if has_box:
		multimesh.custom_aabb = AABB(lo,hi-lo)
		visible = true
	else:
		multimesh.custom_aabb = AABB()
		visible = false
