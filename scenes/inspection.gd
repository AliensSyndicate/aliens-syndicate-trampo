extends Control
# The road network as the checks see it, drawn over the picture: junctions with
# their number and height, streets with their number, slope and direction, sectors
# and limits. Button "Malha" in the aerial view: network, solid ground, plan, off.
# The plan is the same drawing without the city: there is no second map.
const Network = preload("../world/roads/network.gd")
const Sector = preload("../world/roads/sector.gd")
const Plan = preload("../world/city_plan.gd")
const GOOD := Color("35d07f")
const BAD := Color("ff3b3b")
const REVIEW := Color("ffd23a")
const UP := Color("3f8cff")
const DOWN := Color("b061ff")
const LIMIT := Color("ff9f43")
# Checks that name a junction. All the others name a street.
const ABOUT_NODES := ["componentes","sem saída","articulação","mão única","nós","ângulos","cruzamentos: superfície"]
enum {OFF,GRAPH,SOLID,PLAN}
var mode := OFF
var lang: RefCounted
var tour: Node3D
var net: Network
var font: Font = ThemeDB.fallback_font
# Edge or node number to what the checks said about it.
var edge_marks := {}
var node_marks := {}
var slopes := {}
var faces := {}
var last := []

func setup(words: RefCounted,scene: Node3D) -> void:
	lang = words
	tour = scene
	net = tour.network
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for f: Dictionary in net.report.get("found",[]):
		var about: Dictionary = node_marks if ABOUT_NODES.any(func(t): return f.check.contains(t)) else edge_marks
		for id: String in str(f.id).split(" e "):
			if id.is_valid_int() and about.get(int(id),"")!="erro":
				about[int(id)] = f.severity
	for e in net.edges:
		var worst := 0.0
		for i in e.path.size()-1:
			var a: Vector3 = e.path[i]
			var b: Vector3 = e.path[i+1]
			worst = maxf(worst,absf(a.y-b.y)/Vector2(a.x-b.x,a.z-b.z).length())
		slopes[e.id] = worst*100

func next() -> void:
	mode = (mode+1)%4
	queue_redraw()

func _process(_dt: float) -> void:
	if mode==OFF or not tour:
		return
	var cam := get_viewport().get_camera_3d()
	var now := [mode,cam.global_transform,cam.size,cam.projection,size]
	if now!=last:
		last = now
		queue_redraw()

func colour(e: Dictionary) -> Color:
	match edge_marks.get(e.id,""):
		"erro": return BAD
		"revisao": return REVIEW
	return GOOD if e.level==0 else (UP if e.level>0 else DOWN)

func _draw() -> void:
	if mode==OFF or not tour:
		return
	var cam := get_viewport().get_camera_3d()
	if mode==PLAN:
		draw_rect(Rect2(Vector2.ZERO,size),Color("151a24"))
	# The camera works in the pixels of the 3D view, this control in its own.
	var ratio := size/Vector2(get_viewport().get_visible_rect().size)
	var flat := cam.projection==Camera3D.PROJECTION_ORTHOGONAL
	var scale_here := size.y/cam.size if flat else 0.0
	var area := Rect2(Vector2.ZERO,size).grow(60)
	var reach := INF if flat else 220.0
	var from := cam.global_position
	limits(cam,ratio,flat)
	if mode==SOLID:
		solid(cam,ratio)
	for e in net.edges:
		var path: PackedVector3Array = e.path
		var line := PackedVector2Array()
		var stride := 1 if scale_here==0 or scale_here>1 else 3
		for i in path.size():
			if i%stride!=0 and i!=path.size()-1:
				continue
			var p := path[i]+Vector3.UP*0.3
			if cam.is_position_behind(p) or not flat and p.distance_to(from)>reach:
				if line.size()>1:
					draw_polyline(line,colour(e),3,true)
				line.clear()
				continue
			line.append(cam.unproject_position(p)*ratio)
		if line.size()<2:
			continue
		draw_polyline(line,colour(e),clampf(e.width*0.25*scale_here,2.5,14) if flat else 4.0,true)
		var middle := line[line.size()/2]
		if not area.has_point(middle):
			continue
		if e.oneway:
			var u := (line[mini(line.size()/2+1,line.size()-1)]-line[maxi(line.size()/2-1,0)]).normalized()*11
			draw_colored_polygon([middle+u,middle-u*0.6+u.orthogonal()*0.8,middle-u*0.6-u.orthogonal()*0.8],Color.WHITE)
		if flat and scale_here>1.0 or not flat and line.size()>3:
			write(middle+Vector2(8,14),"%s #%d  %.1f%%" % [e.name if flat else "",e.id,slopes[e.id]],colour(e),14)
	for n in net.nodes:
		var p := Vector3(n.at.x,n.y+0.3,n.at.y)
		if cam.is_position_behind(p) or not flat and p.distance_to(from)>reach:
			continue
		var at := cam.unproject_position(p)*ratio
		if not area.has_point(at):
			continue
		var mark: String = node_marks.get(n.id,"")
		var tint := BAD if mark=="erro" else (REVIEW if mark=="revisao" else (GOOD if n.level==0 else (UP if n.level>0 else DOWN)))
		draw_circle(at,6 if not flat or scale_here>1 else 3.5,Color.BLACK)
		draw_circle(at,4.5 if not flat or scale_here>1 else 2.4,tint)
		if scale_here>0.8 or not flat:
			write(at+Vector2(8,-6),"%d  %.1f m" % [n.id,n.y],Color.WHITE,15)
	legend()

