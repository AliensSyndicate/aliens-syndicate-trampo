extends Node3D
# Trees, lamps and lights that are too far to be hit: one MultiMesh for each kind in
# each square of 200 m, so that the engine leaves out whole squares that are behind the
# camera, behind buildings or too far. Whoever gets a body near the player, or lies
# broken, is taken out of its MultiMesh and put back later.
const Streets = preload("../streets.gd")
const Profile = preload("profile.gd")
const Body = preload("../traffic_body.gd")
const SignalKit = preload("../poles/signal_kit.gd")
# Columns of art/vegetacao/tex/cards.png.
const COLUMNS := 7.0
const SIDE := 200.0
# From the middle of a square to where its things may be.
const HALF := 100.0
# Beyond this only the share of them that the profile wants is drawn.
const THIN := 260.0

class Patch:
	var many := MultiMesh.new()
	var node := MultiMeshInstance3D.new()
	var middle: Vector2
	# How many of them there are, and how many are drawn, or -1 for all.
	var count := 0
	var shown := -1

var patches: Array[Patch] = []
# Spot to [patch, place in it, height].
var places := {}
var hidden := {}
var share := 1.0

func lay(streets: Streets,meshes: Dictionary,talls: Array) -> void:
	for p in patches:
		p.node.queue_free()
	patches.clear()
	places.clear()
	hidden.clear()
	var groups := {}
	for s in streets.spots:
		if (meshes.has(s.kind) or s.kind==Body.Kind.SIGNAL) and not s.gone:
			var look := SignalKit.far_key(SignalKit.plan(s,streets)) if s.kind==Body.Kind.SIGNAL else ""
			groups.get_or_add([s.kind,floori(s.at.x/SIDE),floori(s.at.y/SIDE),look],[]).append(s)
	for key: Array in groups:
		# In an order that has nothing to do with where they are: the first ones are
		# the ones that stay when they are thinned out.
		var spots: Array = groups[key]
		spots.sort_custom(func(a,b): return a.id*37%101<b.id*37%101)
		var p := Patch.new()
		p.middle = (Vector2(key[1],key[2])+Vector2.ONE*0.5)*SIDE
		p.many.transform_format = MultiMesh.TRANSFORM_3D
		p.many.mesh = SignalKit.far(key[3]) if key[0]==Body.Kind.SIGNAL else meshes[key[0]]
		p.many.use_custom_data = key[0]==Body.Kind.TREE
		p.many.instance_count = spots.size()
		p.count = spots.size()
		for i in spots.size():
			p.many.set_instance_transform(i,spots[i].frame(talls[key[0]]))
			if p.many.use_custom_data:
				p.many.set_instance_custom_data(i,Color(float(Body.variant_of(spots[i].id))/COLUMNS,0,0))
			places[spots[i]] = [p,i,talls[key[0]]]
		p.node.multimesh = p.many
		p.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p.node)
		patches.append(p)
	adjust(Profile.open())

func adjust(profile: Profile) -> void:
	share = profile.clutter
	for p in patches:
		p.node.visible = share>0
		p.node.visibility_range_end = profile.clutter_reach+HALF
		p.many.visible_instance_count = -1
		p.shown = -1

# Now and then, from where the player is.
func thin(focus: Vector2) -> void:
	if share>=1:
		return
	for p in patches:
		var count := p.count if p.middle.distance_squared_to(focus)<THIN*THIN else ceili(p.count*share)
		if p.shown!=count:
			p.shown = count
			p.many.visible_instance_count = count

func mask(s: Streets.Spot,on: bool) -> void:
	if not places.has(s) or hidden.has(s)==on:
		return
	var place: Array = places[s]
	var many: MultiMesh = place[0].many
	if on:
		hidden[s] = true
		many.set_instance_transform(place[1],Transform3D(Basis.from_scale(Vector3.ZERO),s.frame(place[2]).origin))
	else:
		hidden.erase(s)
		many.set_instance_transform(place[1],s.frame(place[2]))
