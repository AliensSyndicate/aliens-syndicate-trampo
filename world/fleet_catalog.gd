class_name FleetCatalog
extends RefCounted
## Data-driven vehicle catalog, Brazilian livery presets, color palette, and
## on-demand async mesh cache for TRAMPO.
##
## Catalog size is independent of active NPC count (Traffic.VEHICLES). Meshes are
## loaded lazily with a bounded LRU cache so memory stays predictable on mobile.

const Body = preload("traffic_body.gd")
const VehicleMaterials = preload("materials/vehicle_materials.gd")

# Fictionalized Brazilian livery IDs (must match vehicle_master.gdshader)
enum Livery {
	PLAIN = 0,
	TAXI_SP = 1,
	SAMU = 2,
	PMSP = 3,
	BOMBEIROS = 4,
	ENTREGA = 5,
	ONIBUS_SP = 6,
	ESCOLAR = 7,
	SERVICOS = 8,
}

# Rich São Paulo color palette (neutrals, vibrant tones, darks, and pastels).
# All applied via per-instance shader parameters with ZERO mesh/texture duplication.
const PALETTE := [
	# Neutrals & metallics (realistic share)
	Color("f4f6f8"), # Branco
	Color("1c2026"), # Preto
	Color("6f7782"), # Cinza
	Color("bcc3cc"), # Prata
	Color("3d444e"), # Grafite
	Color("dcd2be"), # Bege
	Color("7a5338"), # Marrom
	# Vibrant urban colors
	Color("dc382c"), # Vermelho
	Color("2066c4"), # Azul Royal
	Color("29a3dc"), # Azul Celeste
	Color("228f4e"), # Verde Bandeira
	Color("1a9b8e"), # Verde Água
	Color("f2bc1b"), # Amarelo
	Color("ee6e1e"), # Laranja
	Color("7b44b5"), # Roxo
	Color("d8568f"), # Rosa
	# Darks & pastels
	Color("1e355e"), # Azul Marinho
	Color("2f5741"), # Verde Musgo
	Color("7f1e35"), # Vinho
	Color("8abde8"), # Azul Pastel
	Color("8fd1b5"), # Verde Menta
	Color("f2a08c"), # Salmão Pastel
	Color("bda3e0"), # Lilás Pastel
	Color("f2e2b6"), # Creme Pastel
]

# Weights matching PALETTE order (lively yet plausible SP street distribution)
const PALETTE_WEIGHTS := [
	10, 7, 7, 8, 6, 4, 3,
	7, 6, 4, 4, 4, 5, 4, 3, 2,
	4, 3, 3, 3, 3, 2, 2, 3,
]

# Special vehicle colors preserving real-world Brazilian visual identities
const LIVERY_COLORS := {
	Livery.TAXI_SP: [Color("f4f5f7"), Color("f2bc1b")],
	Livery.SAMU: [Color("f4f5f7"), Color("f4f5f7")],
	Livery.PMSP: [Color("d8dbe0"), Color("1e2126")],
	Livery.BOMBEIROS: [Color("d1261f"), Color("f2bc1b")],
	Livery.ENTREGA: [Color("f2be1a"), Color("1f5ca8")],
	Livery.ONIBUS_SP: [Color("c8372d"), Color("f0f2f4")],
	Livery.ESCOLAR: [Color("f2b818"), Color("1e2024")],
	Livery.SERVICOS: [Color("ee7318"), Color("f0f2f4")],
}

const BUS_MUNICIPAL_COLORS := [
	Color("c8372d"), # Vermelho SP
	Color("1f6fb2"), # Azul SP
	Color("2f8f4e"), # Verde SP
	Color("e39e1d"), # Amarelo/Laranja SP
	Color("7b848e"), # Cinza/Prata SP
]

# The paints of the motorbikes, and the jackets of who rides them.
const MOTO_COLORS := [Color("14161a"),Color("2a2d33"),Color("f4f6f8"),Color("bcc3cc"),Color("6f7782"),Color("3d444e"),
	Color("d3231f"),Color("8c1416"),Color("2066c4"),Color("16264f"),Color("2b6fd6"),Color("2a9a4a"),Color("17533a"),
	Color("f2c41b"),Color("ee6e1e"),Color("7b44b5"),Color("6d1a32")]
