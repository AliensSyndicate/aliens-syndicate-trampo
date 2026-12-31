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
const FleetCatalog = preload("../fleet_catalog.gd")
const Cast = preload("../crowd/cast.gd")

const CENTER := Vector2(-250.0, 105.0)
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

# Pontos da passarela curva no mundo (mesmo eixo de art/marcos/src/bandeira.py)
const PASSARELA_CTRL := [
	Vector3(-272.0, 5.65, 90.2),
	Vector3(-271.8, 6.05, 98.5),
	Vector3(-270.4, 6.45, 108.2),
	Vector3(-266.8, 6.60, 117.2),
	Vector3(-258.2, 6.55, 121.4),
	Vector3(-247.4, 6.12, 121.4),
	Vector3(-237.0, 5.90, 121.6),
	Vector3(-229.4, 5.65, 121.8),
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

# --- 1. Acessos das ruas para o terminal (entradas e saídas) ------------------
func _build_street_accesses() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 3 acessos leste ligando as Vias 1, 2 e 3 diretamente à Rua São Francisco
	var east_specs := [
		[90.1, 97.3, -220.4, -215.4, 1],    # Via 1 (saída leste -> Rua São Francisco)
		[99.9, 107.1, -219.1, -214.1, -1],  # Via 2 (entrada oeste <- Rua São Francisco)
		[109.7, 116.9, -217.9, -212.9, 1],  # Via 3 (saída leste -> Rua São Francisco)
	]
	for spec: Array in east_specs:
		var z0: float = spec[0]
		var z1: float = spec[1]
		var x_kerb: float = spec[2]
		var x_mid: float = spec[3]
		var dir_x: float = spec[4]
		var x0 := -226.4
		var x1 := x_mid + 0.6
		var zm := (z0 + z1) * 0.5
		_ground_strip(st, x0, x1, z0, z1, 6, 3, 0.035, ASPHALT)
		# Guias amarelas/pretas nos cantos do acesso
		for sgn: float in [-1.0, 1.0]:
			var ze := z0 if sgn < 0.0 else z1
			for k in 4:
				var xa := lerpf(x0, x_kerb, float(k) / 4.0)
				var xb := lerpf(x0, x_kerb, float(k + 1) / 4.0)
				_ground_quad(st, xa, xb, ze - 0.14, ze + 0.14, 0.075, YELLOW if k % 2 == 0 else BLACK)
		# Linha tracejada branca dividindo as duas faixas até a rua
		for k in 2:
			var xa := x0 + 0.8 + k * 3.8
			_ground_quad(st, xa, minf(xa + 2.1, x_kerb), zm - 0.08, zm + 0.08, 0.052, WHITE)
		# Seta direcional em cada faixa
		_arrow_x(st, (x0 + x_kerb) * 0.5 + 0.4, (z0 + zm) * 0.5, dir_x, 0.055)
		_arrow_x(st, (x0 + x_kerb) * 0.5 + 0.4, (zm + z1) * 0.5, dir_x, 0.055)
		# Faixa de pedestres atravessando a boca do acesso na calçada
		var xz := -224.8
		var nz := 6
		for k in nz:
			var zza := lerpf(z0 + 0.35, z1 - 0.35, float(k) / nz)
			var zzb := zza + 0.46
			_ground_quad(st, xz, xz + 1.85, zza, zzb, 0.054, WHITE)

	# 2 acessos sul ligando o terminal diretamente à Av. Vinte e Três de Maio
	var south_specs := [
		[-273.6, -264.6, 123.6, 134.5, -1], # Acesso SW (entrada/saída oeste <-> Av. 23 de Maio)
		[-237.6, -228.6, 123.6, 137.5,  1], # Acesso SE (saída/entrada leste <-> Av. 23 de Maio)
	]
	for spec: Array in south_specs:
		var x0: float = spec[0]
		var x1: float = spec[1]
		var z0: float = spec[2]
		var z1: float = spec[3]
		var dir_z: float = spec[4]
		var xm := (x0 + x1) * 0.5
		_ground_strip(st, x0, x1, z0, z1, 4, 6, 0.035, ASPHALT)
		# Guias laterais amarelas/pretas
		for sgn: float in [-1.0, 1.0]:
			var xe := x0 if sgn < 0.0 else x1
			for k in 5:
				var za := lerpf(z0, z1 - 3.0, float(k) / 5.0)
				var zb := lerpf(z0, z1 - 3.0, float(k + 1) / 5.0)
				_ground_quad(st, xe - 0.14, xe + 0.14, za, zb, 0.075, YELLOW if k % 2 == 0 else BLACK)
		# Linha tracejada branca dividindo as duas faixas
		for k in 3:
			var za := z0 + 0.6 + k * 3.2
			_ground_quad(st, xm - 0.08, xm + 0.08, za, minf(za + 1.9, z1 - 2.0), 0.052, WHITE)
		# Setas direcionais (mão de entrada e mão de saída)
		_arrow_z(st, (x0 + xm) * 0.5, z0 + 4.4, dir_z, 0.055)
		_arrow_z(st, (xm + x1) * 0.5, z0 + 4.4, -dir_z, 0.055)
		# Faixa de pedestres na boca sul
		for k in 6:
			var xxa := lerpf(x0 + 0.45, x1 - 0.45, float(k) / 6.0)
			_ground_quad(st, xxa, xxa + 0.52, z0 + 1.0, z0 + 2.8, 0.054, WHITE)

	# Calçada de ligação contínua ao norte até a Praça da Bandeira (z = 81..86)
	_ground_strip(st, -269.0, -231.0, 81.2, 86.2, 6, 2, 0.032, CURB_CONC)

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
	# Rotas reais entrando e saindo da Av. 23 de Maio e da Rua São Francisco:
	# Via 1 (Leste): parada em z=91.9 (Plataforma A), passagem em z=95.5
	var r1_stop := _bake_route([
		Vector2(-296.0, 140.5), Vector2(-278.0, 139.0), Vector2(-270.0, 127.0),
		Vector2(-270.0, 108.0), Vector2(-269.0, 94.0), Vector2(-261.0, 91.9),
		Vector2(-250.0, 91.9), Vector2(-238.0, 91.9), Vector2(-224.0, 92.2),
		Vector2(-215.2, 90.0), Vector2(-216.8, 72.0), Vector2(-218.5, 50.0),
	], Vector2(-249.5, 91.9), 6.5)
	var r1_pass := _bake_route([
		Vector2(-296.0, 140.5), Vector2(-278.0, 139.0), Vector2(-270.0, 127.0),
		Vector2(-269.5, 109.0), Vector2(-268.2, 97.5), Vector2(-260.0, 95.5),
		Vector2(-248.0, 95.5), Vector2(-236.0, 95.5), Vector2(-224.0, 95.5),
		Vector2(-214.8, 94.0), Vector2(-213.0, 114.0), Vector2(-210.5, 138.0),
	], Vector2.ZERO, 0.0)

	# Via 2 (Oeste): parada em z=101.7 (Plataforma B), passagem em z=105.3
	var r2_stop := _bake_route([
		Vector2(-218.5, 52.0), Vector2(-216.6, 74.0), Vector2(-214.8, 96.0),
		Vector2(-218.0, 101.7), Vector2(-231.0, 101.7), Vector2(-249.0, 101.7),
		Vector2(-263.0, 101.7), Vector2(-270.2, 105.5), Vector2(-270.4, 122.0),
		Vector2(-269.0, 138.5), Vector2(-248.0, 142.8), Vector2(-222.0, 145.6),
	], Vector2(-249.0, 101.7), 7.0)
	var r2_pass := _bake_route([
		Vector2(-210.5, 138.0), Vector2(-212.5, 118.0), Vector2(-214.5, 106.0),
		Vector2(-224.0, 105.3), Vector2(-242.0, 105.3), Vector2(-260.0, 105.3),
		Vector2(-269.8, 108.5), Vector2(-270.0, 124.0), Vector2(-269.0, 138.5),
		Vector2(-248.0, 142.8), Vector2(-222.0, 145.6),
	], Vector2.ZERO, 0.0)

	# Via 3 (Leste): parada em z=111.5 (Plataforma C), passagem em z=115.1
	var r3_stop := _bake_route([
		Vector2(-296.0, 140.5), Vector2(-278.0, 139.0), Vector2(-270.0, 127.0),
		Vector2(-269.5, 114.5), Vector2(-261.0, 111.5), Vector2(-249.5, 111.5),
		Vector2(-236.0, 111.5), Vector2(-222.0, 111.5), Vector2(-213.4, 113.0),
		Vector2(-211.5, 132.0), Vector2(-209.2, 146.5),
	], Vector2(-249.5, 111.5), 6.0)
	var r3_pass := _bake_route([
		Vector2(-222.0, 145.6), Vector2(-232.0, 140.0), Vector2(-233.2, 124.0),
		Vector2(-233.0, 118.0), Vector2(-242.0, 115.1), Vector2(-258.0, 115.1),
		Vector2(-268.0, 117.0), Vector2(-269.5, 129.0), Vector2(-268.0, 140.0),
		Vector2(-244.0, 143.4), Vector2(-218.0, 146.0),
	], Vector2.ZERO, 0.0)

	var specs := [
		# [route, start_frac, speed, body_color, accent_color, lane_id]
		[r1_stop, 0.44, 6.2, Color("c8372d"), Color("f0f2f4"), 1], # Vermelho SP (já parado perto da Plat. A)
		[r1_stop, 0.04, 6.0, Color("56d616"), Color("f0f2f4"), 1], # Verde Elétrico (entrando)
		[r1_pass, 0.28, 7.6, Color("1f6fb2"), Color("f0f2f4"), 2], # Azul SP (ultrapassando na Via 1)
		[r2_stop, 0.48, 6.0, Color("2f8f4e"), Color("f0f2f4"), 3], # Verde SP (parado na Plat. B)
		[r2_stop, 0.06, 6.3, Color("c8372d"), Color("f0f2f4"), 3], # Vermelho SP (chegando da Rua São Francisco)
		[r2_pass, 0.55, 7.5, Color("56d616"), Color("f0f2f4"), 4], # Verde Elétrico (passagem Via 2)
		[r3_stop, 0.46, 6.1, Color("e39e1d"), Color("f0f2f4"), 5], # Âmbar SP (parado na Plat. C)
		[r3_pass, 0.22, 7.4, Color("7b848e"), Color("f0f2f4"), 6], # Prata SP (passagem Via 3)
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
	var y := _ground_y(p2.x, p2.y)
	var fwd := Vector3(d2.x, 0.0, d2.y).normalized()
	var back_y := _ground_y(p2.x - d2.x * 3.5, p2.y - d2.y * 3.5)
	var front_y := _ground_y(p2.x + d2.x * 3.5, p2.y + d2.y * 3.5)
	var pitch := atan2(front_y - back_y, 7.0)
	# Em rig.gd / bus_eletrico.glb, a frente aponta para -Z.
	var basis := Basis.looking_at(fwd, Vector3.UP).rotated(Vector3(fwd.z, 0.0, -fwd.x).normalized(), pitch)
	(b.body as Node3D).global_transform = Transform3D(basis, Vector3(p2.x, y + 0.03, p2.y))
	b.pos = p2
	b.dir = d2

func _step_buses(dt: float) -> void:
	var player_pos := Vector2.INF
	if tour and is_instance_valid(tour.car):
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
	var human_ids := [0, 1, 2, 3, 5, 6, 7, 8, 9, 13, 14, 15, 16, 17, 18]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261231

	var people := []
	# 1) Passageiros esperando e conversando nas 4 plataformas (A, B, C, D)
	var plat_zs := [88.8, 98.6, 108.4, 118.1]
	for pi in plat_zs.size():
		var pz: float = plat_zs[pi]
		for k in 9:
			var px := -263.5 + k * 3.6 + rng.randf_range(-0.6, 0.6)
			if absf(px - (-250.0 + (-12.6 + roundf((px + 250.0 + 12.6) / 7.6) * 7.6))) < 0.65:
				px += 1.0 # longe dos pilares
			var tid: int = human_ids[rng.randi() % human_ids.size()]
			var tinfo: Dictionary = types[tid]
			var clip_choices := ["wait", "idle", "talk", "phone", "text"]
			var clip_name: String = clip_choices[rng.randi() % clip_choices.size()]
			if not tinfo.clips.has(clip_name):
				clip_name = "wait" if tinfo.clips.has("wait") else "idle"
			people.append({
				type = tid,
				look = rng.randi() % maxi(1, int(tinfo.get("looks", 1))),
				pos = Vector3(px, _ground_y(px, pz) + 0.14, pz + rng.randf_range(-0.55, 0.55)),
				yaw = (0.0 if pi < 3 else PI) + rng.randf_range(-0.45, 0.45),
				clip = tinfo.clips[clip_name],
				phase = rng.randf() * 10.0,
				walk_pts = null,
				walk_s = 0.0,
				walk_spd = 0.0,
			})

	# 2) Passageiros sentados nos bancos das plataformas
	var bench_xs := [-258.8, -251.2, -243.6]
	for pi in 3:
		var pz: float = plat_zs[pi]
		for bx: float in bench_xs:
			var tid: int = human_ids[rng.randi() % human_ids.size()]
			var tinfo: Dictionary = types[tid]
			if not tinfo.clips.has("sit"):
				continue
			people.append({
				type = tid,
				look = rng.randi() % maxi(1, int(tinfo.get("looks", 1))),
				pos = Vector3(bx + rng.randf_range(-0.45, 0.45), _ground_y(bx, pz) + 0.14, pz + 0.25),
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
		var p0 := PASSARELA_CTRL[maxi(0, i - 1)]
		var p1 := PASSARELA_CTRL[i]
		var p2 := PASSARELA_CTRL[i + 1]
		var p3 := PASSARELA_CTRL[mini(PASSARELA_CTRL.size() - 1, i + 2)]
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
			look = rng.randi() % maxi(1, int(tinfo.get("looks", 1))),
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
		mm.custom_aabb = AABB(Vector3(-280, -10, 80), Vector3(65, 35, 55))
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
				var lat := Vector3(-sp.dir.z, 0.0, sp.dir.x) * float(p.walk_lat)
				var raw: Vector3 = sp.pos + lat
				at = Vector3(raw.x, _ground_y(raw.x, raw.z) + raw.y, raw.z)
				yaw = atan2(d.x, d.z)
			else:
				at = p.pos
			var cl: Dictionary = p.clip
			var rate: float = float(cl.get("rate", 12.0))
			var frames: float = maxf(1.0, float(cl.get("frames", 1)))
			var first: float = float(cl.get("first", 0))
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
	elif is_instance_valid(tour.car):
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
