extends MeshInstance3D
# The black marks that the tires leave on the street when the car is slammed to a stop.
# Only for the eyes: they fade after a while and are gone.
const LIFE := 9.0
# Seconds before they start to fade.
const FRESH := 5.0
const DARK := Color(0.0,0.0,0.0,0.95)
# The dust the tire pushes aside: without it a black mark is lost on dark asphalt.
const DUST := Color(0.62,0.58,0.53,0.42)

var marks: Array = []
var paint := StandardMaterial3D.new()

func _init() -> void:
	mesh = ImmediateMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED

# A strip on the ground that ends under a wheel, `back` metres long behind it.
func add(end: Vector3,way: Vector3,up: Vector3,back: float,width: float) -> void:
	marks.append({end=end+up*0.025,way=way,side=way.cross(up).normalized()*width/2,back=back,age=0.0})
	if marks.size()>16:
		marks.pop_front()
	draw()

func clear() -> void:
	marks.clear()
	mesh.clear_surfaces()

func _process(dt: float) -> void:
	if marks.is_empty():
		return
	var fading := false
	for m in marks:
		m.age += dt
		fading = fading or m.age>FRESH
	if fading:
		marks = marks.filter(func(m): return m.age<LIFE)
		draw()

func draw() -> void:
	mesh.clear_surfaces()
	if marks.is_empty():
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,paint)
	for m in marks:
		var strong := DARK.a*clampf((LIFE-m.age)/(LIFE-FRESH),0,1)
		var from: Vector3 = m.end-m.way*m.back
		var low: Vector3 = Vector3.DOWN*0.006
		strip(from+low,m.end+low,m.side*1.7,DUST,strong/DARK.a*DUST.a)
		strip(from,m.end,m.side,DARK,strong)
	mesh.surface_end()

# Faint where the braking began, strong where the car stopped.
func strip(from: Vector3,to: Vector3,side: Vector3,ink: Color,strong: float) -> void:
	var faint := Color(ink,strong*0.15)
	var full := Color(ink,strong)
	for v: Array in [[from-side,faint],[from+side,faint],[to+side,full],[from-side,faint],[to+side,full],[to-side,full]]:
		mesh.surface_set_color(v[1])
		mesh.surface_add_vertex(v[0])