const JACKETS := [Color("23262e"),Color("2f4a73"),Color("8a2f2a"),Color("d9a21b"),Color("3d6b4f"),Color("cfd3d9"),
	Color("4a3b6b"),Color("e2632a")]

# Complete normalized catalog: 20 imported itch.io models, 4 procedural categories
# and the police car of the game.
# Imported resources live under res://art/fleet/<id>.res (gitignored local build output).
const ENTRIES := [
	# --- AWBMECREATIONS (reference visual style, single 512x512 palette -> normalized) ---
	{id="awbme_hatch", pack="awbme", kind=Body.Kind.CAR, role="hatch", weight=10, liveries=[Livery.PLAIN]},
	{id="awbme_classic", pack="awbme", kind=Body.Kind.CAR, role="classic", weight=5, liveries=[Livery.PLAIN]},
	{id="awbme_muscle", pack="awbme", kind=Body.Kind.CAR, role="muscle", weight=3, liveries=[Livery.PLAIN]},
	{id="awbme_sport", pack="awbme", kind=Body.Kind.CAR, role="sport", weight=2, liveries=[Livery.PLAIN]},
	{id="awbme_pickup", pack="awbme", kind=Body.Kind.CAR, role="pickup", weight=5, liveries=[Livery.PLAIN, Livery.SERVICOS]},
	{id="awbme_van", pack="awbme", kind=Body.Kind.VAN, role="van", weight=7, liveries=[Livery.PLAIN, Livery.SAMU, Livery.ENTREGA, Livery.ESCOLAR, Livery.SERVICOS]},
	# --- Modelled for TRAMPO: see police.gd ---
	{id="trampo_police", pack="procedural", kind=Body.Kind.CAR, role="police", weight=4, liveries=[Livery.PMSP]},
	# --- Cosmo Art Free (CC0 1.0) ---
	{id="cosmo_mobil", pack="cosmo", kind=Body.Kind.CAR, role="sedan", weight=10, liveries=[Livery.PLAIN]},
	{id="cosmo_rally", pack="cosmo", kind=Body.Kind.CAR, role="hatch", weight=9, liveries=[Livery.PLAIN]},
	{id="cosmo_coupe", pack="cosmo", kind=Body.Kind.CAR, role="coupe", weight=5, liveries=[Livery.PLAIN]},
	{id="cosmo_jeep", pack="cosmo", kind=Body.Kind.CAR, role="suv", weight=6, liveries=[Livery.PLAIN, Livery.SERVICOS]},
	{id="cosmo_kamaro", pack="cosmo", kind=Body.Kind.CAR, role="muscle", weight=3, liveries=[Livery.PLAIN]},
	{id="cosmo_italia", pack="cosmo", kind=Body.Kind.CAR, role="sport", weight=1, liveries=[Livery.PLAIN]},
	{id="cosmo_ghini", pack="cosmo", kind=Body.Kind.CAR, role="sport", weight=1, liveries=[Livery.PLAIN]},
	{id="cosmo_fenyr", pack="cosmo", kind=Body.Kind.CAR, role="sport", weight=1, liveries=[Livery.PLAIN]},
	{id="cosmo_lamb", pack="cosmo", kind=Body.Kind.CAR, role="sport", weight=1, liveries=[Livery.PLAIN]},
	{id="cosmo_van", pack="cosmo", kind=Body.Kind.VAN, role="van", weight=7, liveries=[Livery.PLAIN, Livery.SAMU, Livery.ENTREGA, Livery.ESCOLAR]},
	# --- DesignerSoup Volume 1 ---
	{id="ds_beatall", pack="designersoup", kind=Body.Kind.CAR, role="classic", weight=6, liveries=[Livery.PLAIN]},
	{id="ds_landyroamer", pack="designersoup", kind=Body.Kind.CAR, role="suv", weight=5, liveries=[Livery.PLAIN]},
	{id="ds_pickup", pack="designersoup", kind=Body.Kind.CAR, role="pickup", weight=5, liveries=[Livery.PLAIN, Livery.SERVICOS]},
	{id="ds_classic_sport", pack="designersoup", kind=Body.Kind.CAR, role="sport", weight=2, liveries=[Livery.PLAIN]},
	# --- Modelled for TRAMPO in parts: see rig.gd and tools/vehicles ---
	{id="spin_taxi", pack="model", kind=Body.Kind.CAR, role="taxi", weight=14, liveries=[Livery.PLAIN],
		size=Vector3(1.8,1.68,4.4), colors=[Color("f4f6f8")]},
	{id="moto_scooter", pack="model", kind=Body.Kind.BIKE, role="bike", weight=6, liveries=[Livery.PLAIN], colors=MOTO_COLORS, accents=JACKETS},
	{id="moto_street", pack="model", kind=Body.Kind.BIKE, role="bike", weight=6, liveries=[Livery.PLAIN], colors=MOTO_COLORS, accents=JACKETS},
	{id="vuc_bongo", pack="model", kind=Body.Kind.TRUCK, role="truck", weight=1, liveries=[Livery.PLAIN],
		colors=[Color("f4f6f8"),Color("eceef0"),Color("e4e7ea")], accents=[Color("2066c4"),Color("dc382c"),Color("228f4e"),Color("ee6e1e"),Color("6f7782")]},
	{id="bus_eletrico", pack="model", kind=Body.Kind.BUS, role="bus", weight=1, liveries=[Livery.PLAIN], colors=[Color("56d616")]},
	{id="guincho_accelo", pack="model", kind=Body.Kind.TOW, role="tow", weight=1, liveries=[Livery.PLAIN], colors=[Color("f4f6f8")]},
]

