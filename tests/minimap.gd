class_name TestMinimap
extends SceneTree
# The small map in the corner: it is the map of the game, turns with the car, shows
# only streets and is in nobody's way. With a window it also looks at the pixels.
var failed := false
var tour: Node3D
var hud: Control
var map: Control

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func run() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	tour = current_scene.get_node("Tour")
	hud = current_scene.get_node("HUD")
	map = hud.minimap
	for i in 3:
		await physics_frame
	tour.set_physics_process(false)
	same_streets()
	await turning()
	await out_of_the_way()
	if DisplayServer.get_name()!="headless":
		await pixels()
	quit(int(failed))

# Metres from a place to the edge of the closest street of the small map,
# negative on the street.
func off_street(p: Vector2) -> float:
	var best := INF
	for s: Array in map.strips:
		best = minf(best,p.distance_to(Geometry2D.get_closest_point_to_segment(p,s[0],s[1]))-s[2]/2)
	return best

func same_streets() -> void:
	check(map.strips.size()==tour.network.tables().EDGES.size() and map.strips.size()>=tour.network.edges.size(),"every street of the city and nothing else",map.strips.size())
	var worst := -INF
	var count := 0
	for way in tour.streets.ways:
		if way.busy or way.id%4==0:
			var p: Vector2 = way.at(way.length/2)
			worst = maxf(worst,off_street(p))
			count += 1
	check(worst<=0 and count>300,"traffic drives on the streets it shows",[count,snappedf(worst,0.1)])
	var outside := 0
	for s: Array in map.strips:
		outside += int(maxf(maxf(absf(s[0].x),absf(s[0].y)),maxf(absf(s[1].x),absf(s[1].y)))>map.SPAN/2.0)
	check(outside==0,"the whole city fits in it",outside)

func turning() -> void:
	var middle := Vector2(map.SIDE,map.SIDE)/2
	var off := 0.0
	await process_frame
	for place: Vector2 in [Vector2(-230,929),Vector2(-225,-400)]:
		for i in 8:
			var yaw := i*TAU/8+0.2
			# High above the roofs, where no wall pushes the camera aside.
			tour.car.position = Vector3(place.x,300,place.y)
			tour.car.rotation = Vector3(0,yaw,0)
			tour.heading = yaw
			tour.camera_step(0.0)
			await process_frame
			var nose := Vector2(-sin(yaw),-cos(yaw))
			var arrow: Vector2 = map.arrow.position
			off = maxf(off,map.spot(place).distance_to(arrow))
			off = maxf(off,map.spot(place+nose*60).distance_to(arrow+Vector2(0,-60)*middle.x/map.REACH))
			off = maxf(off,map.spot(place+Vector2(-nose.y,nose.x)*60).distance_to(arrow+Vector2(60,0)*middle.x/map.REACH))
			off = maxf(off,absf(map.arrow.rotation)*10)
	check(off<1.5,"turns with the car, ahead is up and right is right",snappedf(off,0.01))
	# In a drift the car points away from where the view goes.
	tour.car.rotation.y += 0.5
	map.follow()
	check(absf(map.arrow.rotation+0.5)<0.06,"the arrow turns with a drift",snappedf(map.arrow.rotation,0.01))
	tour.car.rotation.y -= 0.5

func out_of_the_way() -> void:
	check(map.mouse_filter==Control.MOUSE_FILTER_IGNORE and map.arrow.mouse_filter==Control.MOUSE_FILTER_IGNORE,"touches go through it")
	var clash := []
	var share := 0.0
	var before := root.size
	var texts: Dictionary = hud.lang.messages
	for extent: Vector2i in [Vector2i(1280,720),Vector2i(1520,720),Vector2i(1600,720),Vector2i(1280,960)]:
		root.size = extent
		for language in ["en","pt-BR","es"]:
			hud.lang.messages = {"en":texts[language],"pt-BR":texts[language],"es":texts[language]}
			hud.buttons.back.text = hud.lang.msg("back")
			for i in 3:
				await process_frame
			var frame := Rect2(map.global_position,map.size)
			var screen := Rect2(Vector2.ZERO,hud.size)
			share = maxf(share,frame.get_area()/screen.get_area())
			if not screen.encloses(frame) or frame.get_center().x>screen.size.x*0.25 or frame.get_center().y>screen.size.y*0.25:
				clash.append([extent,language,"corner",frame])
			for other: Control in hud.buttons.values()+[hud.speed]:
				var box := other.get_global_rect()
				if other.is_visible_in_tree() and (box.intersects(frame) or not screen.encloses(box)):
					clash.append([extent,language,other.text,box])
	root.size = before
	hud.lang.messages = texts
	check(clash.is_empty(),"in the top left corner, clear of every button",clash.slice(0,4))
	check(share<0.05,"small on the screen",snappedf(share,0.001))
	tour.aerial = true
	await process_frame
	check(not map.visible,"gone in the aerial view, which is a map itself")
	tour.aerial = false
	await process_frame
	check(map.visible,"back on the street")

# What is really on the screen, over a black sheet.
func pixels() -> void:
	var sheet := ColorRect.new()
	sheet.color = Color.BLACK
	sheet.size = hud.size
	hud.add_child(sheet)
	hud.move_child(sheet,0)
	var wrong := 0
	var seen := [0,0]
	for place: Vector2 in [Vector2(-230,929),Vector2(-225,-400),Vector2(410,-428)]:
		for yaw: float in [0.0,1.1,2.6,-1.9]:
			# High above the roofs, where no wall pushes the camera aside.
			tour.car.position = Vector3(place.x,300,place.y)
			tour.car.rotation = Vector3(0,yaw,0)
			tour.heading = yaw
			tour.camera_step(0.0)
			await process_frame
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			var scale := picture.get_width()/hud.size.x
			for i in 150:
				var p := place+Vector2.from_angle(i*2.4)*sqrt(i/150.0)*105
				var at: Vector2 = map.spot(p)
				var gap := off_street(p)
				if absf(gap)<2 or at.distance_to(map.arrow.position)<24 or at.distance_to(map.size/2)>map.SIDE*0.4:
					continue
				var bright := picture.get_pixelv(Vector2i((map.global_position+at)*scale)).get_luminance()
				seen[int(gap<0)] += 1
				wrong += int((bright>0.4)!=(gap<0))
	sheet.queue_free()
	check(wrong==0 and seen[0]>300 and seen[1]>200,"every pixel looked at agrees with the city",[seen,wrong])
