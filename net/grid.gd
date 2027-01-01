extends RefCounted
# Grid de largada de toda partida: 10 carros enfileirados em formação 2×5
# escalonada (estilo F1) na pista sul da Avenida Paulista, em frente ao MASP
# e ao Parque Trianon — trecho 100% reto, plano (y ≈ 34,02 m) e com 24 m de largura.
const Relief = preload("../world/city_relief.gd")
const PLACES := 10
const COLS := 2
# Trecho reto e plano da Avenida Paulista: Rua Peixoto Gomide -> Rua Itapeva.
const SEG_A := Vector2(-230.5, 770.0912)
const SEG_B := Vector2(-57.90005, 772.7267)
# Distância ao longo do segmento para a pole position (lado leste do grid, rumo +X).
const POLE_DIST := 118.0
const ROW_STEP := 9.2
const STAGGER := 2.6
# Afastamentos laterais em relação ao eixo central (pista sul livre: +2,02 a +11,65 m).
const COL_OFF := [4.2, 9.0]

static func forward_2d() -> Vector2:
	return (SEG_B - SEG_A).normalized()

static func right_2d() -> Vector2:
	var f := forward_2d()
	return Vector2(-f.y, f.x)

static func forward() -> Vector3:
	var f := forward_2d()
	return Vector3(f.x, 0.0, f.y)

static func right() -> Vector3:
	var r := right_2d()
	return Vector3(r.x, 0.0, r.y)

static func lane_point(dist_along: float) -> Vector3:
	var f := forward_2d()
	var r := right_2d()
	var lat := (COL_OFF[0] + COL_OFF[1]) * 0.5
	var p := SEG_A + f * dist_along + r * lat
	return Vector3(p.x, Relief.terrain(p.x, p.y) + 0.05, p.y)

static func front_dist() -> float:
	return POLE_DIST

# Metres past the front row that every car drives straight before taking its own way.
const EXIT := 20.0
# The next intersection begins 46 m past pole. Keep enough space to change lane.
const CLEAR_AHEAD := 45.0
const RELEASE := 6.0

# Metres along the avenue, from SEG_A, of any point.
static func along(p: Vector3) -> float:
	return (Vector2(p.x,p.z)-SEG_A).dot(forward_2d())

# Metres to the side of the axis of the avenue (right is positive).
static func aside(p: Vector3) -> float:
	return (Vector2(p.x,p.z)-SEG_A).dot(right_2d())

# How far a car standing at p drives straight down the avenue at the start.
static func launch_length(p: Vector3) -> float:
	return maxf(10.0,front_dist()-along(p)+EXIT)

static func back_dist() -> float:
	return POLE_DIST - float((PLACES - 1) / COLS) * ROW_STEP - STAGGER

static func place(k: int) -> Transform3D:
	var idx := clampi(k, 0, PLACES - 1)
	var row := idx / COLS
	var col := idx % COLS
	var dist := POLE_DIST - float(row) * ROW_STEP - (STAGGER if col == 1 else 0.0)
	var f := forward_2d()
	var r := right_2d()
	var p := SEG_A + f * dist + r * float(COL_OFF[col])
	var at := Vector3(p.x, Relief.terrain(p.x, p.y) + 0.05, p.y)
	return Transform3D(Basis.looking_at(Vector3(f.x, 0.0, f.y), Vector3.UP), at)

# Who starts where: each number of the list is the place of that seat.
static func deal(random: RandomNumberGenerator) -> PackedInt32Array:
	var order := PackedInt32Array(range(PLACES))
	for i in range(PLACES-1,0,-1):
		var k := random.randi_range(0,i)
		var other := order[k]
		order[k] = order[i]
		order[i] = other
	return order
