extends RefCounted
# Only the drawing is optional. The city always uses the same ground for
# wheels, traffic and pedestrians. A new road network invalidates the bake.
const SurfaceMats = preload("../materials/city_surface_materials.gd")
const Relief = preload("../roads/relief.gd")
const Streets = preload("../streets.gd")
const SHARED_TEXTURES := ["tex_asphalt","nor_asphalt","tex_walk_hist","nor_walk_hist","tex_walk_paul","nor_walk_paul","tex_concrete"]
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
	var base := SurfaceMats.roads()
	for name: String in SHARED_TEXTURES:
		paint.set_shader_parameter(name,base.get_shader_parameter(name))
	bound_paint = paint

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
	var lift := 0.032
	var half_len := 1.4
	var stripe := 0.45
	var pitch := 0.90
	for c: Streets.Crossing in city.crossings:
		if c.ends.size()<2:
			continue
		var p0 := c.ends[0]
		var p1 := c.ends[1]
		var width := p0.distance_to(p1)
		if width<2.4:
			continue
		var across := (p1-p0)/width
		var along := Vector2(-across.y,across.x)*half_len
		var offset := 0.45
		while offset+stripe<=width-0.35:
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
	mat.albedo_color = Color(0.88,0.86,0.81)
	mat.roughness = 0.68
	var node := MeshInstance3D.new()
	node.name = "Crosswalks"
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
