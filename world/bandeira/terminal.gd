extends Node3D
# Vida real e acessos viários do Terminal Bandeira (-250, 105, 48x38 m):
# 1) Acessos (entradas e saídas) ligando as 3 vias de duas faixas do terminal
#    diretamente à Rua São Francisco (leste) e à Av. Vinte e Três de Maio (sul),
#    com asfalto rente ao relevo, faixas tracejadas, setas, zebrado e meio-fio amarelo/preto.
# 2) 8 ônibus REAIS existentes (art/vehicles/bus_eletrico.glb via world/rig.gd, 3 LODs,
#    rodas girando/esterçando e cores municipais de SP) entrando das ruas, parando na
#    faixa de embarque (freio + pisca-alerta), ultrapassando pela faixa de passagem e
#    saindo de volta para as ruas. Freiam para o carro do jogador e para ônibus à frente.
# 3) ~52 passageiros REAIS existentes (world/crowd/cast.res + living.gdshader) esperando,
#    conversando, no celular, sentados nos bancos e caminhando pela passarela curva e
#    pela passarela transversal elevada.

const Rig = preload("../rig.gd")
const Relief = preload("../roads/relief.gd")
const Cast = preload("../crowd/cast.gd")
const Profile = preload("../view/profile.gd")

const OLD_CENTER := Vector2(-250.0, 105.0)
const CENTER := Vector2(37.6, 567.0)
const SX := 56.0 / 48.0
const SZ := 42.0 / 38.0
const BUS_ACTIVE_RANGE := 280.0
const CROWD_ACTIVE_RANGE := 130.0
const BUS_HALF_LEN := 6.3
const BUS_STOP_GAP := 15.5
const PLAYER_STOP_DIST := 11.5

const ASPHALT := Color("3e4450")
const WHITE := Color("f0f2f4")
const YELLOW := Color("f8c828")
const BLACK := Color("262a32")
const CURB_CONC := Color("c9c2b6")

static func _tw(ox: float, oz: float) -> Vector2:
	return Vector2(CENTER.x + (ox - OLD_CENTER.x) * SX, CENTER.y + (oz - OLD_CENTER.y) * SZ)

# Pontos da passarela curva no mundo (re-ancorados ao lote real 56×42 m em 37.6, 567.0)
var PASSARELA_CTRL := [
	Vector3(_tw(-272.0, 90.2).x, 5.65, _tw(-272.0, 90.2).y),
	Vector3(_tw(-271.8, 98.5).x, 6.05, _tw(-271.8, 98.5).y),
	Vector3(_tw(-270.4, 108.2).x, 6.45, _tw(-270.4, 108.2).y),
	Vector3(_tw(-266.8, 117.2).x, 6.60, _tw(-266.8, 117.2).y),
	Vector3(_tw(-258.2, 121.4).x, 6.55, _tw(-258.2, 121.4).y),
	Vector3(_tw(-247.4, 121.4).x, 6.12, _tw(-247.4, 121.4).y),
	Vector3(_tw(-237.0, 121.6).x, 5.90, _tw(-237.0, 121.6).y),
	Vector3(_tw(-229.4, 121.8).x, 5.65, _tw(-229.4, 121.8).y),
]

var tour: Node3D
var _buses: Array[Dictionary] = []
var _crowd_groups: Array[Dictionary] = []
var _clock := 0.0
var _crowd_active := false

func _init(of: Node3D = null) -> void:
	tour = of
	name = "TerminalBandeiraLive"
	if not tour:
		return
	_build_street_accesses()
	_spawn_buses()
	_spawn_crowd()

# --- 1. Pátio de manobra local no bloco real blk[55] --------------------------
func _bus_surface_y(x: float, z: float) -> float:
	var lift := 0.04
	if x >= CENTER.x - 28.5 and x <= CENTER.x + 28.5 and z >= CENTER.y - 21.5 and z <= CENTER.y + 21.5:
		lift = 0.14
	return _ground_y(x, z) + lift

