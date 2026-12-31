extends RigidBody3D
const Mesher = preload("mesher.gd")
const Slicer = preload("slicer.gd")
const Ranges = preload("view/ranges.gd")
const Police = preload("police.gd")
const Rig = preload("rig.gd")
const Rider = preload("rider.gd")
const Ramp = preload("ramp.gd")
const Tiers = preload("tiers.gd")
const Impact = preload("impact.gd")
const VehicleMaterials = preload("materials/vehicle_materials.gd")
const FleetCatalog = preload("fleet_catalog.gd")

enum Kind { BIKE, CAR, VAN, TRUCK, CONE, BARRICADE, POLE, TREE, CART, SIGNAL, BIN, CRATES, BENCH, SIGN, VASE, BOOTH, STALL, BUS, BAGS, TOW }
const SIZES := [Vector3(0.7,1.1,2),Vector3(1.8,1.45,4.1),Vector3(2,2.3,5.4),Vector3(2.05,2.5,5.45),Vector3(0.5,0.75,0.5),Vector3(2.4,1.1,0.55),
	Vector3(0.3,6.4,0.3),Vector3(0.45,5.7,0.45),Vector3(1.9,2.4,1.1),Vector3(0.3,7.8,0.3),
	Vector3(0.55,1,0.55),Vector3(1.1,1.3,0.6),Vector3(1.7,0.9,0.55),Vector3(0.7,3.3,0.14),Vector3(0.8,1.3,0.8),Vector3(0.9,2.2,0.8),Vector3(1.9,2.3,1.3),
	Vector3(2.6,3.4,12.8),Vector3(1.2,0.95,0.9),Vector3(2.35,2.6,8.2)]
const MASSES := [190.0,1100.0,2100.0,5400.0,6.0,24.0,160.0,220.0,150.0,260.0,
	14.0,30.0,60.0,22.0,70.0,80.0,90.0,9500.0,18.0,7000.0]
# Kinds that swap to pre-cut sections when hit.
# Pieces of one broken object of the street.
const MOST := 8
const FRAGILE := [Kind.CONE,Kind.BIN,Kind.BARRICADE,Kind.POLE,Kind.TREE,Kind.CART,Kind.SIGNAL,Kind.CRATES,Kind.BENCH,Kind.SIGN,Kind.VASE,Kind.BOOTH,Kind.STALL,Kind.BAGS]
# Cards of these kinds keep their heading, since their arms point to the road.
const FIXED := [Kind.BARRICADE,Kind.POLE,Kind.SIGNAL,Kind.BENCH,Kind.SIGN]
# How each category of vehicle answers to a blow.
const IMPACTS := {Kind.BIKE:preload("impacts/bike.tres"),Kind.CAR:preload("impacts/car.tres"),Kind.VAN:preload("impacts/van.tres"),
	Kind.TRUCK:preload("impacts/truck.tres"),Kind.BUS:preload("impacts/bus.tres"),Kind.TOW:preload("impacts/truck.tres")}
# Whoever shares less than this part of its width with what it hits only grazes it.
const FULL := 0.45
const BLACK := Color("192337")
const GLASS := Color("25425c")
const ORANGE := Color("ff6614")
const STEEL := Color("4b5566")
const WOOD := Color("a8743f")
const STONE := Color("a9a59b")
const LEAVES := Color("3f8f52")
const Flora = preload("flora/flora.gd")
static var library := {}
static var rolling: PhysicsMaterial
var kind: int
# Vehicles: the lane of the street, counted from the left. Objects: -1.
var lane := -1
# The street, the way through a junction when it is in one, the next one it will
# take and the last one that its tail may still be in. See streets.gd.
var way: RefCounted
var turn: RefCounted
var plan: RefCounted
var pass_through: RefCounted
var distance := 0.0
var cruise := 10.0
# Has leave to go through the next junction.
var committed := false
# Seconds waiting at a junction, and without moving at all.
var waited := 0.0
var still := 0.0
# Metres to the right of the middle of the lane, and where it is heading.
var offset := 0.0
var target_offset := 0.0
# Metres sideways per metre forward at cruising speed, and space left by the kerb.
const SHIFT := 0.16
const KERB := 0.25
# Standing by the kerb for the whole time, out of the lanes.
var parked := false
# How fast this driver goes, next to the others of the same street.
var temper := 1.0
# In a tunnel or on a viaduct, away from whoever is on the ground there.
var aloft := false
var yaw := 0.0
var tilt := Vector2.INF
# Objects: where they stand, one of the places of streets.gd.
var spot: RefCounted
var detour := 0.0
var room := INF
var target_speed := 10.0
var motion := Vector3.ZERO
var loose := false:
	set(value):
		if loose!=value:
			loose = value
			turnover += 1
