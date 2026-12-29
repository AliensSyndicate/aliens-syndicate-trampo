extends RefCounted
# The same occupied spots, physics and break events on every client. Only the
# intact drawing changes, including when a pooled body moves to another spot.
const Body = preload("../traffic_body.gd")
const Kind = Body.Kind
const Streets = preload("../streets.gd")
const MODELS := {
	Kind.BIN:"M061", Kind.BENCH:"M112", Kind.VASE:"M123",
	Kind.SIGN:"M127", Kind.BOOTH:"M163", Kind.CONE:"M168",
}
# Avenida Paulista and São Carlos do Pinhal. The shelter has a bench of its
# own. One of each pair of cones has the footprint and height of a hydrant.
const STOPS := [Vector2(-436.37,701.91),Vector2(-165.71,586.70)]
const HYDRANTS := [Vector2(-456.37,702.01),Vector2(-144.70,586.60)]
static var enabled := not OS.get_cmdline_user_args().has("--sem-gataki")
static var meshes: Dictionary[String,ArrayMesh] = {}

static func mesh(code: String) -> ArrayMesh:
	if not meshes.has(code):
		var path := "res://art/gataki/%s.res" % code
		meshes[code] = load(path) if ResourceLoader.exists(path) else null
	return meshes[code]

static func place(prop: Body,streets: Streets) -> void:
	if not enabled or not MODELS.has(prop.kind):
		return
	var spot: Streets.Spot = prop.spot
	var code: String = MODELS[prop.kind]
	if prop.kind==Kind.BENCH and near(spot.at,STOPS) and mesh("M124"):
		code = "M124"
	elif prop.kind==Kind.CONE and near(spot.at,HYDRANTS) and mesh("M159"):
		code = "M159"
	var drawing := mesh(code)
	var model := prop.model
	var post := model.get_node_or_null("BusStop") as MeshInstance3D
	if post:
		post.hide()
	if not drawing:
		if prop.native_lods:
			model.mesh = Body.library[prop.key].whole
			model.transform = Transform3D.IDENTITY
			prop.native_lods = false
		return
	prop.stand_in(false)
	prop.native_lods = true
	model.mesh = drawing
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

static func near(at: Vector2,places: Array) -> bool:
	for point: Vector2 in places:
		if at.distance_squared_to(point)<0.25:
			return true
	return false
