extends SceneTree
# Escolhe os lugares dos carrinhos de açaí e cachorro-quente, espalhados pelas
# calçadas, e grava world/carrinhos/layout.gd. Rode de novo se o mapa mudar.
# Uso: tools/godot --headless -s tools/carrinhos.gd
const Streets = preload("../world/streets.gd")
const Soil = preload("../world/soil.gd")
const Plan = preload("../world/city_plan.gd")
const Network = preload("../world/roads/network.gd")
const BreakableProps = preload("../world/breakable_props.gd")
const Flora = preload("../world/flora/flora.gd")
const Scenery = preload("../world/scenery.gd")

const HOW_MANY := 20
const OUT := "res://world/carrinhos/layout.gd"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var breakable := BreakableProps.new()
	root.add_child(breakable)
	root.add_child(preload("../world/blockout.gd").new())
	root.add_child(Flora.new(true, breakable))
	root.add_child(Scenery.new(null, null, breakable))
	for i in 3:
		await physics_frame
	Soil.survey(root.world_3d, func(x, z): return Plan.point(x, z).y)
	var streets := Streets.open(load(Network.HERE))
	var space := root.world_3d.direct_space_state
	var found: Array = []
	for loop in streets.loops:
		var count: int = loop.points.size()
		for k in range(0, count, 2):
			# Nada de curva: ali o carrinho fecharia a passagem.
			if absf(loop.inward(k).angle_to(loop.inward((k + 3) % count))) > 0.2:
				continue
			if loop.gates.keys().any(func(g): return absi(posmod(k - g + count / 2, count) - count / 2) < 6):
				continue
			var inward: Vector2 = loop.inward(k)
			var turn := atan2(-inward.x, -inward.y)
			for offset in [0.35, 0.9, 1.5]:
				var at: Vector2 = loop.points[k] + inward * offset
				if absf(at.x) > 610 or absf(at.y) > 610 or at.length() < 45:
					continue
				if clear(at, turn, streets, breakable, space):
					found.append([at, turn])
					break
	print("lugares possíveis: ", found.size())
	if found.size() < HOW_MANY:
		quit(1)
		return
	# O primeiro perto da Praça da Sé, onde a partida começa; cada um dos outros o
	# mais longe possível dos que já foram escolhidos.
	var chosen: Array = [found.reduce(func(a, b): return a if a[0].length() < b[0].length() else b)]
	while chosen.size() < HOW_MANY:
		var best: Array = []
		var far := -1.0
		for f: Array in found:
			var near := INF
			for c: Array in chosen:
				near = minf(near, f[0].distance_squared_to(c[0]))
			if near > far:
				far = near
				best = f
		chosen.append(best)
	var lines := PackedStringArray()
	for i in chosen.size():
		var at: Vector2 = chosen[i][0]
		lines.append("\t[%d, %.2f, %.2f, %.2f, %.3f]," % [i % 2, at.x, Soil.height(at), at.y, chosen[i][1]])
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string("# Gerado por tools/carrinhos.gd: não edite.\n# [tipo (0 açaí, 1 cachorro-quente), x, altura, z, giro]\nconst SPOTS := [\n" + "\n".join(lines) + "\n]\n")
	file.close()
	print("layout.gd: %d carrinhos" % chosen.size())
	quit()

func clear(at: Vector2, turn: float, streets: Streets, breakable: BreakableProps, space: PhysicsDirectSpaceState3D) -> bool:
	# Longe da pista, para quem só passa pela faixa não derrubar.
	if streets.kerb(at) < 1.3 or not Soil.firm(at):
		return false
	var height := Soil.height(at)
	var along := Vector2(cos(turn), -sin(turn))
	if absf(Soil.height(at + along) - Soil.height(at - along)) > 0.2:
		return false
	for s in streets.spots:
		if s.at.distance_squared_to(at) < 3.0 * 3.0:
			return false
	for e: BreakableProps.Entry in breakable.entries:
		if Vector2(e.pos.x, e.pos.z).distance_squared_to(at) < 3.0 * 3.0:
			return false
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.8, 2.4, 1.3)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1 | Flora.TRUNKS
	query.transform = Transform3D(Basis(Vector3.UP, turn), Vector3(at.x, height + 1.65, at.y))
	if not space.intersect_shape(query, 1).is_empty():
		return false
	# Nada em cima: nem viaduto, nem túnel, nem marquise.
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, height + 0.5, at.y), Vector3(at.x, height + 25.0, at.y), 1)
	return space.intersect_ray(ray).is_empty()