const ASSET_DIR := "res://art/fleet/"
const MAX_CACHED_MESHES := 20

static var _by_kind := {}
static var _cache := {} # id -> ArrayMesh
static var _lru: Array[String] = []
static var _pending := {} # id -> path
static var _palette_total := 0
static var enabled := not OS.get_cmdline_user_args().has("--sem-frota")

static func _ensure_index() -> void:
	if not _by_kind.is_empty():
		return
	for w: int in PALETTE_WEIGHTS:
		_palette_total += w
	for entry: Dictionary in ENTRIES:
		var k: int = entry.kind
		var list: Array = _by_kind.get_or_add(k, [])
		list.append(entry)

static func asset_path(id: String) -> String:
	return ASSET_DIR + id + ".res"

static func has_asset(id: String) -> bool:
	return enabled and ResourceLoader.exists(asset_path(id))

static func available_count() -> int:
	var n := 0
	for entry: Dictionary in ENTRIES:
		if entry.pack in ["procedural","model"] or has_asset(entry.id):
			n += 1
	return n

## Deterministic pick of model entry, colors, livery, and siren for a given vehicle slot ID.
## Keeps multiplayer host/guest visuals synchronized with zero extra wire bytes.
static func pick(seed_id: int, kind: int) -> Dictionary:
	_ensure_index()
	var pool: Array = _by_kind.get(kind, [])
	if pool.is_empty():
		return {id="", pack="procedural", kind=kind, body=pick_color(seed_id), accent=Color.WHITE, livery=Livery.PLAIN, siren=false}
	# Prefer entries that have baked assets on disk (plus procedural)
	var usable: Array = []
	var total := 0
	for e: Dictionary in pool:
		if e.pack in ["procedural","model"] or has_asset(e.id):
			usable.append(e)
			total += int(e.weight)
	if usable.is_empty():
		usable = pool
		for e: Dictionary in pool:
			total += int(e.weight)
	var h := absi(int(seed_id * 2654435761) ^ (kind * 97))
	var roll := h % maxi(1, total)
	var chosen: Dictionary = usable[0]
	for e: Dictionary in usable:
		roll -= int(e.weight)
		if roll < 0:
			chosen = e
			break
	# Choose livery
	var liv := Livery.PLAIN
	var livs: Array = chosen.liveries
	if livs.size() == 1:
		liv = livs[0]
	elif livs.size() > 1:
		var lroll := (h >> 8) % 100
		if kind == Body.Kind.BUS:
			liv = Livery.ESCOLAR if lroll < 15 else Livery.ONIBUS_SP
		elif kind == Body.Kind.VAN:
			if lroll < 12:
				liv = Livery.SAMU
			elif lroll < 28:
				liv = Livery.ENTREGA
			elif lroll < 38:
				liv = Livery.ESCOLAR
			elif lroll < 46 and Livery.SERVICOS in livs:
				liv = Livery.SERVICOS
			else:
				liv = Livery.PLAIN
		elif kind == Body.Kind.TRUCK:
			if lroll < 12:
				liv = Livery.BOMBEIROS
			elif lroll < 36:
				liv = Livery.ENTREGA
			elif lroll < 52:
				liv = Livery.SERVICOS
			else:
				liv = Livery.PLAIN
		else:
			if Livery.TAXI_SP in livs and lroll < 16:
				liv = Livery.TAXI_SP
			elif Livery.SERVICOS in livs and lroll < 10:
				liv = Livery.SERVICOS
			else:
				liv = Livery.PLAIN
	var body := pick_color(seed_id * 7 + kind * 13)
	var accent := Color("f0f2f4")
	var siren := false
	match liv:
		Livery.ONIBUS_SP:
			body = BUS_MUNICIPAL_COLORS[(h >> 4) % BUS_MUNICIPAL_COLORS.size()]
			accent = Color("f0f2f4")
		Livery.PMSP, Livery.SAMU, Livery.BOMBEIROS:
			var pair: Array = LIVERY_COLORS[liv]
			body = pair[0]
			accent = pair[1]
			siren = true
		Livery.TAXI_SP, Livery.ENTREGA, Livery.ESCOLAR, Livery.SERVICOS:
			var pair: Array = LIVERY_COLORS[liv]
			body = pair[0]
			accent = pair[1]
	if chosen.has("colors"):
		var colors: Array = chosen.colors
		body = colors[(h >> 4) % colors.size()]
	if chosen.has("accents"):
		var accents: Array = chosen.accents
		accent = accents[(h >> 9) % accents.size()]
	var made := {
		id = chosen.id,
		pack = chosen.pack,
		kind = kind,
		body = body,
		accent = accent,
		livery = liv,
		siren = siren,
	}
	if chosen.has("size"):
		made.size = chosen.size
	return made