# How many times any of them broke or was repaired: with the same number, the list
# of the broken ones is the same.
static var turnover := 0
# Level of detail of the present step, see tiers.gd.
var tier := 0
# Its number, which tells the steps that are its turn, the last of them, and how far
# it went in that one.
var id := 0
var done := 0
var stride := 0.0
# Step before which it does not look again for a way around what blocks it.
var stuck := 0
# Seconds since the move before that.
var lapse := 1.0/60
# Where along the lane next_slot was worked out, and whether the body lies as the
# ground does: until it moves, there is nothing to work out again.
var seat := INF
var berth := INF
var lies := false
var fragments: Array[RigidBody3D] = []
var unseen := 0.0
# Where a loose vehicle was one step ago.
var sane := Transform3D.IDENTITY
var spots: Array[Transform3D] = []
# Where each piece was a second ago.
var anchors: Array[Vector3] = []
var settling := 0.0
# Seconds since it broke.
var age := 0.0
var original: Transform3D
var size: Vector3
var next_slot := Transform3D.IDENTITY
var model := MeshInstance3D.new()
var key: Array
var distant := false
# Meshes baked from imported models change detail at the distances given to the bake
# tools. This pushes each change farther from the car without baking them again.
const BAKED := 1.6
# Imported street furniture already carries its own distance meshes.
var native_lods := false
var parts: Array = []
var hull := BoxShape3D.new()
var fleet_entry: Dictionary = {}
var police: Police
# A vehicle made of parts, and the ramp of a tow truck.
var rig: Rig
var ramp: Ramp
var pending_mesh := ""
# Last dynamic light bitmask (0=off, 1=brake, 2=hazard) to avoid redundant GPU calls.
var light_mask := -1
# In a match on the network: what the server last said about it. See net/guest.gd.
var echo: RefCounted

# Everything else stands on the sidewalk.
static func drives(type: int) -> bool:
	return type<=Kind.TRUCK or type==Kind.BUS or type==Kind.TOW

# What it is. Vehicles may turn into another one while they are out of sight.
func become(type: int,paint: Color,fleet_seed := -1) -> void:
	kind = type
	size = SIZES[kind]
	mass = MASSES[kind]
	hull.size = size
	key = [kind,paint]
	if not library.has(key):
		library[key] = build(kind,paint)
	parts = library[key].parts
	model.mesh = library[key].whole
	model.lod_bias = 1.0
	model.position.y = 0.0
	pending_mesh = ""
	undress_police()
	light_mask = -1
	if drives(kind):
		assign_fleet(fleet_seed if fleet_seed>=0 else id)

# Assigns standardized appearance (model, vibrant color, Brazilian livery, siren)
# deterministically from the vehicle slot ID without duplicating meshes or textures.
func assign_fleet(seed_id: int) -> void:
	undress_police()
	if not drives(kind):
		return
	fleet_entry = FleetCatalog.pick(seed_id,kind)
	fleet_entry.seed_id = seed_id
	var mesh_id: String = fleet_entry.id
	# A model may not be quite as big as the others of its kind.
	size = fleet_entry.get("size",SIZES[kind])
	hull.size = size
	if fleet_entry.pack=="model" and FleetCatalog.enabled:
		model.mesh = null
		model.position.y = -size.y*0.5
		rig = Rig.new(mesh_id)
		model.add_child(rig)
		rig.paint(fleet_entry.body,fleet_entry.accent)
		rig.lights(false,kind==Kind.TOW)
		if kind==Kind.BIKE:
			rig.lean.add_child(Rider.new(seed_id,mesh_id,self,Rig.REACH[mesh_id]))
		pending_mesh = ""
		if kind==Kind.TOW:
			ramp = Ramp.new()
			add_child(ramp)
	elif mesh_id=="trampo_police" and FleetCatalog.enabled:
		# The car draws itself, on its wheels: the ground is at the foot of the model.
		model.mesh = null
		model.position.y = -size.y*0.5
		police = Police.new()
		model.add_child(police)
		pending_mesh = ""
	elif fleet_entry.pack!="procedural" and FleetCatalog.has_asset(mesh_id):
		var loaded := FleetCatalog.fetch_mesh(mesh_id)
		if loaded:
			_apply_fleet_mesh(loaded)
			pending_mesh = ""
		else:
			pending_mesh = mesh_id
	else:
		pending_mesh = ""
	VehicleMaterials.paint_instance(model,fleet_entry.body,fleet_entry.accent,fleet_entry.livery,fleet_entry.siren)
	VehicleMaterials.set_lights(model,0.0,0.0,0.0,0.0)
	light_mask = 0

func undress_police() -> void:
	if rig:
		rig.free()
		rig = null
		model.mesh = library[key].whole
		model.position.y = 0.0
	if ramp:
		ramp.free()
		ramp = null
	if police:
		police.free()
		police = null
		model.mesh = library[key].whole
		model.position.y = 0.0

func _apply_fleet_mesh(mesh: ArrayMesh) -> void:
	model.mesh = mesh
	model.lod_bias = BAKED
	# Baked fleet meshes sit on ground Y=0; Body origin sits at collider center (size.y/2).
	model.position.y = -size.y * 0.5 - mesh.get_aabb().position.y

# Completes an async background mesh swap without blocking the frame.
func poll_mesh() -> void:
	if pending_mesh.is_empty():
		return
	var loaded := FleetCatalog.fetch_mesh(pending_mesh)
	if loaded:
		_apply_fleet_mesh(loaded)
		pending_mesh = ""

