extends RefCounted
const SPData = preload("sp_osm_data.gd")

# Relevo OFICIAL do Centro de São Paulo — interpolado da grade 15x15 do DEM/SRTM
# (Open-Meteo Elevation), normalizado em relação à Praça da Bandeira (745 m = 0 m).
# Escala vertical arcade (0.65x) para garantir inclinações jogáveis sem degraus:
#   - Várzea do Tamanduateí (720 m real) -> ~ -16 m
#   - Vale do Anhangabaú / Bandeira (745 m real) -> ~ 0 m
#   - Centro Histórico / Sé (768 m real) -> ~ +15 m
#   - Espigão da Avenida Paulista / MASP (814 m real) -> ~ +45 m
const HALF_PLAY := 944.0
const TUNNEL_DEPTH := 7.5
const BRIDGE_HEIGHT := 7.5
const SLAB := 0.85

static func terrain(x: float,z: float) -> float:
	var n: int = SPData.DEM_N
	var vals: Array = SPData.DEM_HEIGHTS
	var u := clampf((x / HALF_PLAY + 1.0) * 0.5, 0.0, 1.0) * float(n - 1)
	var v := clampf((z / HALF_PLAY + 1.0) * 0.5, 0.0, 1.0) * float(n - 1)
	var c0 := mini(n - 2, int(u))
	var r0 := mini(n - 2, int(v))
	var fx := u - float(c0)
	var fz := v - float(r0)
	var h00 := float(vals[r0 * n + c0])
	var h10 := float(vals[r0 * n + c0 + 1])
	var h01 := float(vals[(r0 + 1) * n + c0])
	var h11 := float(vals[(r0 + 1) * n + c0 + 1])
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)

static func point_level(x: float,z: float,level: int) -> float:
	var h := terrain(x,z)
	if level < 0:
		return h - TUNNEL_DEPTH
	if level > 0:
		return h + BRIDGE_HEIGHT
	return h
