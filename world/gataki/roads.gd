extends RefCounted
# Only the drawing is optional. The city always uses the same ground for
# wheels, traffic and pedestrians. A new road network invalidates the bake.
const SurfaceMats = preload("../materials/city_surface_materials.gd")
const Relief = preload("../roads/relief.gd")
const Streets = preload("../streets.gd")
const SHARED_TEXTURES := ["tex_asphalt","nor_asphalt","tex_walk","tex_paulista_walk","tex_concrete","kerb_map","look_on"]
static var enabled := not OS.get_cmdline_user_args().has("--sem-gataki")
static var bound_paint: ShaderMaterial

static func folder(stamp: int) -> String:
	return "res://art/gataki/roads/%d/" % stamp

static func file(stamp: int,id: Vector2i) -> String:
	return folder(stamp)+"%02d_%02d.res" % [id.x,id.y]

static func bind(mesh: ArrayMesh) -> void:
	if mesh.get_surface_count()<2:
		return
	var paint := mesh.surface_get_material(1) as ShaderMaterial
	if not paint or paint==bound_paint:
		return
	bound_paint = paint
	sync_shared()

static func sync_shared() -> void:
	if not bound_paint:
		return
	var base := SurfaceMats.roads()
	for name: String in SHARED_TEXTURES:
		bound_paint.set_shader_parameter(name,base.get_shader_parameter(name))

static func visual(sector: Resource,stamp: int) -> ArrayMesh:
	if enabled:
		var path := folder(stamp)+sector.resource_path.get_file()
		if ResourceLoader.exists(path):
			var mesh: ArrayMesh = load(path)
			bind(mesh)
			return mesh
	return sector.roads

# Visual-only painted zebra crossings matching the exact crossing lines in streets.res.
# The free Gataki sample has no crosswalk model; this never alters collision or physics.
static func crosswalks(net: Resource) -> MeshInstance3D:
	if not enabled or not ResourceLoader.exists("res://world/streets.res"):
		return null
	var city: Streets = load("res://world/streets.res")
	city.unfold()
	Relief.use(net)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := 0.014
	var half_len := 1.25
	var stripe := 0.44
	var pitch := 0.88
	var kerb_margin := 0.75
	for c: Streets.Crossing in city.crossings:
		if c.ends.size()<2:
			continue
		var p0 := c.ends[0]
		var p1 := c.ends[1]
		var width := p0.distance_to(p1)
		if width<3.0:
			continue
		var across := (p1-p0)/width
		var along := Vector2(-across.y,across.x)*half_len
		var offset := kerb_margin
		while offset+stripe<=width-kerb_margin:
			var s0 := p0+across*offset
			var s1 := p0+across*(offset+stripe)
			var a := Vector3(s0.x-along.x,Relief.height(s0.x-along.x,s0.y-along.y)+lift,s0.y-along.y)
			var b := Vector3(s1.x-along.x,Relief.height(s1.x-along.x,s1.y-along.y)+lift,s1.y-along.y)
			var d := Vector3(s1.x+along.x,Relief.height(s1.x+along.x,s1.y+along.y)+lift,s1.y+along.y)
			var e := Vector3(s0.x+along.x,Relief.height(s0.x+along.x,s0.y+along.y)+lift,s0.y+along.y)
			var nrm := Relief.normal((s0.x+s1.x)*0.5,(s0.y+s1.y)*0.5)
			if (d-a).cross(b-a).dot(Vector3.UP)<0.0:
				for v: Vector3 in [a,d,b,a,e,d]:
					tool.set_normal(nrm)
					tool.add_vertex(v)
			else:
				for v: Vector3 in [a,b,d,a,d,e]:
					tool.set_normal(nrm)
					tool.add_vertex(v)
			offset += pitch
	var mesh := tool.commit()
	if not mesh:
		return null
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84,0.82,0.77)
	mat.roughness = 0.62
	var node := MeshInstance3D.new()
	node.name = "Crosswalks"
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
