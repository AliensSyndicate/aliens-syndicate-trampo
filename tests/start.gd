class_name TestStart
extends SceneTree
const Boot = preload("../services/bootstrap.gd")
const Update = preload("../services/content_update_service.gd")
const DB = preload("../services/local_database.gd")
const Locale = preload("../services/localization_service.gd")
const Env = preload("../services/environment.gd")
var prefix := "user://test_%s_" % Time.get_ticks_usec()
var failed := false

class Source:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://fixtures/manifest.json"))
	var calls := []
	var overrides := {}
	var broken := ""
	func fetch(path: String, _limit: int) -> PackedByteArray:
		calls.append(path)
		if path == broken:
			return []
		if path == "manifest.json":
			return JSON.stringify(manifest).to_utf8_buffer()
		if overrides.has(path):
			return overrides[path]
		return FileAccess.get_file_as_bytes("res://fixtures/"+path)

	func change(index: int, bytes: PackedByteArray) -> void:
		var item: Dictionary = manifest.items[index]
		item.sha256 = Update.digest(bytes)
		item.size = bytes.size()
		item.version += 1
		manifest.manifest_version += 1
		overrides[item.path] = bytes

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ",title)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check(Locale.language("pt_PT")=="pt-BR" and Locale.language("es-MX")=="es" and Locale.language("en")=="en" and Locale.language("ja")=="en","locale")
	if Env.development():
		await updates()
	change_scene_to_file("res://scenes/loading.tscn")
	await scene_changed
	check(current_scene.name=="loading","Loading")
	for i in 6:
		await process_frame
	if Env.development():
		check(current_scene.name=="home","Home")
		for scene in ["game","home"]:
			var b := current_scene.find_children("*","Button",true,false)
			if scene=="home":
				# The game has many others: only this one goes back.
				b = [current_scene.get_node("HUD").buttons.leave]
			if b.is_empty():
				check(false,"missing button")
				break
			b[0].pressed.emit()
			await scene_changed
			check(current_scene.name==scene,scene)
	else:
		check(current_scene.name=="loading" and current_scene.retry.visible and not preload("../services/scene_router.gd").unlocked,"production blocked")
		current_scene.retry.pressed.emit()
		for i in 4:
			await process_frame
		check(current_scene.name=="loading" and current_scene.retry.visible,"retry")
	quit(int(failed))

func updates() -> void:
	var s := Source.new()
	var m := s.manifest
	var text: String = m.items[0].path
	var image: String = m.items[1].path
	check(await Boot.new().run(s,prefix)=="" and s.calls.size()==4,"install")
	s.calls.clear()
	check(await Boot.new().run(s,prefix)=="" and s.calls==["manifest.json"],"reopen")
	s.calls.clear()
	s.change(0,"Start".to_utf8_buffer())
	check(await Boot.new().run(s,prefix)=="" and s.calls==["manifest.json",text],"one key")
	s.calls.clear()
	s.change(1,FileAccess.get_file_as_bytes("res://fixtures/ui/blue.png"))
	check(await Boot.new().run(s,prefix)=="" and s.calls==["manifest.json",image],"one image")
	s.calls.clear()
	m.items.pop_back()
	m.removals.append("offers")
	m.manifest_version += 1
	check(await Boot.new().run(s,prefix)=="" and s.calls.size()==1,"remove")
	m.platforms.android.min_build = 2
	m.platforms.android.max_build = 3
	check(await Boot.new().run(s,prefix)=="update","build")
	m.platforms.android.min_build = 1
	s.broken = "manifest.json"
	check(await Boot.new().run(s,prefix)=="network","offline")
	s.change(0,"Go".to_utf8_buffer())
	s.change(1,FileAccess.get_file_as_bytes("res://fixtures/ui/accent.png"))
	s.broken = text
	m.items.reverse()
	# A new catalog object ensures staging even with the old image cached.
	m.items.push_front({"id":"new","path":"catalog/offers.json","size":3,"sha256":Update.digest("{ }".to_utf8_buffer()),"version":1})
	s.overrides["catalog/offers.json"] = "{ }".to_utf8_buffer()
	check(await Boot.new().run(s,prefix)=="network","interruption")
	var db := DB.new()
	check(db.open(prefix+"start.db") and db.execute("SELECT * FROM content WHERE rev=(SELECT max(version) FROM revisions)") and db.db.query_result.size()==2 and db.db.query_result[0].rev==4,"atomic revision")
	var repo := preload("../services/profile_repository.gd")
	check(repo.enqueue(db,"other","initial-profile",1,"{}") and db.execute("SELECT * FROM outbox") and db.db.query_result.size()==2,"idempotency and isolation")
	db.close()
	s.broken = ""
	s.overrides[text] = "No".to_utf8_buffer()
	check(await Boot.new().run(s,prefix)=="checksum","checksum")
	s.overrides[text] = "Go".to_utf8_buffer()
	s.calls.clear()
	check(await Boot.new().run(s,prefix)=="" and s.calls==["manifest.json",text],"resume")
	m.items[0].path = "world/game.gd"
	check(await Boot.new().run(s,prefix)=="invalid","forbidden path")