static func pick_color(seed_val: int) -> Color:
	_ensure_index()
	var roll := absi(int(seed_val * 1103515245 + 12345)) % maxi(1, _palette_total)
	for i in PALETTE.size():
		roll -= PALETTE_WEIGHTS[i]
		if roll < 0:
			return PALETTE[i]
	return PALETTE[0]

## Non-blocking cached lookup. Returns the ArrayMesh if cached, or starts a background
## threaded load and returns null (caller falls back to procedural mesh until ready).
static func fetch_mesh(id: String) -> ArrayMesh:
	if id.is_empty() or not has_asset(id):
		return null
	if _cache.has(id):
		_touch_lru(id)
		return _cache[id]
	var path := asset_path(id)
	if _pending.has(id):
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var res: Resource = ResourceLoader.load_threaded_get(path)
			_pending.erase(id)
			if res is ArrayMesh:
				_store_cache(id, res)
				return res
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_pending.erase(id)
		return null
	var err := ResourceLoader.load_threaded_request(path, "ArrayMesh")
	if err == OK:
		_pending[id] = path
	return null

## Synchronous load helper used by tests or player garage preview.
static func load_mesh_sync(id: String) -> ArrayMesh:
	if id.is_empty() or not has_asset(id):
		return null
	if _cache.has(id):
		_touch_lru(id)
		return _cache[id]
	var res: Resource = load(asset_path(id))
	if res is ArrayMesh:
		_store_cache(id, res)
		return res
	return null

static func _touch_lru(id: String) -> void:
	_lru.erase(id)
	_lru.append(id)

static func _store_cache(id: String, mesh: ArrayMesh) -> void:
	mesh.surface_set_material(0, VehicleMaterials.master())
	_cache[id] = mesh
	_touch_lru(id)
	while _lru.size() > MAX_CACHED_MESHES:
		var evict: String = _lru.pop_front()
		_cache.erase(evict)

static func clear_cache() -> void:
	_cache.clear()
	_lru.clear()
	_pending.clear()