func write(at: Vector2,text: String,tint: Color,big: int) -> void:
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,big,5,Color("10141c"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,big,tint)

# Edge of what can be reached, and the squares the city is loaded by.
func limits(cam: Camera3D,ratio: Vector2,flat: bool) -> void:
	if not flat:
		return
	for k in range(-5,6):
		for pair in [[Vector3(k*200,0,-1000),Vector3(k*200,0,1000)],[Vector3(-1000,0,k*200),Vector3(1000,0,k*200)]]:
			draw_line(cam.unproject_position(pair[0])*ratio,cam.unproject_position(pair[1])*ratio,Color(1,1,1,0.16),1)
	var b := Plan.PLAYABLE_BOUNDS
	var ring := PackedVector2Array()
	for p in [b.position,Vector2(b.end.x,b.position.y),b.end,Vector2(b.position.x,b.end.y),b.position]:
		ring.append(cam.unproject_position(Vector3(p.x,0,p.y))*ratio)
	draw_polyline(ring,LIMIT,2)

# The triangles that wheels and feet touch, around the middle of the view.
func solid(cam: Camera3D,ratio: Vector2) -> void:
	var middle: Vector2 = tour.map_focus if tour.aerial else Vector2(tour.car.position.x,tour.car.position.z)
	var cell := Plan.sector(Vector3(middle.x,0,middle.y))
	if not faces.has(cell):
		faces.clear()
		faces[cell] = load(Sector.file(cell)).ground.get_faces()
	var all: PackedVector3Array = faces[cell]
	var lines := PackedVector2Array()
	for i in range(0,all.size(),3):
		if Vector2(all[i].x,all[i].z).distance_to(middle)>55 or cam.is_position_behind(all[i]) or cam.is_position_behind(all[i+1]) or cam.is_position_behind(all[i+2]):
			continue
		var a := cam.unproject_position(all[i])*ratio
		var b := cam.unproject_position(all[i+1])*ratio
		var c := cam.unproject_position(all[i+2])*ratio
		lines.append_array([a,b,b,c,c,a])
	if lines.size()>1:
		draw_multiline(lines,Color("ff7ad9"),1)

func legend() -> void:
	var at := Vector2(size.x*0.5-430,size.y-26)
	for part: Array in [["roads_ok",GOOD],["roads_error",BAD],["roads_review",REVIEW],["roads_up",UP],["roads_down",DOWN]]:
		draw_rect(Rect2(at+Vector2(-20,-13),Vector2(14,14)),part[1])
		write(at,lang.msg(part[0]),Color.WHITE,18)
		at.x += 160
	write(at,{SOLID:lang.msg("roads_solid"),PLAN:lang.msg("roads_plan"),GRAPH:lang.msg("roads")}[mode],LIMIT,18)