func update_lights(braking: bool,hazard: bool) -> void:
	var mask := (1 if braking else 0)|(2 if hazard else 0)
	if mask==light_mask:
		return
	light_mask = mask
	VehicleMaterials.set_lights(model,0.0,1.0 if braking else 0.0,0.0,1.0 if hazard else 0.0)
	if rig:
		# The amber beacons of a tow truck never stop.
		rig.lights(braking,hazard or kind==Kind.TOW)

func setup(type: int,paint: Color) -> void:
	become(type,paint)
	freeze = true
	freeze_mode = FREEZE_MODE_KINEMATIC
	collision_layer = 2
	collision_mask = 51|Flora.TRUNKS
	# Pausing already stops physics. The default would also pull every body out of
	# the world and back, which breaks when both happen within one tick.
	disable_mode = DISABLE_MODE_KEEP_ACTIVE
	if not kind in FRAGILE:
		body_entered.connect(chain)
	var collider := CollisionShape3D.new()
	collider.shape = hull
	add_child(collider)
	add_child(model)

# Swap between the intact model and its distant card, which turns to the viewer.
func stand_in(on: bool,viewer := Vector3.ZERO) -> void:
	if native_lods:
		return
	if on and not kind in FIXED:
		var to := viewer-global_position
		model.global_rotation = Vector3(0,atan2(to.x,to.z),0)
	if on==distant:
		return
	if not on:
		model.rotation = Vector3.ZERO
	distant = on
	var look: Dictionary = library[key]
	model.mesh = look.card if on else look.whole
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

# Up to how many metres it is the model that is drawn and not the card.
func modelled() -> float:
	var ranges: Ranges = Ranges.open()
	return ranges.tree[0] if kind==Kind.TREE else (ranges.post[0] if kind in FIXED else ranges.small[0])

# One intact mesh, plus the same geometry cut into sections for breakable kinds.
static func build(type: int,paint: Color) -> Dictionary:
	# Trees are models of the kit: see tools/flora.gd.
	if type==Kind.TREE:
		return tree(0)
	var lift: Vector3 = Vector3.UP*SIZES[type].y/2
	var is_veh := drives(type)
	var whole := Mesher.new(is_veh,SIZES[type].y)
	var simpler := []
	var cut := []
	# Vehicles are always the same solid model, with fewer and fewer faces. What is
	# farther than the reach of the player is drawn without the ends of its posts.
	if is_veh:
		for level in [1,2,3]:
			simpler.append(outline(type,paint,level))
	var lean: ArrayMesh = null if is_veh else outline(type,paint,1).commit()
	for section in sections(type,paint):
		var bounds := AABB(section[0][0],Vector3.ZERO)
		for piece in section:
			var extent: Vector3 = piece[1]/2
			bounds = bounds.merge(AABB(piece[0]-extent,piece[1]))
		var part := Mesher.new()
		var center := bounds.get_center()
		for piece in section:
			for target in [[whole,lift],[part,center]]:
				if type==Kind.BAGS:
					target[0].bag(piece[0]-target[1],piece[1],piece[2])
				elif piece.size()>3:
					target[0].drum(piece[0]-target[1],piece[1].y/2,piece[1].x,piece[2])
				else:
					target[0].box(piece[0]-target[1],piece[1],piece[2])
		if type in FRAGILE:
			cut.append({mesh=part.commit(),center=center-lift,size=bounds.size})
	return {whole=whole.commit(simpler,Ranges.open().vehicle),parts=cut,card=null if drives(type) else picture(type,paint),lean=lean}

# A tree of thin trunk: whole, in three pieces and as a card.
static func tree(variant: int) -> Dictionary:
	var data := Flora.open()
	var look: Dictionary = data.thin[variant]
	return {whole=look.whole,parts=look.parts,card=look.card,lean=data.far}

# Which tree stands at a place of the streets: the same everywhere.
static func variant_of(id: int) -> int:
	return id*7%Flora.open().thin.size()

# Changes the looks of a pooled tree to that of the place where it stands now.
func dress(variant: int) -> void:
	key = [kind,Color.WHITE,variant]
	if not library.has(key):
		library[key] = tree(variant)
	parts = library[key].parts
	model.mesh = library[key].whole
	distant = false

# The same boxes with less detail. 1: wheels with six sides, thin posts without ends.
# 2: square wheels and no small pieces. 3: no wheels.
static func outline(type: int,paint: Color,level: int) -> Mesher:
	var lift: Vector3 = Vector3.UP*SIZES[type].y/2
	var tool := Mesher.new(drives(type),SIZES[type].y)
	for section in sections(type,paint):
		for piece in section:
			var at: Vector3 = piece[0]-lift
			var body: Vector3 = piece[1]
			if type==Kind.BAGS:
				tool.bag(at,body,piece[2])
			elif piece.size()>3:
				if level==1:
					tool.drum(at,body.y/2,body.x,piece[2],6)
				elif level==2:
					tool.box(at,body*Vector3(1,0.92,0.92),piece[2])
			elif level==1 or body.x*body.y*body.z>0.03:
				tool.box(at,body,piece[2],drives(type) or body.x>0.3)
	return tool

