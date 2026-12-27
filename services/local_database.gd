extends RefCounted

var db: Object

func execute(sql: String, args: Array = []) -> bool:
	return db.query_with_bindings(sql, args)

func open(path: String) -> bool:
	if not ClassDB.class_exists("SQLite"):
		return false
	db = ClassDB.instantiate("SQLite")
	db.path = path
	if not db.open_db() or not execute("PRAGMA user_version"):
		return false
	var version: int = db.query_result[0].user_version
	if version != 0:
		return version == 1
	if not execute("BEGIN IMMEDIATE"):
		return false
	for statement in FileAccess.get_file_as_string("res://data/001.sql").split(";"):
		if not statement.strip_edges().is_empty() and not execute(statement):
			return finish(false)
	return finish(true)

func finish(ok: bool) -> bool:
	if ok and execute("COMMIT"):
		return true
	execute("ROLLBACK")
	return false

func close() -> void:
	if db:
		db.close_db()
		db = null
