class_name TestDestructibles
extends SceneTree
## Verifies that ALL city props are destructible:
##   - Everything breaks into pieces (cones, bins, bushes, barricades, poles, trees, carts,
##     signals, crates, benches, signs, vases, booths, stalls, bags, Flora trees,
##     Scenery trees/palms, and Praça da Sé palms/jacarandás/trees/lamps)
##   - Zero static TRUNKS=64 wall colliders remain on Flora/Scenery/Square.
const BreakableProps = preload("../world/breakable_props.gd")
const Flora = preload("../world/flora/flora.gd")
const Scenery = preload("../world/scenery.gd")
const Body = preload("../world/traffic_body.gd")
const Slicer = preload("../world/slicer.gd")
const Kind = Body.Kind

var failures := 0

func check(ok: bool, title: String, detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ", title, " ", detail)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var br := BreakableProps.new()
	root.add_child(br)
	var flora := Flora.new(true, br)
	root.add_child(flora)
	var scenery := Scenery.new(null, null, br)
	root.add_child(scenery)
	await physics_frame

	# 1. Confirm zero static TRUNKS wall colliders exist anywhere in Flora/Scenery/Square
	var static_trunks := 0
	for n: Node in [flora, scenery]:
		static_trunks += _count_static_trunks(n)
	check(static_trunks == 0, "zero static TRUNKS wall colliders remain", static_trunks)

	# 2. Confirm all Flora (420 trees + 558 bushes/blooms), Scenery (193 trees/palms) & Square props are registered
	var big_count := 0
	var small_count := 0
	var sample_tree: BreakableProps.Entry = null
	var sample_bush: BreakableProps.Entry = null
	var sample_lamp: BreakableProps.Entry = null
	for e: BreakableProps.Entry in br.entries:
		if e.big:
			big_count += 1
			if e.style == BreakableProps.Style.GREEN_TREE and not sample_tree:
				sample_tree = e
			elif e.style == BreakableProps.Style.LAMP and not sample_lamp:
				sample_lamp = e
		else:
			small_count += 1
			if not sample_bush:
				sample_bush = e
	check(big_count >= 600, "all large trees, palms & lamps registered as destructible", big_count)
	check(small_count >= 1200, "all small bushes, blooms, flowers & planter plants registered", small_count)

	# 3. Large tree breaks into 3 flying pieces
	var before_p := br.pieces.size()
	br.hit_entry(sample_tree, Vector3(0, 0, -20), sample_tree.pos + Vector3(0, 0, 2))
	check(sample_tree.broken and br.pieces.size() - before_p >= 3, "large tree breaks into several flying pieces", br.pieces.size() - before_p)
	check(br.pieces[-1].body.linear_velocity.length() > 3.0, "broken tree pieces fly")

	# 4. Small bush flies whole (1 piece)
	before_p = br.pieces.size()
	br.hit_entry(sample_bush, Vector3(15, 0, -10), sample_bush.pos + Vector3(-1, 0, 1))
	check(sample_bush.broken and br.pieces.size() - before_p >= 1, "small bush comes apart", br.pieces.size() - before_p)
	check(br.pieces[-1].body.linear_velocity.length() > 4.0, "flying bush has launch velocity")

	# 5. Praça da Sé lamp breaks into 3 flying pieces
	if sample_lamp:
		before_p = br.pieces.size()
		br.hit_entry(sample_lamp, Vector3(18, 0, 0), sample_lamp.pos + Vector3(-2, 0, 0))
		check(sample_lamp.broken and br.pieces.size() - before_p >= 3, "lamp post breaks into several flying pieces", br.pieces.size() - before_p)

	# 6. Chaos budget caps total spawned pieces cleanly at MAX_PIECES
	for e: BreakableProps.Entry in br.entries:
		if br.pieces.size() >= BreakableProps.MAX_PIECES:
			break
		if not e.broken and e.big:
			br.hit_entry(e, Vector3(0, 0, -20), e.pos + Vector3(0, 0, 2))
	check(br.pieces.size() <= BreakableProps.MAX_PIECES, "chaos budget caps active debris pieces", [br.pieces.size(), BreakableProps.MAX_PIECES])

	# 7. Reset restores all broken entries and frees all debris
	br.reset()
	await physics_frame
	check(br.pieces.is_empty() and not sample_tree.broken and not sample_bush.broken, "reset restores all props and clears debris")

	# 8. Every object of the sidewalk comes apart; only vehicles stay whole.
	var whole := []
	for k: int in Kind.values():
		if not Body.drives(k) and not k in Body.FRAGILE:
			whole.append(Kind.keys()[k])
	check(whole.is_empty(), "every sidewalk prop breaks into pieces", whole)

	# 9. The pieces put together are the drawing that was there.
	var tube := CylinderMesh.new()
	tube.height = 6.0
	tube.rings = 1
	var box := AABB()
	var cut: Array = Slicer.cut(tube)
	for i in cut.size():
		var bounds := AABB((cut[i].center as Vector3) - (cut[i].size as Vector3) / 2, cut[i].size)
		box = bounds if i == 0 else box.merge(bounds)
	check(cut.size() == 8 and box.position.is_equal_approx(tube.get_aabb().position) and box.size.is_equal_approx(tube.get_aabb().size),
			"slices fill exactly the original shape", [cut.size(), box])

	quit(int(failures > 0))

func _count_static_trunks(node: Node) -> int:
	var n := 0
	if node is StaticBody3D and (node.collision_layer & Flora.TRUNKS) != 0:
		n += 1
	for c: Node in node.get_children():
		n += _count_static_trunks(c)
	return n