# Distant stand-in: the front view of the very same boxes as coloured panels.
# No texture or transparency, so thin posts never flicker away.
static func picture(type: int,paint: Color) -> ArrayMesh:
	var lift: Vector3 = Vector3.UP*SIZES[type].y/2
	var tool := Mesher.new()
	for section in sections(type,paint):
		for piece in section:
			# Keep the front-to-back order within a few centimetres.
			var front: float = 0.1+(piece[0].z+piece[1].z/2)*0.05
			tool.panel(Vector3(piece[0].x,piece[0].y,front)-lift,piece[1],piece[2])
	return tool.commit()

# Lists of [center above the ground, size, colour]; a fourth item marks a wheel.
static func sections(type: int,paint: Color) -> Array:
	var body: Vector3 = SIZES[type]
	var w := body.x
	var h := body.y
	var l := body.z
	var list := []
	match type:
		Kind.CONE:
			list.append([Vector3(0,0.06,0),Vector3(w,0.12,l),BLACK])
			for i in 4:
				var r := 0.21-i*0.044
				list.append([Vector3(0,0.19+0.16*i,0),Vector3(r*2,0.16,r*2),Color.WHITE if i==2 else ORANGE])
			return [list]
		Kind.BARRICADE:
			list.append([Vector3(0,0.85,0),Vector3(w,0.45,0.16),Color("f27e22")])
			for i in 5:
				list.append([Vector3(i*0.48-0.96,0.85,0),Vector3(0.21,0.45,0.18),Color("f7f2e8")])
			return [[[Vector3(-0.9,0.5,0),Vector3(0.13,1,0.48),Color("c9641c")]],[[Vector3(0.9,0.5,0),Vector3(0.13,1,0.48),Color("c9641c")]],list]
		Kind.POLE:
			return [
				[[Vector3(0,0.3,0),Vector3(0.38,0.6,0.38),Color("9ba2ab")],[Vector3(0,1.75,0),Vector3(0.2,2.4,0.2),Color("aeb5be")]],
				[[Vector3(0,4.55,0),Vector3(0.16,3.2,0.16),Color("b8c0c9")]],
				[[Vector3(-0.9,6.2,0),Vector3(1.9,0.12,0.12),Color("aeb5be")],[Vector3(-1.95,6.17,0),Vector3(0.8,0.16,0.34),Color("9ba2ab")],[Vector3(-1.95,6.07,0),Vector3(0.62,0.06,0.26),Color("fff1c4")]]]
		Kind.TREE:
			return [
				[[Vector3(0,1.5,0),Vector3(0.38,3,0.38),Color("705143")]],
				[[Vector3(0,3.4,0),Vector3(3,2.8,3),Color("36845e")]],
				[[Vector3(0,4.85,0),Vector3(2,1.7,2),Color("76ae59")]]]
		Kind.CART:
			for side in [-1,1]:
				list.append([Vector3(side*0.55,0.3,0.42),Vector3(0.12,0.6,0.6),BLACK,true])
				# It rests on two legs on the side of the customers.
				list.append([Vector3(side*0.78,0.2,-0.38),Vector3(0.1,0.4,0.1),BLACK])
			list.append([Vector3(0,0.72,0),Vector3(1.8,0.66,0.95),Color("d8433a")])
			return [list,
				[[Vector3(0,1.1,0),Vector3(1.9,0.1,1.1),Color("f3ead2")],[Vector3(-0.45,1.27,0),Vector3(0.6,0.24,0.6),Color("f2b632")],[Vector3(0.45,1.24,0.1),Vector3(0.5,0.18,0.5),Color("6fae4e")]],
				[[Vector3(0,1.65,-0.35),Vector3(0.07,1.1,0.07),STEEL],[Vector3(0,2.25,-0.1),Vector3(2.1,0.12,1.7),Color("f7f0df")],[Vector3(0,2.34,-0.1),Vector3(1.1,0.1,0.9),Color("d8433a")]]]
		Kind.SIGNAL:
			return [
				[[Vector3(0,3.9,0),Vector3(0.24,7.8,0.24),Color("f2b51d")]],
				[[Vector3(-2.5,7.68,0),Vector3(5.2,0.19,0.19),Color("f2b51d")]],
				[[Vector3(-4.85,6.50,0),Vector3(0.96,2.36,0.46),Color("2c3038")]]]
		Kind.BIN:
			return [[[Vector3(0,0.43,0),Vector3(0.48,0.86,0.48),Color("2e753e")],[Vector3(0,0.66,0),Vector3(0.5,0.12,0.5),Color("3b8e4c")],[Vector3(0,0.93,0),Vector3(w,0.14,l),Color("20592b")]]]
		Kind.BAGS:
			# Black rubbish bags and a blue recycling bag, one part for each.
			for sack: Array in [[Vector3(-0.3,0.25,0.08),Vector3(0.6,0.5,0.58),Color("23272e")],[Vector3(0.28,0.23,-0.12),Vector3(0.62,0.46,0.56),Color("2e333c")],
					[Vector3(0.18,0.2,0.22),Vector3(0.5,0.4,0.46),Color("3a8ee6")],[Vector3(-0.04,0.6,-0.02),Vector3(0.56,0.46,0.52),Color("2b2f38")],
					[Vector3(-0.34,0.53,-0.1),Vector3(0.36,0.32,0.36),Color("3b404c")]]:
				list.append([sack])
			return list
		Kind.CRATES:
			# Wooden crate and cardboard boxes, one part for each.
			for crate: Array in [[-0.28,0.0,Color("b87d3e")],[0.28,0.0,Color("c99254")],[-0.05,0.43,Color("d9a86c")],[0.02,0.86,Color("c28c50")]]:
				list.append([[Vector3(crate[0],crate[1]+0.19,0),Vector3(0.53,0.38,l),crate[2]],[Vector3(crate[0],crate[1]+0.39,0),Vector3(0.45,0.08,l-0.1),Color("a87039")]])
			return list
		Kind.BENCH:
			return [
				[[Vector3(-0.65,0.21,0),Vector3(0.14,0.42,0.48),Color("2c3038")]],
				[[Vector3(0.65,0.21,0),Vector3(0.14,0.42,0.48),Color("2c3038")]],
				[[Vector3(0,0.46,0),Vector3(w,0.08,l),Color("b56530")],[Vector3(0,0.74,0.23),Vector3(w,0.32,0.07),Color("b56530")]]]
		Kind.SIGN:
			return [
				[[Vector3(0,1.65,0.03),Vector3(0.1,3.3,0.1),STEEL]],
				[[Vector3(0,2.98,-0.04),Vector3(w,0.42,0.05),Color("1f5fa8")],[Vector3(0,2.98,-0.068),Vector3(0.72,0.16,0.01),Color.WHITE]]]
		Kind.VASE:
			return [
				[[Vector3(-0.2,0.3,0),Vector3(0.4,0.6,l),STONE]],
				[[Vector3(0.2,0.3,0),Vector3(0.4,0.6,l),STONE]],
				[[Vector3(0,0.62,0),Vector3(0.66,0.06,0.66),Color("4c382b")],[Vector3(0,0.97,0),Vector3(0.68,0.66,0.68),LEAVES]]]
		Kind.BOOTH:
			# The egg of the public telephones.
			var shell := Color("e8762c")
			return [
				[[Vector3(0,0.85,0.1),Vector3(0.12,1.7,0.12),STEEL]],
				[[Vector3(0,1.65,0.32),Vector3(0.78,0.9,0.1),shell],[Vector3(0,2.12,0),Vector3(0.8,0.16,0.72),shell],[Vector3(-0.4,1.65,0.02),Vector3(0.1,0.9,0.66),shell],[Vector3(0.4,1.65,0.02),Vector3(0.1,0.9,0.66),shell],[Vector3(0,1.55,0.2),Vector3(0.26,0.42,0.16),BLACK]]]
		Kind.STALL:
			# A street vendor: a table with a cloth, goods and a parasol.
			for side in [-1,1]:
				list.append([Vector3(side*0.75,0.37,0),Vector3(0.08,0.74,0.7),BLACK])
			list.append([Vector3(0,0.78,0),Vector3(1.8,0.12,0.95),Color("2874ce")])
			var goods := []
			for i in 6:
				goods.append([Vector3(-0.68+i*0.27,0.95,0.12 if i%2 else -0.16),Vector3(0.22,0.22,0.34),[Color("f2c230"),Color("d8433a"),Color("f3ead2"),Color("6fae4e")][i%4]])
			return [list,goods,
				[[Vector3(0,1.5,0.35),Vector3(0.06,1.4,0.06),STEEL],[Vector3(0,2.18,0),Vector3(w,0.12,l),Color("f2c230")],[Vector3(0,2.26,0),Vector3(0.9,0.08,0.7),Color("158887")]]]
		Kind.BIKE:
			list.append([Vector3(0,0.61,0),Vector3(0.58,0.45,1.35),paint])
			list.append([Vector3(0,0.9,0.22),Vector3(0.45,0.15,0.82),BLACK])
			list.append([Vector3(0,1,-0.71),Vector3(w,0.11,0.14),BLACK])
		Kind.BUS:
			# A city bus: a white roof, windows all along it, and its doors on the right.
			list.append([Vector3(0,0.86,0),Vector3(w,1.12,l),paint])
			list.append([Vector3(0,1.96,0),Vector3(w*0.97,1.1,l*0.995),GLASS])
			list.append([Vector3(0,2.76,0),Vector3(w,0.5,l),paint])
			list.append([Vector3(0,3.03,0),Vector3(w*0.9,0.06,l*0.96),Color("e8ebee")])
			for i in 6:
				list.append([Vector3(0,1.96,l*(-0.4+0.16*i)),Vector3(w*0.99,1.12,0.12),paint])
			for z in [-0.38,-0.02,0.3]:
				list.append([Vector3(w/2,1.3,l*z),Vector3(0.05,2,1.15),Color("bdc6cf")])
			list.append([Vector3(0,2.74,-l/2),Vector3(1.7,0.3,0.06),BLACK])
			list.append([Vector3(0.2,2.74,-l/2-0.02),Vector3(0.9,0.14,0.05),Color("ffb52e")])
			for side in [-1,1]:
				list.append([Vector3(side*w*0.38,0.75,l/2),Vector3(0.3,0.3,0.06),Color("fa3325")])
				list.append([Vector3(side*w*0.37,0.62,-l/2),Vector3(0.42,0.2,0.06),Color("fff5c6")])
		_:
			list.append([Vector3(0,0.62,0),Vector3(w,0.69,l),paint])
			var cab := 2.35 if type==Kind.TRUCK else l*0.68
			var z := (cab-l)/2 if type==Kind.TRUCK else 0.15
			list.append([Vector3(0,(h+0.86)/2,z),Vector3(w*0.93,h-0.98,cab),GLASS])
			list.append([Vector3(0,h-0.06,z),Vector3(w*0.95,0.12,cab),paint])
			if type==Kind.TRUCK:
				list.append([Vector3(0,2,1.25),Vector3(w,2.2,l-2.5),Color("d6dbe3")])
			elif type==Kind.VAN:
				list.append([Vector3(0,1.6,1.23),Vector3(w,1.4,2.93),paint])
			for side in [-1,1]:
				list.append([Vector3(side*w*0.35,0.77,l/2),Vector3(0.39,0.19,0.06),Color("fa3325")])
				list.append([Vector3(side*w*0.35,0.77,-l/2),Vector3(0.39,0.19,0.06),Color("fff5c6")])
	for end in [-1,1]:
		for side in ([0] if type==Kind.BIKE else [-1,1]):
			list.append([Vector3(side*(w/2-0.09),0.35,end*l*0.33),Vector3(0.24,0.7,0.7),BLACK,true])
	return [list]