func _build_street_accesses() -> void:
	# Pátio interno asfaltado de manobra dos ônibus dentro da área livre do Terminal (blk[55]),
	# evitando sobrepor ruas distantes do mapa real.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := CENTER.x - 35.0
	var x1 := CENTER.x + 35.0
	var z0 := CENTER.y - 28.0
	var z1 := CENTER.y + 27.0
	# Faixas de retorno oeste e leste
	_ground_strip(st, x0, CENTER.x - 27.5, z0 + 3.0, z1 - 3.0, 2, 10, 0.04, ASPHALT)
	_ground_strip(st, CENTER.x + 27.5, x1, z0 + 3.0, z1 - 3.0, 2, 10, 0.04, ASPHALT)
	# Retorno norte (atrás da plataforma A)
	_ground_strip(st, x0, x1, z0, CENTER.y - 20.5, 10, 2, 0.04, ASPHALT)
	# Calçada de contorno sul
	_ground_strip(st, CENTER.x - 26.0, CENTER.x + 26.0, CENTER.y + 21.0, z1, 8, 2, 0.06, CURB_CONC)

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.88
	var mi := MeshInstance3D.new()
	mi.name = "AccessDriveways"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _ground_y(x: float, z: float) -> float:
	return Relief.height(x, z)

func _ground_strip_fn(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, nx: int, nz: int, lift_fn: Callable, bias: float, col: Color) -> void:
	for ix in nx:
		var xa := lerpf(x0, x1, float(ix) / nx)
		var xb := lerpf(x0, x1, float(ix + 1) / nx)
		for iz in nz:
			var za := lerpf(z0, z1, float(iz) / nz)
			var zb := lerpf(z0, z1, float(iz + 1) / nz)
			_ground_quad_fn(st, xa, xb, za, zb, lift_fn, bias, col)

func _ground_quad_fn(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, lift_fn: Callable, bias: float, col: Color) -> void:
	var a := Vector3(x0, _ground_y(x0, z0) + float(lift_fn.call(x0, z0)) + bias, z0)
	var b := Vector3(x1, _ground_y(x1, z0) + float(lift_fn.call(x1, z0)) + bias, z0)
	var c := Vector3(x1, _ground_y(x1, z1) + float(lift_fn.call(x1, z1)) + bias, z1)
	var d := Vector3(x0, _ground_y(x0, z1) + float(lift_fn.call(x0, z1)) + bias, z1)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(a)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(b)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(c)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(a)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(c)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(d)

func _arrow_x_fn(st: SurfaceTool, cx: float, cz: float, dir_x: float, lift_fn: Callable, bias: float) -> void:
	var x0 := minf(cx - dir_x * 1.0, cx + dir_x * 0.25)
	var x1 := maxf(cx - dir_x * 1.0, cx + dir_x * 0.25)
	_ground_quad_fn(st, x0, x1, cz - 0.16, cz + 0.16, lift_fn, bias, WHITE)
	var tx := cx + dir_x * 1.15
	var bx := cx + dir_x * 0.15
	var tip := Vector3(tx, _ground_y(tx, cz) + float(lift_fn.call(tx, cz)) + bias, cz)
	var p1 := Vector3(bx, _ground_y(bx, cz - 0.46) + float(lift_fn.call(bx, cz - 0.46)) + bias, cz - 0.46)
	var p2 := Vector3(bx, _ground_y(bx, cz + 0.46) + float(lift_fn.call(bx, cz + 0.46)) + bias, cz + 0.46)
	if dir_x > 0.0:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)
	else:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)

