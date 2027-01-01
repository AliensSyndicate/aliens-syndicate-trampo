extends RefCounted

const Names = preload("../net/names.gd")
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
	if version > 2:
		return false
	if version == 0:
		if not run_migration("res://data/001.sql"):
			return false
		version = 1
	if version == 1:
		if not run_migration("res://data/002_reserved_bots.sql"):
			return false
		version = 2
	return version == 2

func run_migration(file_path: String) -> bool:
	if not execute("BEGIN IMMEDIATE"):
		return false
	for statement in FileAccess.get_file_as_string(file_path).split(";"):
		if not statement.strip_edges().is_empty() and not execute(statement):
			return finish(false)
	return finish(true)

func is_username_available(raw: String) -> bool:
	if not Names.is_available_for_user(raw):
		return false
	if not db or not execute("SELECT 1 FROM usernames WHERE username = ? COLLATE NOCASE LIMIT 1", [raw.strip_edges().to_lower()]):
		return false
	return db.query_result.is_empty()

func finish(ok: bool) -> bool:
	if ok and execute("COMMIT"):
		return true
	execute("ROLLBACK")
	return false

func close() -> void:
	if db:
		db.close_db()
		db = null