# Contacts matter only after a hit; watching the whole fleet costs physics time.
func watch(on: bool) -> void:
	continuous_cd = on
	max_contacts_reported = 3 if on else 0
	contact_monitor = on
	# Rolling bodies slide further than debris, so a push keeps its momentum.
	if drives(kind):
		if not rolling:
			rolling = PhysicsMaterial.new()
			rolling.friction = 0.45
		physics_material_override = rolling if on else null

func chain(other: Node) -> void:
	if not echo and loose and other.has_method("strike") and not other.loose and linear_velocity.length()>4:
		var blow := Blow.between(transform,size,other.transform,other.size,linear_velocity-other.motion) if drives(other.kind) else null
		other.call_deferred("strike",linear_velocity*minf(1,mass/other.mass),position,blow)

static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z).normalized()

# Where and which way one box hits another, seen from above.
class Blow:
	# From the one that hits to the other one, level.
	var way: Vector3
	var at: Vector3
	# 1 for a full blow, close to 0 when it only grazes.
	var share := 1.0

	# Half of a box, measured along a direction.
	static func half(frame: Basis,box: Vector3,to: Vector3) -> float:
		return (absf(frame.x.dot(to))*box.x+absf(frame.y.dot(to))*box.y+absf(frame.z.dot(to))*box.z)/2

	# At the first contact the two may already be well inside each other, so the side
	# that was hit is the last one along which they met. Without a speed, for bodies
	# that already push each other, it is the one with the least in common.
	static func between(a: Transform3D,box_a: Vector3,b: Transform3D,box_b: Vector3,speed := Vector3.ZERO) -> Blow:
		var blow := Blow.new()
		var gap := b.origin-a.origin
		var least := INF
		var main := Vector3.ZERO
		for frame: Basis in [a.basis,b.basis]:
			for i in 3:
				var to := Vector3(frame[i].x,0,frame[i].z)
				# The one that points up, or nearly.
				if to.length_squared()<0.25:
					continue
				to = to.normalized()
				if gap.dot(to)<0:
					to = -to
				var common := half(a.basis,box_a,to)+half(b.basis,box_b,to)-gap.dot(to)
				if speed!=Vector3.ZERO:
					var closing := speed.dot(to)
					if closing<0.5:
						continue
					common = maxf(common,0)/closing
				if common<least:
					least = common
					main = to
		if main==Vector3.ZERO:
			return null
		# Along the side that was hit: how much of it, and around which point.
		var along := main.cross(Vector3.UP)
		var wide_a := half(a.basis,box_a,along)
		var wide_b := half(b.basis,box_b,along)
		var here := a.origin.dot(along)
		var there := b.origin.dot(along)
		var from := maxf(here-wide_a,there-wide_b)
		var to := minf(here+wide_a,there+wide_b)
		if speed!=Vector3.ZERO:
			blow.share = clampf((to-from)/(2*minf(wide_a,wide_b)*FULL),0,1)
		blow.way = (main*blow.share+along*(1-blow.share)*(1.0 if there>=here else -1.0)).normalized()
		blow.at = b.origin-main*half(b.basis,box_b,main)+along*((from+to)/2-there)
		return blow