func _arrow_z_fn(st: SurfaceTool, cx: float, cz: float, dir_z: float, lift_fn: Callable, bias: float) -> void:
	var z0 := minf(cz - dir_z * 1.0, cz + dir_z * 0.25)
	var z1 := maxf(cz - dir_z * 1.0, cz + dir_z * 0.25)
	_ground_quad_fn(st, cx - 0.16, cx + 0.16, z0, z1, lift_fn, bias, WHITE)
	var tz := cz + dir_z * 1.15
	var bz := cz + dir_z * 0.15
	var tip := Vector3(cx, _ground_y(cx, tz) + float(lift_fn.call(cx, tz)) + bias, tz)
	var p1 := Vector3(cx - 0.46, _ground_y(cx - 0.46, bz) + float(lift_fn.call(cx - 0.46, bz)) + bias, bz)
	var p2 := Vector3(cx + 0.46, _ground_y(cx + 0.46, bz) + float(lift_fn.call(cx + 0.46, bz)) + bias, bz)
	if dir_z > 0.0:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)
	else:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)

func _ground_strip(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, nx: int, nz: int, lift: float, col: Color) -> void:
	for ix in nx:
		var xa := lerpf(x0, x1, float(ix) / nx)
		var xb := lerpf(x0, x1, float(ix + 1) / nx)
		for iz in nz:
			var za := lerpf(z0, z1, float(iz) / nz)
			var zb := lerpf(z0, z1, float(iz + 1) / nz)
			_ground_quad(st, xa, xb, za, zb, lift, col)

func _ground_quad(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, lift: float, col: Color) -> void:
	var a := Vector3(x0, _ground_y(x0, z0) + lift, z0)
	var b := Vector3(x1, _ground_y(x1, z0) + lift, z0)
	var c := Vector3(x1, _ground_y(x1, z1) + lift, z1)
	var d := Vector3(x0, _ground_y(x0, z1) + lift, z1)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(a)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(b)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(c)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(a)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(c)
	st.set_color(col); st.set_normal(Vector3.UP); st.add_vertex(d)

func _arrow_x(st: SurfaceTool, cx: float, cz: float, dir_x: float, lift: float) -> void:
	var x0 := minf(cx - dir_x * 1.1, cx + dir_x * 0.25)
	var x1 := maxf(cx - dir_x * 1.1, cx + dir_x * 0.25)
	_ground_quad(st, x0, x1, cz - 0.16, cz + 0.16, lift, WHITE)
	var tip := Vector3(cx + dir_x * 1.2, _ground_y(cx + dir_x * 1.2, cz) + lift, cz)
	var p1 := Vector3(cx + dir_x * 0.15, _ground_y(cx + dir_x * 0.15, cz - 0.48) + lift, cz - 0.48)
	var p2 := Vector3(cx + dir_x * 0.15, _ground_y(cx + dir_x * 0.15, cz + 0.48) + lift, cz + 0.48)
	if dir_x > 0.0:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)
	else:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)

func _arrow_z(st: SurfaceTool, cx: float, cz: float, dir_z: float, lift: float) -> void:
	var z0 := minf(cz - dir_z * 1.1, cz + dir_z * 0.25)
	var z1 := maxf(cz - dir_z * 1.1, cz + dir_z * 0.25)
	_ground_quad(st, cx - 0.16, cx + 0.16, z0, z1, lift, WHITE)
	var tip := Vector3(cx, _ground_y(cx, cz + dir_z * 1.2) + lift, cz + dir_z * 1.2)
	var p1 := Vector3(cx - 0.48, _ground_y(cx - 0.48, cz + dir_z * 0.15) + lift, cz + dir_z * 0.15)
	var p2 := Vector3(cx + 0.48, _ground_y(cx + 0.48, cz + dir_z * 0.15) + lift, cz + dir_z * 0.15)
	if dir_z > 0.0:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)
	else:
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(tip)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p2)
		st.set_color(WHITE); st.set_normal(Vector3.UP); st.add_vertex(p1)

# --- 2. Ônibus reais existentes (bus_eletrico.glb via world/rig.gd) -----------
static func _catmull_2d(ctrl: Array, samples_per_seg := 10) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	for i in range(n - 1):
		var p0: Vector2 = ctrl[maxi(0, i - 1)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(n - 1, i + 2)]
		var steps := samples_per_seg if i < n - 2 else samples_per_seg + 1
		for k in steps:
			var t := float(k) / float(samples_per_seg)
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * (
				2.0 * p1
				+ (-p0 + p2) * t
				+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			))
	return out

