extends RefCounted
const Env = preload("environment.gd")
const Manifest = preload("manifest_service.gd")
const Update = preload("content_update_service.gd")
signal status(key: String, fraction: float)
var store := ""
var play_text := ""

func run(source: RefCounted, prefix: String) -> String:
	var db := preload("local_database.gd").new()
	status.emit("db", 0)
	var result := "disk"
	if db.open(prefix + "start.db"):
		# The first store version ships all of its content: while there is no bucket,
		# only the build that says so starts without asking for a manifest.
		var offline := OS.has_feature("trampo_offline") or "--offline" in OS.get_cmdline_user_args()
		result = "" if offline and Env.BUCKET.is_empty() else await refresh(db, source, prefix)
	db.close()
	return result

func refresh(db: RefCounted, source: RefCounted, prefix: String) -> String:
	status.emit("manifest", 0.25)
	var raw: PackedByteArray = await source.fetch("manifest.json", 1048576)
	if raw.is_empty():
		return "network"
	var m: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not Manifest.validate(m) or not m.platforms.has(Env.platform()):
		return "invalid"
	var p: Dictionary = m.platforms[Env.platform()]
	if not Manifest.compatible(p, Env.BUILD):
		store = p.store
		return "update"
	if p.store == "" and not Env.development():
		return "invalid"
	status.emit("content", 0.5)
	var updater := Update.new()
	updater.progress.connect(func(n: int, total: int): status.emit("content", 0.5 + 0.25*n/total))
	var error := await updater.apply(m, Update.digest(raw), db, source, prefix)
	if error != "":
		return error
	status.emit("sync", 0.75)
	if not preload("sync_service.gd").new().sync(db, preload("identity.gd").new()):
		return "disk"
	var lang := preload("localization_service.gd").language(OS.get_locale())
	for item in m.items:
		if item.id == "play." + lang and item.path.begins_with("text/" + lang + "/"):
			play_text = FileAccess.get_file_as_string(prefix + item.sha256).strip_edges().left(30)
	status.emit("sync", 1)
	return ""