# Objects of the street. Lighter ones answer more strongly than heavy ones.
func strength() -> float:
	return clampf(1350/(mass+400),0.22,1.6)

# `weight` is the mass of who hits. Vehicles need to know where: see Blow.
func strike(incoming: Vector3,origin: Vector3,blow: Blow = null,weight := 1000.0) -> void:
	# A blow may arrive one step late, when it is no longer on the street.
	if loose or not visible:
		return
	var relative := incoming-motion
	var way := blow.way if blow else flat(position-origin)
	var closing := relative.dot(way)
	if blow:
		# Even a graze moves it a little out of the way.
		closing = maxf(closing,minf(relative.length()*0.1,2.5))
	if closing<0.5:
		return
	loose = true
	# The crowd must know in this very tick what has just been set loose.
	get_parent().broken.append(self)
	get_parent().struck.emit(self,relative,origin)
	sane = transform
	if kind in FRAGILE and get_parent().can_break():
		break_apart(relative)
		return
	# Once hit, vehicles become solid obstacles for the driver.
	if lane >= 0:
		collision_layer = 16
	elif kind in FRAGILE:
		collision_layer = 8
		collision_mask = 33|Flora.TRUNKS
	watch(not kind in FRAGILE)
	freeze = false
	sleeping = false
	if drives(kind):
		throw(way*closing,blow.at if blow else position-way*size.z/2,weight)
		return
	var direction := relative.normalized()
	var lateral := direction.cross(Vector3.UP)
	var side := clampf((position-origin).dot(lateral),-1,1)
	if absf(side)<0.18 and closing>8:
		side = 0.38 if position.x>=0 else -0.38
	var impulse := minf(26,closing*strength())
	var lift := clampf((closing-7)*0.42*strength(),0,10)
	linear_velocity = motion + direction*impulse + lateral*side*impulse*0.45 + Vector3.UP*lift
	angular_velocity = lateral*lift*0.6 + Vector3.UP*side*impulse*0.45 + direction*side*lift