static func _bake_route(ctrl: Array, stop_target: Vector2, stop_sec: float) -> Dictionary:
	var pts := _catmull_2d(ctrl, 12)
	var dists := PackedFloat32Array([0.0])
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
		dists.append(total)
	var stop_d := -1.0
	if stop_sec > 0.0:
		var best := INF
		for i in pts.size():
			var d := pts[i].distance_to(stop_target)
			if d < best:
				best = d
				stop_d = dists[i]
	return {pts = pts, dists = dists, total = total, stop_d = stop_d, stop_sec = stop_sec}

static func _sample_route(route: Dictionary, s: float) -> Dictionary:
	var pts: PackedVector2Array = route.pts
	var dists: PackedFloat32Array = route.dists
	var total: float = route.total
	var d := clampf(s, 0.0, total)
	var lo := 0
	var hi := dists.size() - 2
	while lo < hi:
		var mid := (lo + hi) >> 1
		if dists[mid + 1] < d:
			lo = mid + 1
		else:
			hi = mid
	var seg_len := maxf(dists[lo + 1] - dists[lo], 1e-4)
	var t := (d - dists[lo]) / seg_len
	var pos := pts[lo].lerp(pts[lo + 1], t)
	var dir := (pts[lo + 1] - pts[lo]).normalized()
	return {pos = pos, dir = dir}

