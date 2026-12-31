extends RefCounted
# The same occupied spots, physics and break events on every client. Only the
# intact drawing changes, including when a pooled body moves to another spot.
const Body = preload("../traffic_body.gd")
const Kind = Body.Kind
const Square = preload("../se/square.gd")
const SignalKit = preload("../poles/signal_kit.gd")
const Carts = preload("../carrinhos/carts.gd")
const Streets = preload("../streets.gd")
const MODELS := {
	Kind.BIN:"M061", Kind.BENCH:"M112", Kind.VASE:"M123",
	Kind.SIGN:"M127", Kind.BOOTH:"M163", Kind.CONE:"M168",
}
const CUSTOM := {
	Kind.POLE:"pole_modern",
	Kind.BARRICADE:"barricade", Kind.BAGS:"bags_pile", Kind.CRATES:"crates_pile",
}
# Avenida Paulista and São Carlos do Pinhal. The shelter has a bench of its
# own. One of each pair of cones has the footprint and height of a hydrant.
const STOPS := [Vector2(-436.37,701.91),Vector2(-165.71,586.70)]
const HYDRANTS := [Vector2(-456.37,702.01),Vector2(-144.70,586.60)]
static var enabled := not OS.get_cmdline_user_args().has("--sem-gataki")
static var meshes: Dictionary[String,ArrayMesh] = {}
static var custom_meshes: Dictionary[String,ArrayMesh] = {}
static var centered_meshes: Dictionary[String,ArrayMesh] = {}
static var carts: Array[ArrayMesh] = []

static func mesh(code: String) -> ArrayMesh:
	if not meshes.has(code):
		var path := "res://art/gataki/%s.res" % code
		meshes[code] = load(path) if ResourceLoader.exists(path) else null
	return meshes[code]

static func prop_mesh(code: String) -> ArrayMesh:
	if not custom_meshes.has(code):
		var path := "res://art/props/%s.res" % code
		custom_meshes[code] = load(path) if ResourceLoader.exists(path) else null
	return custom_meshes[code]

# Returns a copy shifted down by height/2 so scatter.gd MultiMesh frames align with foot at ground.
static func centered_mesh(code: String, height: float) -> ArrayMesh:
	var key := "%s_%.2f" % [code, height]
	if centered_meshes.has(key):
		return centered_meshes[key]
	var src := prop_mesh(code)
	if not src:
		return null
	var arr := src.surface_get_arrays(0).duplicate(true)
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var drop := Vector3.DOWN * (height * 0.5)
	for i in pts.size():
		pts[i] += drop
	arr[Mesh.ARRAY_VERTEX] = pts
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	out.surface_set_material(0, src.surface_get_material(0))
	centered_meshes[key] = out
	return out

