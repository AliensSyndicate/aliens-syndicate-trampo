extends Control
# The road network as the checks see it, drawn over the picture: junctions with
# their number and height, streets with their number, slope and direction, sectors
# and limits. Button "Malha" in the menu and in the aerial view: network, solid ground, plan, kinds of
# streets, heights, off. The last three are the same drawing without the city: there is
# no second map. Close to a junction the network also shows the places for its
# crossings, stop lines and lights. A street cut off from the rest is always marked.
const Network = preload("../world/roads/network.gd")
const Sector = preload("../world/roads/sector.gd")
const Plan = preload("../world/city_plan.gd")
const Relief = preload("../world/roads/relief.gd")
const GOOD := Color("35d07f")
const BAD := Color("ff3b3b")
const REVIEW := Color("ffd23a")
const UP := Color("3f8cff")
const DOWN := Color("b061ff")
const LIMIT := Color("ff9f43")
# Checks that name a junction. All the others name a street.
const ABOUT_NODES := ["componentes","sem saída","articulação","mão única","nós","ângulos","cruzamentos: superfície"]
enum {OFF,GRAPH,SOLID,PLAN,KINDS,HEIGHTS}
const NAMES := ["off","roads_graph","roads_solid","roads_plan","roads_kinds","roads_heights"]
const AREA := {"park":Color("75e9ae"),"site":Color("ffcc36")}
const KIND_COLOURS := {"main":Color("ff6b5e"),"secondary":Color("ffae3b"),"shopping":Color("ff7ad9"),"cross":Color("ffe66b"),"local":Color("8fd18a"),
	"shortcut":Color("39e0c8"),"ring":Color("f4f6fb"),"tunnel":Color("b061ff"),"viaduct":Color("3f8cff")}
# Those that share a colour with another kind.
const ALIKE := {"residential":"local"}
# Heights, from the river to the Paulista.
const LOWEST := -12.0
const HIGHEST := 50.0
const RAMP := [Color("2b5d8c"),Color("2f8f8a"),Color("6fb35f"),Color("d9cf6a"),Color("d98f4a"),Color("b3533f"),Color("f1e9e4")]
const CONTOUR := 5.0
var mode := OFF
# Drawn from above whatever the mode is: squares and landmarks, the squares that the city
# is loaded by, and how far the cars go.
var layers := {areas=false,sectors=false,limits=false}
var lang: RefCounted
var tour: Node3D
var net: Network
var font: Font = ThemeDB.fallback_font
# Edge or node number to what the checks said about it.
var edge_marks := {}
var node_marks := {}
var slopes := {}
# Streets that do not hang together with the rest, and what they lack.
var cut := {}
var hill: ImageTexture
var contours := {}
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

# Asked of the graph itself, not of what was written down when it was made.
func loose() -> void:
	cut.clear()
	for part in net.components(net.everything).slice(1):
		for n: int in part:
			for id: int in net.nodes[n].edges:
				cut[id] = true
	for n: int in net.terminals(net.everything):
		for id: int in net.nodes[n].edges:
			cut[id] = true
	for id: int in net.weak(net.everything).bridges:
		cut[id] = true

func next() -> void:
	show_mode((mode+1)%6)

func toggle(layer: String) -> void:
	layers[layer] = not layers[layer]
	last.clear()
	queue_redraw()

func idle() -> bool:
	return mode==OFF and not layers.values().has(true)

func show_mode(which: int) -> void:
	if mode==OFF:
		loose()
	mode = which
	if mode==HEIGHTS and not hill:
		relief()
	queue_redraw()

func _process(_dt: float) -> void:
	if idle() or not tour:
		return
	var cam := get_viewport().get_camera_3d()
	var now := [mode,cam.global_transform,cam.size,cam.projection,size]
	if now!=last:
		last = now
		queue_redraw()

static func shade(y: float) -> Color:
	var t := clampf((y-LOWEST)/(HIGHEST-LOWEST),0,1)*(RAMP.size()-1)
	var i := mini(int(t),RAMP.size()-2)
	return RAMP[i].lerp(RAMP[i+1],t-i)

func colour(e: Dictionary) -> Color:
	if cut.has(e.id):
		return BAD
	if mode==KINDS:
		return KIND_COLOURS.get(ALIKE.get(e.kind,e.kind),Color.WHITE)
	if mode==HEIGHTS:
		return Color("10141c") if e.level==0 else (UP if e.level>0 else DOWN)
	match edge_marks.get(e.id,""):
		"erro": return BAD
		"revisao": return REVIEW
	return GOOD if e.level==0 else (UP if e.level>0 else DOWN)