func _spawn_buses() -> void:
	# Rotas internas contínuas dentro da área livre do Terminal Bandeira (blk[55]),
	# alinhadas às 3 vias do modelo real 56×42 m em (37.6, 567.0).
	var loop_n := _tw(-250.0, 82.0).y
	var west_x := CENTER.x - 31.0
	var east_x := CENTER.x + 31.0
	var z1s := _tw(-250.0, 91.9).y
	var z1p := _tw(-250.0, 95.5).y
	var z2s := _tw(-250.0, 101.7).y
	var z2p := _tw(-250.0, 105.3).y
	var z3s := _tw(-250.0, 111.5).y
	var z3p := _tw(-250.0, 115.1).y

	var r1_stop := _bake_route([
		Vector2(west_x, loop_n), Vector2(west_x, z1s),
		Vector2(CENTER.x - 12.0, z1s), Vector2(CENTER.x, z1s), Vector2(CENTER.x + 16.0, z1s),
		Vector2(east_x, z1s), Vector2(east_x, loop_n), Vector2(CENTER.x, loop_n), Vector2(west_x, loop_n),
	], Vector2(CENTER.x, z1s), 6.5)
	var r1_pass := _bake_route([
		Vector2(west_x, loop_n), Vector2(west_x, z1p),
		Vector2(CENTER.x - 10.0, z1p), Vector2(CENTER.x + 12.0, z1p),
		Vector2(east_x, z1p), Vector2(east_x, loop_n), Vector2(CENTER.x, loop_n), Vector2(west_x, loop_n),
	], Vector2.ZERO, 0.0)

	var r2_stop := _bake_route([
		Vector2(east_x, loop_n), Vector2(east_x, z2s),
		Vector2(CENTER.x + 14.0, z2s), Vector2(CENTER.x, z2s), Vector2(CENTER.x - 14.0, z2s),
		Vector2(west_x, z2s), Vector2(west_x, loop_n), Vector2(CENTER.x, loop_n), Vector2(east_x, loop_n),
	], Vector2(CENTER.x, z2s), 7.0)
	var r2_pass := _bake_route([
		Vector2(east_x, loop_n), Vector2(east_x, z2p),
		Vector2(CENTER.x + 10.0, z2p), Vector2(CENTER.x - 12.0, z2p),
		Vector2(west_x, z2p), Vector2(west_x, loop_n), Vector2(CENTER.x, loop_n), Vector2(east_x, loop_n),
	], Vector2.ZERO, 0.0)

	var r3_stop := _bake_route([
		Vector2(west_x, loop_n), Vector2(west_x, z3s),
		Vector2(CENTER.x - 12.0, z3s), Vector2(CENTER.x, z3s), Vector2(CENTER.x + 16.0, z3s),
		Vector2(east_x, z3s), Vector2(east_x, loop_n), Vector2(CENTER.x, loop_n), Vector2(west_x, loop_n),
	], Vector2(CENTER.x, z3s), 6.0)
	var r3_pass := _bake_route([
		Vector2(east_x, loop_n), Vector2(east_x, z3p),
		Vector2(CENTER.x + 10.0, z3p), Vector2(CENTER.x - 12.0, z3p),
		Vector2(west_x, z3p), Vector2(west_x, loop_n), Vector2(CENTER.x, loop_n), Vector2(east_x, loop_n),
	], Vector2.ZERO, 0.0)

	var specs := [
		# [route, start_frac, speed, body_color, accent_color, lane_id]
		[r1_stop, 0.44, 6.2, Color("c8372d"), Color("f0f2f4"), 1], # Vermelho SP (parado na Plat. A)
		[r1_stop, 0.04, 6.0, Color("56d616"), Color("f0f2f4"), 1], # Verde Elétrico (entrando)
		[r1_pass, 0.42, 7.6, Color("1f6fb2"), Color("f0f2f4"), 2], # Azul SP (ultrapassando na Via 1)
		[r2_stop, 0.48, 6.0, Color("2f8f4e"), Color("f0f2f4"), 3], # Verde SP (parado na Plat. B)
		[r2_stop, 0.06, 6.3, Color("c8372d"), Color("f0f2f4"), 3], # Vermelho SP (chegando da Rua São Francisco)
		[r2_pass, 0.55, 7.5, Color("56d616"), Color("f0f2f4"), 4], # Verde Elétrico (passagem Via 2)
		[r3_stop, 0.46, 6.1, Color("e39e1d"), Color("f0f2f4"), 5], # Âmbar SP (parado na Plat. C)
		[r3_pass, 0.30, 7.4, Color("7b848e"), Color("f0f2f4"), 6], # Prata SP (passagem Via 3)
	]

	var shape := BoxShape3D.new()
	shape.size = Vector3(2.85, 3.2, 12.6)

	for i in specs.size():
		var sp: Array = specs[i]
		var route: Dictionary = sp[0]
		var body := AnimatableBody3D.new()
		body.name = "TerminalBus_%d" % i
		body.collision_layer = 1
		body.collision_mask = 0
		body.sync_to_physics = false
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(0.0, 1.65, 0.0)
		body.add_child(col)

		var rig := Rig.new("bus_eletrico")
		rig.paint(sp[3], sp[4])
		body.add_child(rig)
		add_child(body)

		var s0: float = route.total * float(sp[1])
		var entry := {
			body = body,
			rig = rig,
			route = route,
			s = s0,
			cruise = float(sp[2]),
			speed = float(sp[2]),
			wait = 0.0,
			stopped_once = (s0 > route.stop_d + 2.0) if route.stop_d >= 0.0 else true,
			lane_id = int(sp[5]),
			pos = Vector2.ZERO,
			dir = Vector2.RIGHT,
			braking = false,
			hazard = false,
		}
		_place_bus(entry)
		_buses.append(entry)

func _place_bus(b: Dictionary) -> void:
	var sample := _sample_route(b.route, b.s)
	var p2: Vector2 = sample.pos
	var d2: Vector2 = sample.dir
	var y := _bus_surface_y(p2.x, p2.y)
	var fwd := Vector3(d2.x, 0.0, d2.y).normalized()
	var back_y := _bus_surface_y(p2.x - d2.x * 3.5, p2.y - d2.y * 3.5)
	var front_y := _bus_surface_y(p2.x + d2.x * 3.5, p2.y + d2.y * 3.5)
	var pitch := atan2(front_y - back_y, 7.0)
	# Em rig.gd / bus_eletrico.glb, a frente aponta para -Z.
	var right_axis := fwd.cross(Vector3.UP).normalized()
	var basis := Basis.looking_at(fwd, Vector3.UP).rotated(right_axis, pitch)
	(b.body as Node3D).global_transform = Transform3D(basis, Vector3(p2.x, y, p2.y))
	b.pos = p2
	b.dir = d2