static func place(prop: Body,streets: Streets) -> void:
	var spot: Streets.Spot = prop.spot
	if prop.kind==Kind.SIGNAL:
		light_post(prop,streets)
		return
	if prop.kind==Kind.CART:
		cart(prop,streets)
		return
	# A Praça da Sé tem os seus próprios bancos e lixeiras.
	var own := Square.prop(prop.kind,spot.at)
	if own:
		prop.stand_in(false)
		prop.native_lods = true
		prop.model.mesh = own
		prop.model.lod_bias = Body.BAKED
		prop.model.transform = Transform3D(Basis.IDENTITY,Vector3.DOWN*(prop.size.y/2+0.015))
		var sign := prop.model.get_node_or_null("BusStop") as MeshInstance3D
		if sign:
			sign.hide()
		return
	if not enabled or (not MODELS.has(prop.kind) and not CUSTOM.has(prop.kind)):
		# Um corpo reaproveitado que veio da Sé volta ao desenho comum.
		if prop.kind==Kind.CART and prop.native_lods:
			prop.model.mesh = Body.library[prop.key].whole
			prop.model.transform = Transform3D.IDENTITY
			prop.model.lod_bias = 1.0
			prop.native_lods = false
		return
	var code := ""
	var drawing: ArrayMesh = null
	if MODELS.has(prop.kind):
		code = MODELS[prop.kind]
		if prop.kind==Kind.BENCH and near(spot.at,STOPS) and mesh("M124"):
			code = "M124"
		elif prop.kind==Kind.CONE and near(spot.at,HYDRANTS) and mesh("M159"):
			code = "M159"
		drawing = mesh(code)
	else:
		code = CUSTOM[prop.kind]
		if prop.kind==Kind.POLE and spot.id%3==0 and prop_mesh("pole_utility"):
			code = "pole_utility"
		elif prop.kind==Kind.BAGS and spot.id%4==0 and prop_mesh("dumpster_blue"):
			code = "dumpster_blue"
		drawing = prop_mesh(code)
	var model := prop.model
	var post := model.get_node_or_null("BusStop") as MeshInstance3D
	if post:
		post.hide()
	if not drawing:
		if prop.native_lods:
			model.mesh = Body.library[prop.key].whole
			model.transform = Transform3D.IDENTITY
			model.lod_bias = 1.0
			prop.native_lods = false
		return
	prop.stand_in(false)
	prop.native_lods = true
	model.mesh = drawing
	model.lod_bias = Body.BAKED
	var foot := Vector3.DOWN*(prop.size.y/2+0.015)
	var basis := Basis.IDENTITY
	match code:
		"M061","M159":
			var inward := streets.loops[spot.loop].inward(spot.index)
			basis = Basis(Vector3.UP,atan2(-inward.x,-inward.y))
		"M124":
			# Fit the narrow strip between the first walking lane and the
			# kerb. The seat stays over the original bench collider.
			basis = Basis.from_scale(Vector3(0.92,0.95,0.68))
			foot.z += 0.075
		"M163":
			# Centre the pole on the body. Leave both shells full size.
			foot.z += 0.16
	model.transform = Transform3D(basis,foot)
	if code=="M124" and mesh("M127"):
		# Part of the stop so that it disappears with the broken bench.
		if not post:
			post = MeshInstance3D.new()
			post.name = "BusStop"
			post.mesh = mesh("M127")
			model.add_child(post)
		post.transform = Transform3D(basis.inverse(),basis.inverse()*Vector3(-2.05,0,0.12))
		post.show()

# The post of a traffic light: its shape and the name of its street depend on the
# road that it rules.
static func light_post(prop: Body,streets: Streets) -> void:
	var plan := SignalKit.plan(prop.spot,streets)
	prop.stand_in(false)
	prop.native_lods = true
	prop.parts = SignalKit.parts(plan)
	var model := prop.model
	model.mesh = SignalKit.mesh(plan)
	model.lod_bias = Body.BAKED
	model.transform = Transform3D(Basis.IDENTITY,Vector3.DOWN*(prop.size.y/2+0.015))
	for i in 3:
		(model.get_child(i) as MeshInstance3D).mesh = SignalKit.lenses(plan,i)
	var plate := model.get_node("Street") as Label3D
	plate.visible = plan.arm>0
	if plate.visible:
		plate.text = plan.title
		# Long names are written smaller, so that they stay on the plate.
		var wide := ThemeDB.fallback_font.get_string_size(plan.title,HORIZONTAL_ALIGNMENT_LEFT,-1,plate.font_size).x
		plate.pixel_size = minf(0.0065,(SignalKit.PLATE_WIDE-0.2)/maxf(wide,1.0))

# Os carrinhos de rua e de praça são os de açaí e de cachorro-quente.
static func cart(prop: Body,streets: Streets) -> void:
	if carts.is_empty():
		for i in 2:
			carts.append(Carts.load_kind(i).whole)
	var spot: Streets.Spot = prop.spot
	prop.stand_in(false)
	prop.native_lods = true
	prop.model.mesh = carts[spot.id%2]
	prop.model.lod_bias = Carts.DETAIL
	# O balcão vira para a rua; na Sé, para onde o desenho já olhava.
	var basis := Basis.IDENTITY
	var front := Vector2(prop.original.basis.z.x,prop.original.basis.z.z).normalized()
	if not Square.holds(spot.at) and streets.kerb(spot.at+front)>streets.kerb(spot.at-front):
		basis = Basis(Vector3.UP,PI)
	prop.model.transform = Transform3D(basis,Vector3.DOWN*(prop.size.y/2+0.015))

static func near(at: Vector2,places: Array) -> bool:
	for point: Vector2 in places:
		if at.distance_squared_to(point)<0.25:
			return true
	return false
