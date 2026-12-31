extends RefCounted
## Single source of truth for the Praça da República "Feira Livre" (4 rows of fruit
## stalls and food carts) and the 8 isolated single stalls across São Paulo.

const Relief = preload("../city_relief.gd")

const MARKET_CENTER := Vector2(-635.0, 45.0)
# Inner footprint kept clear of random scenery/flora trees so the park frames the feira.
const MARKET_CLEAR := Rect2(-663.0, 27.0, 56.0, 36.0)
# Cobblestone market ground pad centered on the fair.
const PAD_RECT := Rect2(-661.0, 29.0, 52.0, 32.0)
# [z, yaw] of each row: two aisles to drive through, at z = 37 and z = 53.
const ROWS := [[32.5, 0.0], [41.5, PI], [48.5, 0.0], [57.5, PI]]
# Along a row, fruit stalls and food carts take turns.
const SLOTS := 11
const SLOT_X := -657.0
const SLOT_STEP := 4.4

const KIND_BANANA := "banana_stall"
const KIND_ORANGE := "orange_tent"
const KIND_APPLE := "apple_stall"
const KIND_WATERMELON := "watermelon_stall"
const KIND_TROPICAL := "tropical_cart"
const KIND_BERRIES := "berries_stall"
const KIND_KIOSK := "market_kiosk"
const KIND_MIXED := "mixed_canopy"

const ALL_KINDS := [
	KIND_BANANA,
	KIND_ORANGE,
	KIND_APPLE,
	KIND_WATERMELON,
	KIND_TROPICAL,
	KIND_BERRIES,
	KIND_KIOSK,
	KIND_MIXED,
]

static func market_stalls() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var vendors := ["uncle", "cook", "clerk", "grandma", "student", "grandpa", "tourist"]
	for r in ROWS.size():
		for i in range(0, SLOTS, 2):
			var n := out.size()
			var x := SLOT_X + float(i) * SLOT_STEP
			var z: float = ROWS[r][0]
			out.append({
				"id": "feira_%d_%d" % [r, i / 2],
				"kind": ALL_KINDS[(n + r) % ALL_KINDS.size()],
				"pos": Vector3(x, Relief.terrain(x, z), z),
				"yaw": float(ROWS[r][1]),
				"zone": "feira",
				"vendor": vendors[n % vendors.size()],
			})
	return out

# The açaí (0) and hot dog (1) carts between the stalls: [kind, position, yaw].
static func market_carts() -> Array:
	var out := []
	for r in ROWS.size():
		for i in range(1, SLOTS, 2):
			var x := SLOT_X + float(i) * SLOT_STEP
			var z: float = ROWS[r][0]
			out.append([(r + i / 2) % 2, Vector3(x, Relief.terrain(x, z), z), float(ROWS[r][1])])
	return out

# One isolated stall of each type at iconic, open, drivable São Paulo locations.
static func isolated_stalls() -> Array[Dictionary]:
	var specs := [
		["iso_se", KIND_BANANA, Vector2(-13.5, -24.0), 1.35, "uncle", "Praça da Sé"],
		["iso_paulista", KIND_ORANGE, Vector2(-372.0, 671.5), 0.0, "clerk", "MASP / Paulista"],
		["iso_anhangabau", KIND_APPLE, Vector2(-280.0, -32.0), -1.45, "grandma", "Vale do Anhangabaú"],
		["iso_ibirapuera", KIND_WATERMELON, Vector2(566.0, 244.0), 0.35, "cook", "Parque Ibirapuera"],
		["iso_luz", KIND_TROPICAL, Vector2(-615.0, -538.0), 0.0, "tourist", "Estação da Luz"],
		["iso_dom_orione", KIND_BERRIES, Vector2(-150.0, 540.0), 0.0, "student", "Praça Dom Orione"],
		["iso_roosevelt", KIND_KIOSK, Vector2(-606.0, 366.0), 0.0, "grandpa", "Praça Roosevelt"],
		["iso_largo_sf", KIND_MIXED, Vector2(-176.0, 108.0), 0.0, "director", "Largo São Francisco"],
	]
	var out: Array[Dictionary] = []
	for s: Array in specs:
		var p2: Vector2 = s[2]
		var y := Relief.terrain(p2.x, p2.y)
		out.append({
			"id": s[0],
			"kind": s[1],
			"pos": Vector3(p2.x, y, p2.y),
			"yaw": float(s[3]),
			"zone": "isolated",
			"vendor": s[4],
			"label": s[5],
		})
	return out

static func all_stalls() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append_array(market_stalls())
	out.append_array(isolated_stalls())
	return out

static func market_y() -> float:
	return Relief.terrain(MARKET_CENTER.x, MARKET_CENTER.y)

# Keeps procedural park trees/bushes from clipping through stalls.
static func clears_any(at: Vector2) -> bool:
	if MARKET_CLEAR.has_point(at):
		return true
	for s: Dictionary in isolated_stalls():
		var sp: Vector3 = s.pos
		if at.distance_squared_to(Vector2(sp.x, sp.z)) < 4.0 * 4.0:
			return true
	return false