func _step_buses(dt: float) -> void:
	var player_pos := Vector2.INF
	if tour and "car" in tour and is_instance_valid(tour.car):
		var cp: Vector3 = tour.car.global_position
		player_pos = Vector2(cp.x, cp.z)

	for b: Dictionary in _buses:
		var route: Dictionary = b.route
		var want_speed: float = b.cruise
		var braking := false
		var hazard := false

		if b.wait > 0.0:
			b.wait = maxf(0.0, b.wait - dt)
			want_speed = 0.0
			braking = true
			hazard = true
		elif route.stop_d >= 0.0 and not b.stopped_once:
			var remain: float = route.stop_d - b.s
			if remain <= 0.15 and remain > -4.0:
				b.wait = route.stop_sec
				b.stopped_once = true
				want_speed = 0.0
				braking = true
				hazard = true
			elif remain > 0.0 and remain < 16.0:
				want_speed = maxf(1.2, b.cruise * (remain / 16.0))
				braking = true

		# Freia educadamente para o carro do jogador se ele entrar na frente
		if player_pos != Vector2.INF:
			var rel: Vector2 = player_pos - b.pos
			var ahead: float = rel.dot(b.dir)
			var lateral: float = absf(rel.cross(b.dir))
			if ahead > 3.0 and ahead < PLAYER_STOP_DIST and lateral < 2.2:
				want_speed = 0.0
				braking = true

		# Mantém distância segura do ônibus à frente na mesma faixa
		for other: Dictionary in _buses:
			if other == b or other.lane_id != b.lane_id:
				continue
			var ds: float = other.s - b.s
			if ds > 0.0 and ds < BUS_STOP_GAP:
				want_speed = 0.0
				braking = true

		b.speed = move_toward(b.speed, want_speed, (6.0 if want_speed < b.speed else 3.8) * dt)
		b.s += b.speed * dt
		if b.s >= route.total:
			b.s = 0.0
			b.stopped_once = route.stop_d < 0.0
			b.wait = 0.0
			b.speed = b.cruise * 0.7

		_place_bus(b)
		if b.braking != braking or b.hazard != hazard:
			b.braking = braking
			b.hazard = hazard
			(b.rig as Rig).lights(braking, hazard)

