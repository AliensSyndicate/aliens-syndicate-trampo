extends Node3D
# Flora of the city: trees break into pieces and fly when hit; bushes and blooms
# fly whole. Drawn with one MultiMesh for each kind in each square of SIDE metres.
# Where they are was worked out by tools/flora.gd.
const Data = preload("flora_data.gd")
const Streets = preload("../streets.gd")
const Kind = preload("../traffic_body.gd").Kind
const BreakableProps = preload("../breakable_props.gd")
const AnhangabauLayout = preload("../anhangabau/layout.gd")
const LiberdadeLayout = preload("../liberdade/layout.gd")
const FeiraLayout = preload("../feira/layout.gd")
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
	for s: Streets.Spot in streets.spots:
		if s.kind == Kind.TREE and LiberdadeLayout.clears_any(s.at):
			s.gone = true
			var bucket: Array = streets.spot_cells.get(Streets.cell(s.at,Streets.CELL),[])
			bucket.erase(s)
	# Na feira livre não nasce árvore, banco nem roda de conversa no meio das bancas.
	for s: Streets.Spot in streets.spots:
		if FeiraLayout.PAD_RECT.grow(1.0).has_point(s.at):
			s.gone = true
			streets.spot_cells.get(Streets.cell(s.at,Streets.CELL),[]).erase(s)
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
		if LiberdadeLayout.clears_any(s.at) or FeiraLayout.clears_any(s.at):
			s.gone = true
			streets.spots.append(s)
			continue
		streets.spots.append(s)
		streets.spot_cells.get_or_add(Streets.cell(s.at,Streets.CELL),[]).append(s)

# A server has no screen: it only registers destructible props without visuals.
func _init(drawn := true, breakable: BreakableProps = null) -> void:
	var d := open()
	if drawn and d.lawns:
		var lawns := MeshInstance3D.new()
		lawns.mesh = d.lawns
		lawns.visibility_range_end = 450.0
		add_child(lawns)
	for key: String in d.places:
		var list: PackedFloat32Array = d.places[key]
		var tree := key.begins_with("thick") or key.begins_with("tall")
		var small_fly := key == "bush" or key == "bloom" or key == "flower"
		var shape_of: Vector3 = TALL if key.begins_with("tall") else Vector3.ONE
		var groups := {}
		var entry_groups := {}
		for i in range(0,list.size(),5):
			var at2 := Vector2(list[i],list[i+2])
			if AnhangabauLayout.contains(at2) or LiberdadeLayout.clears_any(at2) or FeiraLayout.clears_any(at2):
				continue
			var at := Vector3(list[i],list[i+1],list[i+2])
			var sc: float = list[i+4]
			var frame := Transform3D(Basis(Vector3.UP,list[i+3]).scaled(shape_of*sc),at)
			var cell_key := Vector2i(floori(at.x/SIDE),floori(at.z/SIDE))
			groups.get_or_add(cell_key,[]).append(frame)
			var ent: BreakableProps.Entry = null
			if breakable and tree:
				var kind: Dictionary = d.thick[int(key.right(1))]
				var rad: float = 0.28 if key.begins_with("tall") else float(kind.radius)*sc*shape_of.x
				ent = breakable.register(at, rad, float(kind.height)*sc, 220.0, true, BreakableProps.Style.GREEN_TREE, sc)
			elif breakable and small_fly:
				var st := BreakableProps.Style.BLOOM if key == "bloom" else BreakableProps.Style.BUSH
				var rad := 0.35*sc if key == "flower" else 0.55*sc
				var tall := 0.55*sc if key == "flower" else 1.0*sc
				var wt := 6.0 if key == "flower" else 12.0
				ent = breakable.register(at, rad, tall, wt, false, st, sc, d.small[key])
			entry_groups.get_or_add(cell_key,[]).append(ent)
		if not drawn:
			continue
		for cell_key: Vector2i in groups:
			var frames: Array = groups[cell_key]
			var ents: Array = entry_groups[cell_key]
			if tree:
				var kind: Dictionary = d.thick[int(key.right(1))]
				draw(kind.mesh,frames,0.0,TREE,true,breakable,ents)
				draw(kind.card,frames,TREE,450.0,false,breakable,ents)
			else:
				draw(d.small[key],frames,0.0,REACH[key],false,breakable if small_fly else null,ents)

func draw(mesh: Mesh,frames: Array,from: float,to: float,shadows: bool,breakable: BreakableProps = null,ents: Array = []) -> void:
	var middle := Vector3.ZERO
	for f: Transform3D in frames:
		middle += f.origin/frames.size()
	var node := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = frames.size()
	for i in frames.size():
		var local_xf := Transform3D(frames[i].basis,frames[i].origin-middle)
		many.set_instance_transform(i,local_xf)
		if breakable and i < ents.size() and ents[i] != null:
			breakable.attach(ents[i], many, i, local_xf, node)
	node.multimesh = many
	node.position = middle
	node.visibility_range_begin = from
	node.visibility_range_end = to
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
