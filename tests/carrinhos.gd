extends SceneTree
# Carrinhos de açaí e cachorro-quente: elementos soltos, batida do carro e volta
# no reinício. Com janela e "-- pasta" também grava fotos de antes e depois.
# Uso: tools/godot --headless -s tests/carrinhos.gd
const Layout = preload("../world/carrinhos/layout.gd")
const Carts = preload("../world/carrinhos/carts.gd")
const BreakableProps = preload("../world/breakable_props.gd")

var failures := 0
var folder := ""

func check(ok: bool, title: String, detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ", title, " ", detail)
	if not ok:
		failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	print("SUITE begins TestCarrinhos")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		folder = args[0]
	for kind in 2:
		var model := Carts.load_kind(kind)
		check(model.parts.size() >= 16, "modelo %d tem os elementos separados" % kind, model.parts.size())

	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var tour: Node3D = current_scene.get_node("Tour")
	await frames(tour, 40)
	var carts: Array = tour.breakable.entries.filter(func(e): return e.style == BreakableProps.Style.CART)
	check(carts.size() == Layout.SPOTS.size() + preload("../world/feira/layout.gd").market_carts().size(), "um objeto quebrável por lugar", carts.size())

	tour.set_physics_process(false)
	for n in 2:
		await crash(tour, carts[n], ["acai", "cachorro"][n])
	tour.breakable.reset()
	check(tour.breakable.pieces.is_empty() and carts.all(func(e): return not e.broken and e.nodes.all(func(x): return x.visible)),
			"o reinício devolve os carrinhos inteiros")
	print("SUITE ends ", failures, " falhas")
	quit(1 if failures else 0)

func crash(tour: Node3D, e: BreakableProps.Entry, title: String) -> void:
	var car: CharacterBody3D = tour.car
	var front: Vector3 = e.frame.basis.z
	var along: Vector3 = e.frame.basis.x
	car.position = e.pos - along * 9.0 + front * 1.0
	car.velocity = Vector3.ZERO
	if tour.stream:
		tour.stream.arrive(PackedVector3Array([car.position]))
	var cam: Camera3D = tour.get_node("Camera")
	cam.position = e.pos + front * 4.6 - along * 1.6 + Vector3.UP * 2.6
	cam.look_at(e.pos + Vector3.UP * 1.3)
	await frames(tour, 90)
	await snap(title + "_antes")
	car.position = e.pos - along * 2.0 + Vector3.UP * 0.3
	car.velocity = along * 16.0
	tour.breakable.step(0.016, car, tour)
	check(e.broken, title + ": o carro derruba", car.velocity.length())
	check(tour.breakable.pieces.size() >= e.parts.size(), title + ": cada elemento vira um destroço",
			[tour.breakable.pieces.size(), e.parts.size()])
	car.position = e.pos - along * 30.0
	cam.position = e.pos + front * 7.5 + Vector3.UP * 3.6
	cam.look_at(e.pos + along * 2.5 + Vector3.UP * 1.0)
	await frames(tour, 14)
	await snap(title + "_batida")
	await frames(tour, 150)
	# Só os deste carrinho: os do anterior ficaram num setor já solto.
	var mine: Array = tour.breakable.pieces.slice(-e.parts.size())
	var lost := []
	for i in mine.size():
		var y: float = mine[i].body.position.y - e.pos.y
		if y < -3.0:
			lost.append([e.parts[i].name, snappedf(y, 0.1), mine[i].body.position.distance_to(e.pos)])
	check(lost.is_empty(), title + ": nenhum destroço atravessa o chão", lost)

func frames(tour: Node3D, many: int) -> void:
	for i in many:
		# Sem foco, o jogo pausa sozinho e nada se mexe.
		paused = false
		tour.paused = false
		await physics_frame

func snap(title: String) -> void:
	if folder.is_empty():
		return
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png(folder.path_join(title + ".png"))