# --- 3. Passageiros reais (world/crowd/cast.res + living.gdshader) ------------
func _spawn_crowd() -> void:
	var types := Cast.library()
	if Cast.material.get_shader_parameter("pages") == null:
		Cast.material.set_shader_parameter("pages", Profile.open().fit_pages(load("res://world/crowd/pages.png")))
	var human_ids := [0, 1, 2, 3, 5, 6, 7, 8, 9, 13, 14, 15, 16, 17, 18]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261231

	var people := []
	# 1) Passageiros esperando e conversando nas 4 plataformas (A, B, C, D)
	var plat_zs := [_tw(-250.0, 88.8).y, _tw(-250.0, 98.6).y, _tw(-250.0, 108.4).y, _tw(-250.0, 118.1).y]
	for pi in plat_zs.size():
		var pz: float = plat_zs[pi]
		for k in 9:
			var px := _tw(-263.5 + k * 3.6, 105.0).x + rng.randf_range(-0.6, 0.6)
			if absf(px - (CENTER.x + (-12.6 + roundf((px - CENTER.x + 12.6) / (7.6 * SX)) * 7.6 * SX))) < 0.65:
				px += 1.0 # longe dos pilares
			var tid: int = human_ids[rng.randi() % human_ids.size()]
			var tinfo: Dictionary = types[tid]
			var clip_choices := ["wait", "idle", "talk", "phone", "text"]
			var clip_name: String = clip_choices[rng.randi() % clip_choices.size()]
			if not tinfo.clips.has(clip_name):
				clip_name = "wait" if tinfo.clips.has("wait") else "idle"
			people.append({
				type = tid,
				look = Cast.dressed(tinfo.name, int(tinfo.look), int(tinfo.look) + rng.randi() % maxi(1, int(tinfo.looks)), people.size()),
				pos = Vector3(px, _ground_y(px, pz) + 0.28, pz + rng.randf_range(-0.50, 0.50)),
				yaw = (0.0 if pi < 3 else PI) + rng.randf_range(-0.45, 0.45),
				clip = tinfo.clips[clip_name],
				phase = rng.randf() * 10.0,
				walk_pts = null,
				walk_s = 0.0,
				walk_spd = 0.0,
			})

	# 2) Passageiros sentados nos bancos das plataformas
	var bench_xs := [_tw(-258.8, 105.0).x, _tw(-251.2, 105.0).x, _tw(-243.6, 105.0).x]
	for pi in 3:
		var pz: float = plat_zs[pi]
		for bx: float in bench_xs:
			var tid: int = human_ids[rng.randi() % human_ids.size()]
			var tinfo: Dictionary = types[tid]
			if not tinfo.clips.has("sit"):
				continue
			people.append({
				type = tid,
				look = Cast.dressed(tinfo.name, int(tinfo.look), int(tinfo.look) + rng.randi() % maxi(1, int(tinfo.looks)), people.size()),
				pos = Vector3(bx + rng.randf_range(-0.35, 0.35), _ground_y(bx, pz) + 0.28, pz + 0.34),
				yaw = 0.0,
				clip = tinfo.clips["sit"],
				phase = rng.randf() * 6.0,
				walk_pts = null,
				walk_s = 0.0,
				walk_spd = 0.0,
			})

	# 3) Pedestres caminhando na passarela curva elevada!
	var pass_pts := PackedVector3Array()
	for i in range(PASSARELA_CTRL.size() - 1):
		var p0: Vector3 = PASSARELA_CTRL[maxi(0, i - 1)]
		var p1: Vector3 = PASSARELA_CTRL[i]
		var p2: Vector3 = PASSARELA_CTRL[i + 1]
		var p3: Vector3 = PASSARELA_CTRL[mini(PASSARELA_CTRL.size() - 1, i + 2)]
		for k in 6:
			var t := float(k) / 6.0
			var t2 := t * t
			var t3 := t2 * t
			pass_pts.append(0.5 * (
				2.0 * p1 + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			))
	pass_pts.append(PASSARELA_CTRL[-1])
	var pass_len := 0.0
	for i in range(1, pass_pts.size()):
		pass_len += pass_pts[i].distance_to(pass_pts[i - 1])
	for k in 10:
		var tid: int = human_ids[rng.randi() % human_ids.size()]
		var tinfo: Dictionary = types[tid]
		if not tinfo.clips.has("walk"):
			continue
		people.append({
			type = tid,
			look = Cast.dressed(tinfo.name, int(tinfo.look), int(tinfo.look) + rng.randi() % maxi(1, int(tinfo.looks)), people.size()),
			pos = Vector3.ZERO,
			yaw = 0.0,
			clip = tinfo.clips["walk"],
			phase = rng.randf() * 5.0,
			walk_pts = pass_pts,
			walk_len = pass_len,
			walk_s = rng.randf() * pass_len,
			walk_spd = (1.15 + rng.randf() * 0.45) * (1.0 if k % 2 == 0 else -1.0),
			walk_lat = rng.randf_range(-0.45, 0.45),
		})

	# Agrupa por tipo para 1 MultiMesh compacto por personagem (reaproveita material e atlas do jogo)
	var by_type := {}
	for p: Dictionary in people:
		by_type.get_or_add(p.type, []).append(p)
	for tid: int in by_type:
		var list: Array = by_type[tid]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = types[tid].meshes[1] # LOD médio leve para celular
		mm.instance_count = list.size()
		mm.visible_instance_count = list.size()
		mm.custom_aabb = AABB(Vector3(CENTER.x - 38.0, -12.0, CENTER.y - 32.0), Vector3(76.0, 38.0, 64.0))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = Cast.material
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		var buf := PackedFloat32Array()
		buf.resize(list.size() * 16)
		_crowd_groups.append({mm = mm, node = mmi, list = list, buf = buf})

