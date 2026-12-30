extends Node3D
# What grows and is never broken: trees of thick trunk, which stop any car, and bushes,
# grass and flowers, which stop nothing. Drawn with one MultiMesh for each kind in each
# square of SIDE metres. Where they are was worked out by tools/flora.gd.
const Data = preload("flora_data.gd")
const Streets = preload("../streets.gd")
const Kind = preload("../traffic_body.gd").Kind
# A tall tree of the street is a thick one drawn narrower and higher: its trunk leaves
# room on the sidewalk.
const TALL := Vector3(0.55,1.45,0.55)
const SIDE := 50.0
const TRUNKS := 64
# Up to how many metres each thing is drawn. Thick trees become cards at TREE.
const TREE := 100.0
const REACH := {"bush":70.0,"bloom":65.0,"grass":35.0,"flower":40.0}
static var data: Data

static func open() -> Data:
	if not data:
		data = load(Data.HERE)
	return data

# Changes the places of the streets, once for each map: more trees to break in a square,
# and no small one where a tall one stands. The same on every phone and on the server.
static func sow(streets: Streets) -> void:
	var d := open()
	if streets.has_meta("sown"):
		return
	if d.spots!=streets.spots.size():
		push_warning("flora.res is older than the streets: run tools/flora.gd")
		return
	streets.set_meta("sown",true)
	for id in d.tall:
		var s: Streets.Spot = streets.spots[id]
		s.gone = true
		streets.spot_cells[Streets.cell(s.at,Streets.CELL)].erase(s)
	for i in range(0,d.grove.size(),5):
		var s := Streets.Spot.new()
		s.id = streets.spots.size()
		s.kind = Kind.TREE
		s.at = Vector2(d.grove[i],d.grove[i+2])
		s.high = d.grove[i+1]
		s.sure = true
		s.loop = int(d.grove[i+3])
		s.index = int(d.grove[i+4])
		s.light = -1
		streets.spots.append(s)
		streets.spot_cells.get_or_add(Streets.cell(s.at,Streets.CELL),[]).append(s)

# A server has no screen: it only needs the trunks.
func _init(drawn := true) -> void:
	var d := open()
	var trunks := StaticBody3D.new()
	# Not a wall of the city: they have a layer of their own, which all vehicles and
	# loose pieces run into.
	trunks.collision_layer = TRUNKS
	trunks.collision_mask = 0
	add_child(trunks)
	if drawn and d.lawns:
		var lawns := MeshInstance3D.new()
		lawns.mesh = d.lawns
		lawns.visibility_range_end = 450.0
		add_child(lawns)
	for key: String in d.places:
		var list: PackedFloat32Array = d.places[key]
		var tree := key.begins_with("thick") or key.begins_with("tall")
		var shape_of: Vector3 = TALL if key.begins_with("tall") else Vector3.ONE
		var groups := {}
		for i in range(0,list.size(),5):
			var at := Vector3(list[i],list[i+1],list[i+2])
			var frame := Transform3D(Basis(Vector3.UP,list[i+3]).scaled(shape_of*list[i+4]),at)
			groups.get_or_add(Vector2i(floori(at.x/SIDE),floori(at.z/SIDE)),[]).append(frame)
			if tree:
				var kind: Dictionary = d.thick[int(key.right(1))]
				var shape := CylinderShape3D.new()
				shape.radius = kind.radius*list[i+4]*shape_of.x
				# On a sidewalk it takes no more room than the small tree that stood there:
				# people walk right beside it.
				if key.begins_with("tall"):
					shape.radius = 0.22
				shape.height = 4.0
				var collider := CollisionShape3D.new()
				collider.shape = shape
				collider.position = at+Vector3.UP*1.9
				trunks.add_child(collider)
		if not drawn:
			continue
		for frames: Array in groups.values():
			if tree:
				var kind: Dictionary = d.thick[int(key.right(1))]
				draw(kind.mesh,frames,0.0,TREE,true)
				draw(kind.card,frames,TREE,450.0,false)
			else:
				draw(d.small[key],frames,0.0,REACH[key],false)

func draw(mesh: Mesh,frames: Array,from: float,to: float,shadows: bool) -> void:
	var middle := Vector3.ZERO
	for f: Transform3D in frames:
		middle += f.origin/frames.size()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = frames.size()
	for i in frames.size():
		many.set_instance_transform(i,Transform3D(frames[i].basis,frames[i].origin-middle))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.position = middle
	node.visibility_range_begin = from
	node.visibility_range_end = to
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