# A vehicle leaves with part of the speed of the blow. Hit away from its middle it turns
# around; from the side, or hard enough, it leaves the ground and rolls over the way it
# is going.
func throw(push: Vector3,at: Vector3,weight: float) -> void:
	var rule: Impact = IMPACTS[kind]
	var way := push.normalized()
	var gain := minf(26,push.length()*rule.push*might(weight))
	var over := maxf(0,gain-rule.hold)
	linear_velocity = motion+way*gain+Vector3.UP*minf(over*rule.lift,rule.highest)
	var arm := at-position
	var turn := arm.z*way.x-arm.x*way.z
	var broad := absf(way.dot(basis.x))
	angular_velocity = Vector3.UP*clampf(turn*gain*rule.spin*12/(size.x*size.x+size.z*size.z),-9,9)
	angular_velocity += Vector3.UP.cross(way)*over*rule.tumble*lerpf(0.35,1,broad)

# Heavier vehicles hit harder and are slowed down less, but not in proportion.
static func might(weight: float) -> float:
	return sqrt(weight/1000)

# Push a body that was already hit. Returns the speed the driver gives up.
func shove(incoming: Vector3,origin: Vector3,blow: Blow = null,weight := 1000.0) -> Vector3:
	var away := blow.way if blow else flat(position-origin)
	var closing := (incoming-linear_velocity).dot(away)
	if closing<0.1:
		return Vector3.ZERO
	sleeping = false
	var power: float = IMPACTS[kind].push*might(weight) if drives(kind) else strength()
	var arm := (blow.at if blow else origin)-position
	var side := clampf(away.x*arm.z-away.z*arm.x,-1,1)
	linear_velocity += away*closing*minf(1,power) + Vector3.UP*clampf((closing-7)*0.3*power,0,5)
	angular_velocity += Vector3.UP*side*closing*0.1
	return away*closing*resistance(weight)

# Share of the speed of the blow that the driver loses.
func resistance(weight := 1000.0) -> float:
	return (IMPACTS[kind].loss if drives(kind) else clampf(mass/10000,0.005,0.48))/might(weight)

# The pieces of what is drawn right now, so that what breaks is what was there:
# [{mesh, center, size, turn, stretch, paint}] in the frame of the body.
func slices() -> Array:
	var out := []
	var walk: Array = [[model,model.transform]]
	while not walk.is_empty():
		var item: Array = walk.pop_back()
		var at: Transform3D = item[1]
		for child: Node in item[0].get_children():
			if child is Node3D and child.visible:
				walk.append([child,at*child.transform])
		var drawn := item[0] as MeshInstance3D
		if not drawn or not drawn.mesh:
			continue
		var stretch := at.basis.get_scale()
		for bit: Dictionary in Slicer.cut(drawn.mesh,drawn.material_override):
			out.append({mesh=bit.mesh,center=at*(bit.center as Vector3),
				size=((bit.size as Vector3)*stretch*0.8).abs().max(Vector3.ONE*0.08),
				turn=at.basis.orthonormalized(),stretch=stretch,paint=drawn.material_override})
	if out.size()>MOST:
		out.sort_custom(func(a,b): return a.size.length_squared()>b.size.length_squared())
		out.resize(MOST)
	return out