func _sample_passarela(pts: PackedVector3Array, total: float, s: float) -> Dictionary:
	var target := clampf(s, 0.0, total)
	var acc := 0.0
	for i in range(pts.size() - 1):
		var seg := pts[i].distance_to(pts[i + 1])
		if acc + seg >= target or i == pts.size() - 2:
			var t := (target - acc) / maxf(seg, 1e-4)
			var p := pts[i].lerp(pts[i + 1], t)
			var d := (pts[i + 1] - pts[i]).normalized()
			return {pos = p, dir = d}
		acc += seg
	return {pos = pts[0], dir = Vector3.RIGHT}

func _step_crowd(dt: float) -> void:
	for grp: Dictionary in _crowd_groups:
		var list: Array = grp.list
		var buf: PackedFloat32Array = grp.buf
		for idx in list.size():
			var p: Dictionary = list[idx]
			var at: Vector3
			var yaw: float = p.yaw
			if p.walk_pts != null:
				p.walk_s = fposmod(float(p.walk_s) + float(p.walk_spd) * dt, float(p.walk_len))
				var sp := _sample_passarela(p.walk_pts, float(p.walk_len), float(p.walk_s))
				var d: Vector3 = sp.dir * signf(float(p.walk_spd))
				var lat := Vector3(-d.z, 0.0, d.x) * (0.25 + absf(float(p.walk_lat))) # sempre pela direita
				var raw: Vector3 = sp.pos + lat
				at = Vector3(raw.x, _ground_y(raw.x, raw.z) + 0.15 + raw.y, raw.z)
				yaw = atan2(d.x, d.z)
			else:
				at = p.pos
			var cl: Array = p.clip
			var first: float = float(cl[0])
			var frames: float = maxf(1.0, float(cl[1]))
			var rate: float = float(cl[2])
			var frame := first + fposmod((_clock + float(p.phase)) * rate, frames)
			var s := sin(yaw)
			var c := cos(yaw)
			var o := idx * 16
			buf[o] = c; buf[o + 1] = 0.0; buf[o + 2] = s; buf[o + 3] = at.x
			buf[o + 4] = 0.0; buf[o + 5] = 1.0; buf[o + 6] = 0.0; buf[o + 7] = at.y
			buf[o + 8] = -s; buf[o + 9] = 0.0; buf[o + 10] = c; buf[o + 11] = at.z
			buf[o + 12] = frame; buf[o + 13] = frame; buf[o + 14] = 0.0; buf[o + 15] = float(p.look)
		(grp.mm as MultiMesh).buffer = buf

func _process(dt: float) -> void:
	if not tour:
		return
	var focus := Vector2.INF
	var cam := get_viewport().get_camera_3d()
	if cam:
		focus = Vector2(cam.global_position.x, cam.global_position.z)
	elif "car" in tour and is_instance_valid(tour.car):
		focus = Vector2(tour.car.global_position.x, tour.car.global_position.z)
	var dist := focus.distance_to(CENTER) if focus != Vector2.INF else 0.0

	_clock += dt
	var buses_on := dist <= BUS_ACTIVE_RANGE
	for b: Dictionary in _buses:
		if (b.body as Node3D).visible != buses_on:
			(b.body as Node3D).visible = buses_on
	if buses_on:
		_step_buses(dt)

	var crowd_on := dist <= CROWD_ACTIVE_RANGE
	if crowd_on != _crowd_active:
		_crowd_active = crowd_on
		for grp: Dictionary in _crowd_groups:
			(grp.node as Node3D).visible = crowd_on
	if crowd_on:
		_step_crowd(dt)
