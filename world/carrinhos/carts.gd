extends Node3D
# Carrinhos de açaí e de cachorro-quente. Parados, são uma malha só; na batida,
# cada elemento de art/carrinhos/*.glb voa sozinho (world/breakable_props.gd).
# Os lugares são de layout.gd, gerado por tools/carrinhos.gd, e os da feira livre.
const BreakableProps = preload("../breakable_props.gd")
const SurfaceMats = preload("../materials/city_surface_materials.gd")
const Layout = preload("layout.gd")
const Feira = preload("../feira/layout.gd")

const MODELS := [preload("res://art/carrinhos/acai.glb"), preload("res://art/carrinhos/cachorro.glb")]
# Metros até onde o carrinho inteiro é desenhado.
const SEEN := 140.0
# Quanto menor, mais perto do carro já entram os modelos simplificados.
const DETAIL := 0.1

# Os elementos de um modelo, [{mesh, at, size}], e a malha com todos juntos.
static func load_kind(kind: int) -> Dictionary:
	var scene: Node = MODELS[kind].instantiate()
	var paint := SurfaceMats.props()
	var parts: Array = []
	var whole := SurfaceTool.new()
	for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = n.mesh
		mesh.surface_set_material(0, paint)
		whole.append_from(mesh, 0, n.transform)
		parts.append({name=String(n.name), mesh=mesh, at=n.position, size=mesh.get_aabb().size})
	scene.free()
	var joined := whole.commit()
	# Com versões simplificadas para a distância.
	var lighter := ImporterMesh.new()
	lighter.add_surface(Mesh.PRIMITIVE_TRIANGLES, joined.surface_get_arrays(0), [], {}, paint)
	lighter.generate_lods(60.0, 60.0, [])
	return {parts=parts, whole=lighter.get_mesh()}

func _init(breakable: BreakableProps = null, drawn := true) -> void:
	name = "Carrinhos"
	var kinds := [load_kind(0), load_kind(1)]
	var spots: Array = Layout.SPOTS.map(func(s): return [s[0], Vector3(s[1], s[2], s[3]), s[4]])
	var street := spots.size()
	spots.append_array(Feira.market_carts())
	for i in spots.size():
		var s: Array = spots[i]
		var kind: int = s[0]
		var frame := Transform3D(Basis(Vector3.UP, s[2]), s[1])
		var node: MeshInstance3D = null
		if drawn:
			node = MeshInstance3D.new()
			node.mesh = kinds[kind].whole
			node.transform = frame
			node.visibility_range_end = SEEN
			node.lod_bias = DETAIL
			# Os da feira são muitos e juntos: sem sombra, que desenha tudo de novo.
			if i >= street:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
		if breakable:
			var entry := breakable.register(frame.origin, 0.85, 2.6, 150.0, true, BreakableProps.Style.CART)
			entry.parts = kinds[kind].parts
			entry.frame = frame
			if node:
				entry.nodes.append(node)
