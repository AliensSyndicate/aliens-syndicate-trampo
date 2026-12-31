extends SceneTree
# Generates reusable standalone Godot landmark scenes (.tscn) under
# res://assets/environment/landmarks/<name>/<name>.tscn from their standardized GLB files.
# Each scene applies TRAMPO's shared building shader (city_buildings.gdshader),
# distance-based visibility ranges (LOD0/LOD1/LOD2), and simplified StaticBody3D collisions.
#
# Run after importing the GLBs:
#   tools/godot --headless --import
#   tools/godot --headless -s tools/asset_pipeline/build_landmark_scenes.gd

const BASE := "res://assets/environment/landmarks/"
const SurfaceMats = preload("res://world/materials/city_surface_materials.gd")

const CONFIGS := {
	"cathedral_se": {
		"root": "CathedralSe",
		"lods": [
			["CathedralSe_LOD0", 0.0, 260.0, true],
			["CathedralSe_LOD1", 250.0, 560.0, true],
			["CathedralSe_LOD2", 550.0, 1200.0, false],
		],
		"boxes": [
			# Main nave + transept simplified hull + stepped front terrace
			[Vector3(0, 14, 0), Vector3(26, 28, 36)],
			[Vector3(0, 0.8, 17), Vector3(28, 1.6, 5)],
		],
	},
	"masp": {
		"root": "MASP",
		"lods": [
			["MASP_LOD0", 0.0, 280.0, true],
			["MASP_LOD1", 270.0, 620.0, true],
			["MASP_LOD2", 610.0, 1200.0, false],
		],
		"boxes": [
			# 4 individual portico pillar boxes + elevated suspended gallery (preserves open vão livre!)
			[Vector3(-34.0, 11.5, -10.5), Vector3(3.2, 23.0, 3.2)],
			[Vector3(-34.0, 11.5, 10.5), Vector3(3.2, 23.0, 3.2)],
			[Vector3(34.0, 11.5, -10.5), Vector3(3.2, 23.0, 3.2)],
			[Vector3(34.0, 11.5, 10.5), Vector3(3.2, 23.0, 3.2)],
			[Vector3(0.0, 14.2, 0.0), Vector3(70.0, 11.6, 24.0)],
		],
	},
	"copan": {
		"root": "Copan",
		"lods": [
			["Copan_LOD0", 0.0, 300.0, true],
			["Copan_LOD1", 290.0, 680.0, true],
			["Copan_LOD2", 670.0, 1400.0, false],
		],
		"boxes": [
			# Curved S-shape approximated with 3 simple overlapping boxes
			[Vector3(-18.0, 46.0, -4.0), Vector3(22.0, 92.0, 18.0)],
			[Vector3(0.0, 46.0, 2.5), Vector3(22.0, 92.0, 18.0)],
			[Vector3(18.0, 46.0, -3.5), Vector3(22.0, 92.0, 18.0)],
		],
	},
	"farol_santander": {
		"root": "FarolSantander",
		"lods": [
			["FarolSantander_LOD0", 0.0, 320.0, true],
			["FarolSantander_LOD1", 310.0, 720.0, true],
			["FarolSantander_LOD2", 710.0, 1500.0, false],
		],
		"boxes": [
			# Stepped Art Deco base & main tower hull
			[Vector3(0.0, 22.0, 0.0), Vector3(33.0, 44.0, 34.0)],
			[Vector3(0.0, 78.0, 0.0), Vector3(22.0, 72.0, 24.0)],
		],
	},
	"shopping_light": {
		"root": "ShoppingLight",
		"lods": [
			["ShoppingLight_LOD0", 0.0, 240.0, true],
			["ShoppingLight_LOD1", 230.0, 540.0, true],
			["ShoppingLight_LOD2", 530.0, 1100.0, false],
		],
		"boxes": [
			[Vector3(0.0, 12.2, 0.0), Vector3(22.0, 24.4, 30.5)],
		],
	},
}

func _initialize() -> void:
	var shared_mat: Material = SurfaceMats.buildings()
	var ok_all := true
	for folder: String in CONFIGS:
		var cfg: Dictionary = CONFIGS[folder]
		var glb_path := "%s%s/%s.glb" % [BASE, folder, folder]
		var tscn_path := "%s%s/%s.tscn" % [BASE, folder, folder]
		if not ResourceLoader.exists(glb_path):
			push_error("Missing GLB: " + glb_path)
			ok_all = false
			continue
		var packed: PackedScene = load(glb_path)
		var inst := packed.instantiate()
		var root := Node3D.new()
		root.name = cfg.root

		var lod_map := {}
		for child in inst.get_children():
			if child is MeshInstance3D:
				lod_map[child.name] = child
		for spec: Array in cfg.lods:
			var lname: String = spec[0]
			var mi: MeshInstance3D = lod_map.get(lname)
			if not mi:
				# Fallback substring match (glTF importer may sanitize names)
				for k: String in lod_map:
					if k.ends_with(lname.substr(lname.rfind("_"))):
						mi = lod_map[k]
						break
			if not mi:
				push_error("Missing LOD mesh %s in %s" % [lname, glb_path])
				ok_all = false
				continue
			mi.owner = null
			mi.get_parent().remove_child(mi)
			mi.name = lname
			mi.visibility_range_begin = float(spec[1])
			mi.visibility_range_end = float(spec[2])
			mi.visibility_range_begin_margin = 10.0 if float(spec[1]) > 0.0 else 0.0
			mi.visibility_range_end_margin = 10.0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(spec[3]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if mi.mesh:
				for s in mi.mesh.get_surface_count():
					mi.set_surface_override_material(s, shared_mat)
			root.add_child(mi)
			mi.owner = root

		inst.free()

		# Simplified static collision (permanent, indestructible)
		var body := StaticBody3D.new()
		body.name = "Collision"
		root.add_child(body)
		body.owner = root
		for i in cfg.boxes.size():
			var bspec: Array = cfg.boxes[i]
			var cs := CollisionShape3D.new()
			cs.name = "Box_%d" % i
			var shape := BoxShape3D.new()
			shape.size = bspec[1]
			cs.shape = shape
			cs.position = bspec[0]
			body.add_child(cs)
			cs.owner = root

		var out_scene := PackedScene.new()
		var err := out_scene.pack(root)
		if err != OK:
			push_error("Failed to pack %s: %s" % [tscn_path, error_string(err)])
			ok_all = false
		else:
			err = ResourceSaver.save(out_scene, tscn_path)
			print("[scene] ", tscn_path, " -> ", error_string(err))
			ok_all = ok_all and err == OK
		root.free()

	quit(0 if ok_all else 1)
