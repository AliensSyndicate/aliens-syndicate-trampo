extends RefCounted
signal progress(done: int, total: int)

static func digest(bytes: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(bytes)
	return ctx.finish().hex_encode()

func stage(item: Dictionary, path: String, source: RefCounted) -> String:
	if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == item.sha256:
		if FileAccess.get_file_as_bytes(path).size() == item.size:
			return ""
	var bytes: PackedByteArray = await source.fetch(item.path, int(item.size))
	if bytes.is_empty():
		return "network"
	if bytes.size() != item.size or digest(bytes) != item.sha256:
		return "checksum"
	var temp := path + ".part"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if not f:
		return "disk"
	f.store_buffer(bytes)
	f.close()
	if FileAccess.get_sha256(temp) != item.sha256 or DirAccess.rename_absolute(temp, path) != OK:
		return "disk"
	return ""

func apply(m: Dictionary, fingerprint: String, db: RefCounted, source: RefCounted, prefix: String) -> String:
	if not db.execute("SELECT * FROM revisions ORDER BY version DESC LIMIT 1"):
		return "disk"
	var current: Array = db.db.query_result
	var rev := int(m.manifest_version)
	var incoming := {}
	for item in m.items:
		incoming[item.id] = item
	if current:
		var last: Dictionary = current[0]
		if rev < last.version or (rev == last.version and last.digest != fingerprint):
			return "invalid"
		if not db.execute("SELECT * FROM content WHERE rev=?", [last.version]):
			return "disk"
		for old in db.db.query_result:
			if not incoming.has(old.id):
				if not old.id in m.removals:
					return "invalid"
			else:
				var next: Dictionary = incoming[old.id]
				if next.version < old.version or (next.version == old.version and next.sha256 != old.hash):
					return "invalid"
	var done := 0
	for item in m.items:
		var err := await stage(item, prefix + item.sha256, source)
		if err != "":
			return err
		done += 1
		progress.emit(done, m.items.size())
	if current and current[0].version == rev:
		return ""
	# Only committed revisions are visible. Staged objects are immutable by hash.
	if not db.execute("BEGIN IMMEDIATE"):
		return "disk"
	var ok: bool = db.execute("INSERT INTO revisions VALUES(?,?,?)", [rev, m.season_id, fingerprint])
	for item in m.items:
		ok = ok and db.execute("INSERT INTO content VALUES(?,?,?,?,?,?)", [rev,item.id,int(item.version),item.sha256,item.path,int(item.size)])
		if item.path.begins_with("catalog/"):
			var body := FileAccess.get_file_as_string(prefix + item.sha256)
			if not JSON.parse_string(body) is Dictionary:
				db.finish(false)
				return "invalid"
			ok = ok and db.execute("INSERT INTO catalogs VALUES(?,?,?)", [rev,item.id,body])
	return "" if db.finish(ok) else "disk"