# Swap the intact model for its pre-cut sections at the same transform.
func break_apart(impact: Vector3) -> void:
	collision_layer = 0
	collision_mask = 0
	var sliced := slices()
	if not sliced.is_empty():
		parts = sliced
	model.hide()
	age = 0
	var direction := flat(impact)
	var lateral := direction.cross(Vector3.UP)
	var speed := minf(impact.length(),14)
	for i in parts.size():
		var part: Dictionary = parts[i]
		var piece := RigidBody3D.new()
		piece.mass = maxf(4,mass/parts.size())
		piece.collision_layer = 8
		piece.collision_mask = 33|Flora.TRUNKS
		piece.continuous_cd = true
		piece.angular_damp = 0.6
		piece.disable_mode = DISABLE_MODE_KEEP_ACTIVE
		get_parent().add_child(piece)
		piece.global_transform = global_transform*Transform3D(part.get("turn",Basis.IDENTITY),part.center)
		var collider := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = part.size
		collider.shape = shape
		piece.add_child(collider)
		var visual := MeshInstance3D.new()
		visual.mesh = part.mesh
		visual.material_override = part.get("paint")
		visual.scale = part.get("stretch",Vector3.ONE)
		visual.visibility_range_end = Ranges.open().fragment[0]
		piece.add_child(visual)
		# The base is swept aside and the top lags behind and topples. A canopy is
		# as wide as the car, so it is tossed up and over the chase camera.
		var level := clampf(part.center.y/size.y+0.5,0,1)
		var forward := lerpf(0.75,0.3,level)
		var rise := lerpf(minf(speed*0.2,3),1,level)
		var spread: float = [-1.0,1.0,-0.6][i%3]*(2.5+speed*0.2)
		if kind==Kind.TREE and i>0:
			forward = 0.1
			rise = 10
			spread *= 0.2
		piece.linear_velocity = direction*speed*forward + Vector3.UP*rise + lateral*spread
		piece.angular_velocity = lateral*lerpf(3,0.9,level) + Vector3.UP*spread*0.4
		fragments.append(piece)
		spots.append(piece.transform)
		anchors.append(piece.position)
	get_parent().broke.emit(self)

# One step along the lane, as far and as fast as flow.gd last decided. Here, and not
# there, because a script reads its own things much faster than those of others.
# True when a stretch may have ended, for flow.gd to say what comes next.
func roll(dt: float) -> bool:
	# While squeezing past the clock waits, unless it got stuck and must try again.
	if detour>0 and (cruise>2 or still>1.5):
		detour = maxf(0,detour-dt)
	still = still+dt if cruise<0.2 else 0.0
	var desired := minf(target_speed,sqrt(8.0*room))
	if desired!=cruise:
		cruise = move_toward(cruise,desired,dt*(3.0 if desired>cruise else (5.0 if desired>cruise-2 else 9.0)))
	var travel := minf(room,cruise*dt)
	stride = travel
	if travel<=0:
		# Stopped, as so many are at the lights: nothing else changes.
		return false
	room -= travel
	distance += travel
	if offset!=target_offset or yaw!=0:
		# Sharper steering is allowed only when squeezing past an obstacle slowly.
		var slope := lerpf(0.6,SHIFT,clampf((cruise-3)/5,0,1)) if detour>0 else SHIFT
		var before := offset
		offset = move_toward(before,target_offset,travel*slope)
		if travel>0.001:
			yaw = move_toward(yaw,atan2(offset-before,travel),dt*1.2)
			# When angled, the nose and tail extend farther sideways than the wheels.
			var y: float = way.lanes[lane]+offset
			var margin := minf(y-way.left,way.right-y)-size.x/2-KERB
			var angle := maxf(0,margin*2/size.z)
			yaw = clampf(yaw,-angle,angle)
	return turn!=null or pass_through!=null or committed

# Caught between two walls a piece trembles for ever and goes nowhere: let it rest.
# So does what has been rolling about for long, and what nobody is near to.
func calm(dt: float) -> void:
	age += dt
	settling += dt
	if settling<1:
		return
	settling = 0
	for i in fragments.size():
		var piece := fragments[i]
		if piece.sleeping:
			continue
		var pace := piece.linear_velocity.length()
		var gone := Tiers.away(Vector2(piece.position.x,piece.position.z))>Tiers.DEBRIS
		if pace<1 and piece.position.distance_to(anchors[i])<0.06 or pace<2 and (gone or age>Tiers.TIRED) or age>Tiers.TIRED*2:
			piece.sleeping = true
		anchors[i] = piece.position

func repair() -> void:
	for piece in fragments:
		piece.queue_free()
	fragments.clear()
	spots.clear()
	anchors.clear()
	settling = 0
	model.show()
	watch(false)
	collision_layer = 2
	collision_mask = 51|Flora.TRUNKS
	freeze = true
	loose = false
	unseen = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