func _draw() -> void:
	if idle() or not tour:
		return
	var cam := get_viewport().get_camera_3d()
	if mode in [PLAN,KINDS,HEIGHTS]:
		draw_rect(Rect2(Vector2.ZERO,size),Color("151a24"))
	# The camera works in the pixels of the 3D view, this control in its own.
	var ratio := size/Vector2(get_viewport().get_visible_rect().size)
	var flat := cam.projection==Camera3D.PROJECTION_ORTHOGONAL
	var scale_here := size.y/cam.size if flat else 0.0
	var area := Rect2(Vector2.ZERO,size).grow(60)
	var reach := INF if flat else 220.0
	var from := cam.global_position
	if mode==HEIGHTS and flat:
		terrain(cam,ratio,scale_here)
	if flat:
		limits(cam,ratio)
		if layers.areas:
			areas(cam,ratio,scale_here)
	if mode==OFF:
		return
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
		var thick: float = clampf(e.width*0.25*scale_here,2.5,14) if flat else 4.0
		if mode==KINDS and flat:
			thick = maxf(thick,e.width*0.7*scale_here)
		elif mode==HEIGHTS and flat:
			thick = 1.5 if e.level==0 else 4.0
		if cut.has(e.id):
			thick = 9
		draw_polyline(line,colour(e),thick,true)
		var middle := line[line.size()/2]
		if not area.has_point(middle):
			continue
		if cut.has(e.id):
			write(middle+Vector2(8,-8),lang.msg("roads_cut"),BAD,18)
		if e.oneway and mode!=HEIGHTS:
			var u := (line[mini(line.size()/2+1,line.size()-1)]-line[maxi(line.size()/2-1,0)]).normalized()*11
			draw_colored_polygon([middle+u,middle-u*0.6+u.orthogonal()*0.8,middle-u*0.6-u.orthogonal()*0.8],Color.WHITE)
		if flat and scale_here>1.0 or not flat and line.size()>3:
			write(middle+Vector2(8,14),"%s #%d  %.1f%%" % [e.name if flat else "",e.id,slopes[e.id]],colour(e),14)
	if scale_here>2.2 and mode==GRAPH:
		places(cam,ratio)
	for n in net.nodes:
		var p := Vector3(n.at.x,n.y+0.3,n.at.y)
		if cam.is_position_behind(p) or not flat and p.distance_to(from)>reach:
			continue
		var at := cam.unproject_position(p)*ratio
		if not area.has_point(at):
			continue
		var mark: String = node_marks.get(n.id,"")
		var tint := BAD if mark=="erro" else (REVIEW if mark=="revisao" else (GOOD if n.level==0 else (UP if n.level>0 else DOWN)))
		if mode==HEIGHTS:
			if scale_here>0.8:
				write(at+Vector2(4,-4),"%.0f" % n.y,Color.WHITE,13)
			continue
		if mode==KINDS:
			# A square where streets cross, a circle where one ends on another, a diamond
			# where a tunnel or a viaduct begins, and a dot along these.
			var r := 7.0 if scale_here>1 else 4.5
			var shape := [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]
			if n.kind=="acesso":
				shape = [Vector2(0,-1.5),Vector2(1.5,0),Vector2(0,1.5),Vector2(-1.5,0)]
			if n.kind in ["cruzamento","acesso"]:
				draw_colored_polygon(shape.map(func(q): return at+q*(r+1.5)),Color.BLACK)
				draw_colored_polygon(shape.map(func(q): return at+q*r),Color.WHITE if n.kind=="cruzamento" else LIMIT)
			else:
				draw_circle(at,r if n.level==0 else r*0.6,Color.BLACK)
				draw_circle(at,r*0.7 if n.level==0 else r*0.4,Color.WHITE)
			continue
		draw_circle(at,6 if not flat or scale_here>1 else 3.5,Color.BLACK)
		draw_circle(at,4.5 if not flat or scale_here>1 else 2.4,tint)
		if scale_here>0.8 or not flat:
			write(at+Vector2(8,-6),"%d  %.1f m" % [n.id,n.y],Color.WHITE,15)
	legend()

# The ground by its height, with a line every few metres.
func relief() -> void:
	const SIDE := Relief.SIDE
	var picture := Image.create(SIDE,SIDE,false,Image.FORMAT_RGB8)
	for j in SIDE:
		for i in SIDE:
			picture.set_pixel(i,j,shade(net.relief[j*SIDE+i]))
	hill = ImageTexture.create_from_image(picture)
	contours = {}
	for j in SIDE-1:
		for i in SIDE-1:
			var k := j*SIDE+i
			var h := [net.relief[k],net.relief[k+1],net.relief[k+SIDE+1],net.relief[k+SIDE]]
			var low := ceili(h.min()/CONTOUR)
			var high := floori(h.max()/CONTOUR)
			for step in range(low,high+1):
				var y := step*CONTOUR
				var ends := PackedVector2Array()
				for s in 4:
					var a: float = h[s]
					var b: float = h[(s+1)%4]
					if (a<y)!=(b<y):
						ends.append((Vector2(i,j)+[Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)][s].lerp([Vector2(1,0),Vector2(1,1),Vector2(0,1),Vector2(0,0)][s],(y-a)/(b-a)))*Relief.CELL+Vector2.ONE*Relief.FROM)
				if ends.size()>=2:
					contours.get_or_add(step%2==0,PackedVector2Array()).append_array(ends.slice(0,2))

