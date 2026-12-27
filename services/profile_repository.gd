extends RefCounted

static func enqueue(db: RefCounted, uid: String, op: String, revision: int, payload: String) -> bool:
	if uid.is_empty() or op.is_empty() or not db.execute("BEGIN IMMEDIATE"):
		return false
	var ok: bool = db.execute("INSERT OR IGNORE INTO profiles(uid) VALUES(?)", [uid])
	ok = ok and db.execute("INSERT OR IGNORE INTO outbox VALUES(?,?,?,?)", [uid,op,revision,payload])
	return db.finish(ok)
