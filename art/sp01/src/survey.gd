extends SceneTree

# Capture the current project layout without changing the running scene.
class Survey:
	extends "res://world/blockout.gd"
	var buildings := []
	var ground := []
	func tower(x: float,z: float,w: float,l: float,floors: int) -> void:
		buildings.append([x,z,w,l,floors])
		rng.randi_range(0,4)
	func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color,solid := false) -> void:
		var row := [tint.to_html(false),solid]
		for v in [a,b,c,d]:
			row.append([v.x,-v.z,v.y])
		ground.append(row)

func _initialize() -> void:
	var s := Survey.new()
	s.rng.seed = 904
	s.streets()
	s.blocks()
	s.boundaries()
	var path := "res://art/sp01/src/survey.json"
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify({"towers":s.buildings,"base":s.ground,"props":preload("res://world/layout.gd").props()}))
	file.close()
	print(s.buildings.size()," sites, ",s.ground.size()," original quads")
	s.free()
	quit()