func terrain(cam: Camera3D,ratio: Vector2,scale_here: float) -> void:
	var spot := func(x: float,z: float) -> Vector2: return cam.unproject_position(Vector3(x,0,z))*ratio
	var here: Vector2 = spot.call(0,0)
	var onto := Transform2D((spot.call(100,0)-here)/100,(spot.call(0,100)-here)/100,here)
	const FROM := Relief.FROM-Relief.CELL/2
	const TO := Relief.FROM+Relief.CELL*(Relief.SIDE-0.5)
	draw_colored_polygon(onto*PackedVector2Array([Vector2(FROM,FROM),Vector2(TO,FROM),Vector2(TO,TO),Vector2(FROM,TO)]),Color.WHITE,PackedVector2Array([Vector2.ZERO,Vector2(1,0),Vector2.ONE,Vector2(0,1)]),hill)
	for whole: bool in contours:
		draw_multiline(onto*contours[whole],Color(1,1,1,0.55 if whole else 0.25),1.5 if whole else 1.0)
	for b in net.brows:
		var at: Vector2 = onto*(b.place+b.way*18)
		draw_circle(at,6,Color.BLACK)
		draw_circle(at,4,LIMIT)

# Where crossings, stop lines and lights belong.
func places(cam: Camera3D,ratio: Vector2) -> void:
	for n in net.nodes:
		for a: Dictionary in n.get("arms",[]):
			var spots := [a.crossing[0],a.crossing[1],a.stop,a.signal].map(func(p): return cam.unproject_position(p)*ratio)
			draw_line(spots[0],spots[1],Color.WHITE,4)
			if a.into:
				draw_circle(spots[2],4,BAD)
				draw_circle(spots[3],5,REVIEW)

func write(at: Vector2,text: String,tint: Color,big: int) -> void:
	draw_string_outline(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,big,5,Color("10141c"))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,big,tint)

# Edge of what can be reached, and the squares the city is loaded by.
func limits(cam: Camera3D,ratio: Vector2) -> void:
	var far := Plan.GRID
	for k in Plan.COUNT+1 if mode!=OFF or layers.sectors else 0:
		var at := k*Plan.SECTOR-far
		for pair in [[Vector3(at,0,-far),Vector3(at,0,far)],[Vector3(-far,0,at),Vector3(far,0,at)]]:
			draw_line(cam.unproject_position(pair[0])*ratio,cam.unproject_position(pair[1])*ratio,Color(1,1,1,0.5 if layers.sectors else 0.16),1)
	if mode==OFF and not layers.limits:
		return
	var b := Plan.PLAYABLE_BOUNDS
	var ring := PackedVector2Array()
	for p in [b.position,Vector2(b.end.x,b.position.y),b.end,Vector2(b.position.x,b.end.y),b.position]:
		ring.append(cam.unproject_position(Vector3(p.x,0,p.y))*ratio)
	draw_polyline(ring,LIMIT,2)

func areas(cam: Camera3D,ratio: Vector2,scale_here: float) -> void:
	for p: Array in Plan.PLACES:
		if not AREA.has(p[1]):
			continue
		var from := cam.unproject_position(Vector3(p[2]-p[4]/2.0,0,p[3]-p[5]/2.0))*ratio
		var box := Rect2(from,Vector2.ZERO).expand(cam.unproject_position(Vector3(p[2]+p[4]/2.0,0,p[3]+p[5]/2.0))*ratio)
		draw_rect(box,Color(AREA[p[1]],0.28))
		draw_rect(box,AREA[p[1]],false,2)
		if scale_here>1:
			write(box.position+Vector2(4,16),p[0],Color.WHITE,14)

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
	# Above the buttons of the thumbs while they are there.
	var at := Vector2(size.x*0.5-430,size.y-(26 if tour.paused or tour.menu else 156))
	if mode==KINDS:
		at.x = 40
		for kind: String in KIND_COLOURS:
			draw_rect(Rect2(at+Vector2(-20,-13),Vector2(14,14)),KIND_COLOURS[kind])
			var text := lang.msg("kind_"+kind) as String
			write(at,text,Color.WHITE,16)
			at.x += font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+38
		write(at,lang.msg("roads_kinds"),LIMIT,18)
		return
	if mode==HEIGHTS:
		for k in range(int(LOWEST),int(HIGHEST)+1,2):
			draw_rect(Rect2(at+Vector2((k-LOWEST)*9,-13),Vector2(18,14)),shade(k))
			if k%10==0:
				write(at+Vector2((k-LOWEST)*9,-18),"%d m" % k,Color.WHITE,15)
		write(at+Vector2(610,0),lang.msg("roads_heights"),LIMIT,18)
		return
	for part: Array in [["roads_ok",GOOD],["roads_error",BAD],["roads_review",REVIEW],["roads_up",UP],["roads_down",DOWN]]:
		draw_rect(Rect2(at+Vector2(-20,-13),Vector2(14,14)),part[1])
		write(at,lang.msg(part[0]),Color.WHITE,18)
		at.x += 160
	write(at,{SOLID:lang.msg("roads_solid"),PLAN:lang.msg("roads_plan"),GRAPH:lang.msg("roads_graph")}[mode],LIMIT,18)
