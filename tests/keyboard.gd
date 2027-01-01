extends SceneTree
# Testa o reconhecimento de teclado PC (Windows/Linux) e Mac (macOS):
# - WASD, Setas, Shift (freio/drift/ré), Espaço (nitro), P/Esc (pausa/voltar),
#   M/Tab (mapa aéreo), R (reiniciar), E/Enter (aceitar corrida), F3 (FPS).
# - Atalhos de sistema (Cmd/Meta no Mac e Ctrl no PC) não disparam ações do jogo.
# - Tanto physical_keycode quanto keycode são reconhecidos.
# - Os pedais visuais no HUD acendem com as teclas no modo manual.
const Keyboard = preload("res://services/keyboard.gd")
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String, detail: Variant = "") -> void:
	checks += 1
	if not ok:
		failed += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", what, str(detail)])

func key_event(code: Key, pressed := true, physical := true, meta := false, ctrl := false) -> InputEventKey:
	var ev := InputEventKey.new()
	if physical:
		ev.physical_keycode = code
	else:
		ev.keycode = code
	ev.pressed = pressed
	ev.meta_pressed = meta
	ev.ctrl_pressed = ctrl
	return ev

func run() -> void:
	Keyboard.ensure()
	# 1. Ações registradas no InputMap com eventos físico e lógico
	for action: String in Keyboard.BINDINGS:
		check(InputMap.has_action(action), "action registered: " + action)
		var evs := InputMap.action_get_events(action)
		check(evs.size() >= Keyboard.BINDINGS[action].size() * 2, "physical+logical events for " + action, evs.size())

	# 2. Matching direto: physical_keycode e keycode
	check(Keyboard.matches(key_event(KEY_A, true, true), "drive_left"), "physical A -> drive_left")
	check(Keyboard.matches(key_event(KEY_A, true, false), "drive_left"), "logical A -> drive_left")
	check(Keyboard.matches(key_event(KEY_LEFT, true, true), "drive_left"), "physical LEFT -> drive_left")
	check(Keyboard.matches(key_event(KEY_D, true, true), "drive_right"), "physical D -> drive_right")
	check(Keyboard.matches(key_event(KEY_RIGHT, true, false), "drive_right"), "logical RIGHT -> drive_right")
	check(Keyboard.matches(key_event(KEY_S, true, true), "drive_brake"), "physical S -> drive_brake")
	check(Keyboard.matches(key_event(KEY_DOWN, true, true), "drive_brake"), "physical DOWN -> drive_brake")
	check(Keyboard.matches(key_event(KEY_SHIFT, true, true), "drive_brake"), "physical SHIFT -> drive_brake")
	check(Keyboard.matches(key_event(KEY_SPACE, true, true), "drive_nitro"), "physical SPACE -> drive_nitro")
	check(Keyboard.matches(key_event(KEY_M, true, true), "drive_map"), "physical M -> drive_map")
	check(Keyboard.matches(key_event(KEY_TAB, true, true), "drive_map"), "physical TAB -> drive_map")
	check(Keyboard.matches(key_event(KEY_P, true, true), "drive_pause"), "physical P -> drive_pause")
	check(Keyboard.matches(key_event(KEY_ESCAPE, true, true), "drive_pause"), "physical ESC -> drive_pause")
	check(Keyboard.matches(key_event(KEY_E, true, true), "drive_accept"), "physical E -> drive_accept")
	check(Keyboard.matches(key_event(KEY_R, true, true), "drive_restart"), "physical R -> drive_restart")
	check(Keyboard.matches(key_event(KEY_F3, true, true), "drive_fps"), "physical F3 -> drive_fps")

	# 3. Modificadores de sistema (Cmd no Mac / Ctrl no PC) bloqueiam atalhos
	check(not Keyboard.matches(key_event(KEY_R, true, true, true, false), "drive_restart"), "Cmd+R blocked")
	check(not Keyboard.matches(key_event(KEY_M, true, true, true, false), "drive_map"), "Cmd+M blocked")
	check(not Keyboard.matches(key_event(KEY_P, true, true, true, false), "drive_pause"), "Cmd+P blocked")
	check(not Keyboard.matches(key_event(KEY_R, true, true, false, true), "drive_restart"), "Ctrl+R blocked")
	check(not Keyboard.matches(key_event(KEY_A, true, true, false, true), "drive_left"), "Ctrl+A blocked")

	# 4. Polling contínuo (steer / brake) com Input.action_press e bloqueio com Cmd/Ctrl
	Input.action_press("drive_right")
	check(Keyboard.right() and Keyboard.steer() == 1.0, "held drive_right steers +1")
	Input.action_press("drive_left")
	check(Keyboard.left() and Keyboard.steer() == 0.0, "held left+right cancels to 0")
	Input.action_release("drive_right")
	check(Keyboard.steer() == -1.0, "held drive_left steers -1")
	Input.action_release("drive_left")
	Input.action_press("drive_brake")
	check(Keyboard.brake(), "held drive_brake brakes")
	Input.action_release("drive_brake")

	# 5. Integração real com scenes/game.tscn
	preload("res://services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	for i in 10:
		paused = false
		await process_frame
	var hud: Node = current_scene.get_node("HUD")
	var tour: Node = current_scene.get_node("Tour")
	tour.manual = true
	tour.paused = false
	tour.menu = false

	# Espaço -> nitro
	tour.trigger = false
	hud._input(key_event(KEY_SPACE))
	check(tour.trigger, "SPACE sets tour.trigger in game")
	tour.trigger = false

	# M -> mapa aéreo on/off
	var was_aerial: bool = tour.aerial
	hud._input(key_event(KEY_M))
	check(tour.aerial != was_aerial, "M toggles aerial map")
	hud._input(key_event(KEY_TAB))
	check(tour.aerial == was_aerial, "TAB toggles aerial map back")

	# Cmd+R / Ctrl+R não reinicia
	var before_manual_pos: Vector3 = tour.car.position
	hud._input(key_event(KEY_R, true, true, true, false))
	check(not tour.paused, "Cmd+R does not disrupt game")

	# S / Shift dispara tour.braked
	tour.braked = false
	hud._input(key_event(KEY_S))
	check(tour.braked, "S sets tour.braked")
	tour.braked = false
	hud._input(key_event(KEY_SHIFT))
	check(tour.braked, "SHIFT sets tour.braked")

	# P pausa, e durante pausa SPACE não aciona nitro; ESC retoma
	hud._input(key_event(KEY_P))
	check(tour.paused, "P pauses game")
	tour.trigger = false
	hud._input(key_event(KEY_SPACE))
	check(not tour.trigger, "SPACE ignored while paused")
	hud._input(key_event(KEY_ESCAPE))
	check(not tour.paused, "ESC resumes game")
	paused = false

	# Pedais visuais sincronizam com teclado
	Input.action_press("drive_left")
	hud._process(0.016)
	check(hud.buttons["left"].active, "HUD left pedal lights up on drive_left")
	Input.action_release("drive_left")
	Input.action_press("drive_right")
	hud._process(0.016)
	check(hud.buttons["right"].active, "HUD right pedal lights up on drive_right")
	Input.action_release("drive_right")
	Input.action_press("drive_brake")
	hud._process(0.016)
	check(hud.buttons["brake"].active, "HUD brake pedal lights up on drive_brake")
	Input.action_release("drive_brake")
	hud._process(0.016)
	check(not hud.buttons["brake"].active, "HUD brake pedal turns off on release")

	# Direção no carro via Keyboard.steer() (A/D)
	for i in 30:
		tour._physics_process(1.0 / 60.0)
		if tour.car.is_on_floor():
			break
	var yaw0: float = tour.car.rotation.y
	tour.car.speed = 18.0
	tour.car.velocity = -tour.car.basis.z * 18.0
	Input.action_press("drive_right")
	for i in 12:
		tour._physics_process(1.0 / 60.0)
	Input.action_release("drive_right")
	check(absf(tour.car.rotation.y - yaw0) > 0.05, "drive_right physically turns car", tour.car.rotation.y - yaw0)

	print("[keyboard] %d checks, %d failures" % [checks, failed])
	quit(int(failed > 0))
