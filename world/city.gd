extends RefCounted
const Plan = preload("city_plan.gd")
const Relief = Plan.Relief
const SPData = preload("sp_osm_data.gd")
const CityMesh = preload("city_mesh.gd")
const RoadGraph = preload("road_graph.gd")

const BLOCK := [Color("adbac0"),Color("edd3aa"),Color("bfccc4"),Color("cf9279"),Color("99b7c4")]
const PERIM_BLOCK := [Color("8897a3"),Color("a2adb6"),Color("94a0a8"),Color("7e8c98")]
const LAND := Color("84b28a")
const ASPHALT := Color("2f3a4a")
const AVENUE_ASPHALT := Color("222b38")
const PAULISTA_COLOR := Color("3d495a")
const TUNNEL_COLOR := Color("3b78b8")
const BRIDGE_COLOR := Color("9c5e3a")
const CONCRETE := Color("9ca5b3")
const SCENIC_GROUND := Color("586470")
const SCENIC_MASS := [Color("687482"),Color("74808d"),Color("5f6c79")]

var city: CityMesh
var rng := RandomNumberGenerator.new()

func build(target: CityMesh) -> void:
	city = target
	rng.seed = 2503
	reserve_places()
	# 1. Terreno oficial contínuo (grade DEM/SRTM real de São Paulo) cobrindo 2.000 x 2.000 m.
	build_dem_terrain()
	# 2. Parques e praças oficiais do OpenStreetMap.
	build_osm_parks()
	# 3. Malha viária oficial (vias de superfície, 31 trechos de túnel e 89 pontes/viadutos).
	build_osm_roads()
	# 4. Volumes arquitetônicos provisórios livres de vias, parques, túneis e pontes.
	build_urban_blocks()
	# 5. Perímetro urbano fechado nos 4 lados + horizonte cenográfico externo.
	perimeter_blocks()
	scenic_horizon()
	# 6. Grafo viário construído diretamente da malha oficial.
	city.road_graph = RoadGraph.build()

func reserve_places() -> void:
	for title: String in Plan.DISTRICTS:
		var c: Vector2 = Plan.DISTRICTS[title]
		city.marker(title,"district",Plan.point(c.x,c.y),Rect2())
	for entry in Plan.PLACES:
		var span := Vector2(float(entry[4]),float(entry[5]))
		var lot := Rect2(Vector2(float(entry[2]),float(entry[3]))-span*0.5,span)
		city.marker(String(entry[0]),String(entry[1]),Plan.point(float(entry[2]),float(entry[3])),lot)

# Terreno contínuo seguindo fielmente a grade DEM/SRTM oficial de São Paulo.
func build_dem_terrain() -> void:
	var step := 40.0
	var z := -Plan.HALF
	while z < Plan.HALF - 0.1:
		var z1 := minf(Plan.HALF,z+step)
		var x := -Plan.HALF
		while x < Plan.HALF - 0.1:
			var x1 := minf(Plan.HALF,x+step)
			var a := Plan.point(x,z)
			var b := Plan.point(x1,z)
			var c := Plan.point(x1,z1)
			var d := Plan.point(x,z1)
			city.quad(a,b,c,d,CityMesh.WALK,true)
			x = x1
		z = z1

func build_osm_parks() -> void:
	for raw_poly: Array in SPData.PARKS:
		var poly := PackedVector2Array()
		for pt in raw_poly:
			poly.append(pt)
		if poly.size() < 3:
			continue
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.is_empty():
			continue
		for t in range(0,tris.size(),3):
			var p0 := Plan.point(poly[tris[t]].x,poly[tris[t]].y)+Vector3.UP*0.14
			var p1 := Plan.point(poly[tris[t+1]].x,poly[tris[t+1]].y)+Vector3.UP*0.14
			var p2 := Plan.point(poly[tris[t+2]].x,poly[tris[t+2]].y)+Vector3.UP*0.14
			city.tri(p0,p1,p2,LAND)

func build_osm_roads() -> void:
	var nodes: Array = SPData.NODES
	for e: Array in SPData.EDGES:
		var na: Array = nodes[int(e[0])]
		var nb: Array = nodes[int(e[1])]
		var p0 := Vector2(float(na[0]),float(na[1]))
		var p1 := Vector2(float(nb[0]),float(nb[1]))
		var road_name := String(e[2])
		var width := float(e[3])
		var level := int(e[4])
		var lower := road_name.to_lower()
		var tint := ASPHALT
		if "paulista" in lower:
			tint = PAULISTA_COLOR
		elif level < 0:
			tint = TUNNEL_COLOR
		elif level > 0:
			tint = BRIDGE_COLOR
		elif width >= 12.0:
			tint = AVENUE_ASPHALT
		pave_road(p0,p1,width,level,tint)

func pave_road(from2: Vector2,to2: Vector2,width: float,level: int,tint: Color) -> void:
	var dist := from2.distance_to(to2)
	if dist < 0.5:
		return
	var dir := (to2-from2)/dist
	var side := Vector2(-dir.y,dir.x)*(width*0.5)
	var steps := maxi(1,ceili(dist/22.0))
	var lift := 0.22
	for i in steps:
		var t0 := float(i)/steps
		var t1 := float(i+1)/steps
		var m0 := from2.lerp(to2,t0)
		var m1 := from2.lerp(to2,t1)
		if level == 0:
			var a := Plan.point(m0.x-side.x,m0.y-side.y)+Vector3.UP*lift
			var b := Plan.point(m0.x+side.x,m0.y+side.y)+Vector3.UP*lift
			var c := Plan.point(m1.x+side.x,m1.y+side.y)+Vector3.UP*lift
			var d := Plan.point(m1.x-side.x,m1.y-side.y)+Vector3.UP*lift
			# Winding CW visto de +Y (a -> d -> c -> b) para front-face correto no Godot.
			city.quad(a,d,c,b,tint)
			if width >= 12.0:
				var fl := Vector3.UP*0.04
				city.quad(a.lerp(b,0.47)+fl,d.lerp(c,0.47)+fl,d.lerp(c,0.53)+fl,a.lerp(b,0.53)+fl,CityMesh.GOLD)
		elif level > 0:
			# Ponte / viaduto oficial elevado com tabuleiro sólido, guarda-corpos e pilar até o chão.
			var a := Plan.along_level(m0.x-side.x,m0.y-side.y,1)
			var b := Plan.along_level(m0.x+side.x,m0.y+side.y,1)
			var c := Plan.along_level(m1.x+side.x,m1.y+side.y,1)
			var d := Plan.along_level(m1.x-side.x,m1.y-side.y,1)
			city.quad(a,d,c,b,tint,true)
			var down := Vector3.DOWN*0.75
			city.quad(b+down,c+down,d+down,a+down,Color("4a5666"),true)
			var rail := Vector3.UP*0.95
			city.quad(a,d,d+rail,a+rail,CONCRETE,true)
			city.quad(c,b,b+rail,c+rail,CONCRETE,true)
			if i == 0:
				var mid := (m0+m1)*0.5
				var top_p := Plan.along_level(mid.x,mid.y,1)+down
				var bot_p := Plan.point(mid.x,mid.y)-Vector3.UP*1.0
				pier(bot_p,top_p.y)
		else:
			# Túnel oficial: faixa indicadora na superfície + pista subterrânea rebaixada com teto sólido.
			var sa := Plan.point(m0.x-side.x,m0.y-side.y)+Vector3.UP*0.26
			var sb := Plan.point(m0.x+side.x,m0.y+side.y)+Vector3.UP*0.26
			var sc := Plan.point(m1.x+side.x,m1.y+side.y)+Vector3.UP*0.26
			var sd := Plan.point(m1.x-side.x,m1.y-side.y)+Vector3.UP*0.26
			city.quad(sa,sd,sc,sb,tint)
			var a := Plan.along_level(m0.x-side.x,m0.y-side.y,-1)
			var b := Plan.along_level(m0.x+side.x,m0.y+side.y,-1)
			var c := Plan.along_level(m1.x+side.x,m1.y+side.y,-1)
			var d := Plan.along_level(m1.x-side.x,m1.y-side.y,-1)
			city.quad(a,d,c,b,AVENUE_ASPHALT,true)
			city.quad(a,d,sd,sa,CONCRETE,true)
			city.quad(c,b,sb,sc,CONCRETE,true)

func pier(base: Vector3,top_y: float) -> void:
	var h := maxf(1.0,top_y-base.y)
	var r := 0.9
	var c := [base+Vector3(-r,0,-r),base+Vector3(r,0,-r),base+Vector3(r,0,r),base+Vector3(-r,0,r)]
	var up := Vector3.UP*h
	for i in 4:
		var j := (i+1)%4
		city.quad(c[i],c[j],c[j]+up,c[i]+up,CONCRETE,true)

func build_urban_blocks() -> void:
	for b: Array in SPData.BUILDINGS:
		var cx := float(b[0])
		var cz := float(b[1])
		var w := float(b[2])
		var l := float(b[3])
		var floors := int(b[4])
		var hw := w*0.5
		var hl := l*0.5
		var pts := [
			Plan.point(cx-hw,cz-hl),
			Plan.point(cx+hw,cz-hl),
			Plan.point(cx+hw,cz+hl),
			Plan.point(cx-hw,cz+hl)
		]
		var tint: Color = BLOCK[rng.randi_range(0,BLOCK.size()-1)]
		var roof := maxf(maxf(pts[0].y,pts[1].y),maxf(pts[2].y,pts[3].y))+float(floors)*3.1
		var top: Array[Vector3] = []
		for p in pts:
			top.append(Vector3(p.x,roof,p.z))
		city.quad(top[0],top[1],top[2],top[3],tint,true)
		for i in 4:
			var j := (i+1)%4
			var p: Vector3 = pts[i]
			var q: Vector3 = pts[j]
			var plinth := Vector3.UP*3.2
			city.quad(p-Vector3.UP*6.0,q-Vector3.UP*6.0,q+plinth,p+plinth,Color("526777"),true)
			city.quad(p+plinth,q+plinth,top[j],top[i],tint,true)

func perimeter_blocks() -> void:
	var step := 40.0
	var west_edge := Plan.PLAYABLE_BOUNDS.position.x
	var east_edge := Plan.PLAYABLE_BOUNDS.end.x
	var north_edge := Plan.PLAYABLE_BOUNDS.position.y
	var south_edge := Plan.PLAYABLE_BOUNDS.end.y
	var x := -Plan.HALF
	while x < Plan.HALF - 0.1:
		var x1 := minf(Plan.HALF,x+step)
		perimeter_building(Rect2(x,-Plan.HALF,x1-x,north_edge+Plan.HALF),rng.randi_range(6,11)*3.4)
		perimeter_building(Rect2(x,south_edge,x1-x,Plan.HALF-south_edge),rng.randi_range(9,15)*3.4)
		x = x1
	var z := north_edge
	while z < south_edge - 0.1:
		var z1 := minf(south_edge,z+step)
		perimeter_building(Rect2(-Plan.HALF,z,west_edge+Plan.HALF,z1-z),rng.randi_range(6,11)*3.4)
		perimeter_building(Rect2(east_edge,z,Plan.HALF-east_edge,z1-z),rng.randi_range(6,11)*3.4)
		z = z1

func perimeter_building(r: Rect2,height: float) -> void:
	var pts := [
		Plan.point(r.position.x,r.position.y),
		Plan.point(r.end.x,r.position.y),
		Plan.point(r.end.x,r.end.y),
		Plan.point(r.position.x,r.end.y)
	]
	var tint: Color = PERIM_BLOCK[rng.randi_range(0,PERIM_BLOCK.size()-1)]
	var roof := maxf(maxf(pts[0].y,pts[1].y),maxf(pts[2].y,pts[3].y))+height
	var top: Array[Vector3] = []
	for p: Vector3 in pts:
		top.append(Vector3(p.x,roof,p.z))
	city.quad(top[0],top[1],top[2],top[3],tint,true)
	for i in 4:
		var j := (i+1)%4
		var p: Vector3 = pts[i]
		var q: Vector3 = pts[j]
		var plinth := Vector3.UP*4.0
		city.quad(p-Vector3.UP*12,q-Vector3.UP*12,q+plinth,p+plinth,Color("4a5a6a"),true)
		city.quad(p+plinth,q+plinth,top[j],top[i],tint,true)

func scenic_horizon() -> void:
	var outer := Plan.SCENIC_OUTER
	var step := 100.0
	var s := -Plan.HALF
	while s < Plan.HALF - 0.1:
		var s1 := minf(Plan.HALF,s+step)
		city.scenic_quad(Vector3(s,Plan.point(s,-Plan.HALF).y-4.0,-outer),Vector3(s1,Plan.point(s1,-Plan.HALF).y-4.0,-outer),Plan.point(s1,-Plan.HALF),Plan.point(s,-Plan.HALF),SCENIC_GROUND)
		city.scenic_quad(Plan.point(s,Plan.HALF),Plan.point(s1,Plan.HALF),Vector3(s1,Plan.point(s1,Plan.HALF).y-4.0,outer),Vector3(s,Plan.point(s,Plan.HALF).y-4.0,outer),SCENIC_GROUND)
		city.scenic_quad(Vector3(-outer,Plan.point(-Plan.HALF,s).y-4.0,s),Plan.point(-Plan.HALF,s),Plan.point(-Plan.HALF,s1),Vector3(-outer,Plan.point(-Plan.HALF,s1).y-4.0,s1),SCENIC_GROUND)
		city.scenic_quad(Plan.point(Plan.HALF,s),Vector3(outer,Plan.point(Plan.HALF,s).y-4.0,s),Vector3(outer,Plan.point(Plan.HALF,s1).y-4.0,s1),Plan.point(Plan.HALF,s1),SCENIC_GROUND)
		scenic_silhouette(Vector3((s+s1)*0.5,Plan.point((s+s1)*0.5,-Plan.HALF).y-2.0,-1220.0),70.0,rng.randf_range(26.0,68.0),140.0)
		scenic_silhouette(Vector3((s+s1)*0.5,Plan.point((s+s1)*0.5,Plan.HALF).y-2.0,1220.0),70.0,rng.randf_range(34.0,82.0),140.0)
		scenic_silhouette(Vector3(-1220.0,Plan.point(-Plan.HALF,(s+s1)*0.5).y-2.0,(s+s1)*0.5),140.0,rng.randf_range(24.0,62.0),70.0)
		scenic_silhouette(Vector3(1220.0,Plan.point(Plan.HALF,(s+s1)*0.5).y-2.0,(s+s1)*0.5),140.0,rng.randf_range(24.0,62.0),70.0)
		s = s1
	for sx in [-1.0,1.0]:
		for sz in [-1.0,1.0]:
			var corner := Plan.point(sx*Plan.HALF,sz*Plan.HALF)
			var y := corner.y-4.0
			var p0 := corner
			var p1 := Vector3(sx*outer,y,sz*Plan.HALF)
			var p2 := Vector3(sx*outer,y,sz*outer)
			var p3 := Vector3(sx*Plan.HALF,y,sz*outer)
			if sx*sz>0:
				city.scenic_quad(p0,p1,p2,p3,SCENIC_GROUND)
			else:
				city.scenic_quad(p0,p3,p2,p1,SCENIC_GROUND)

func scenic_silhouette(center: Vector3,w: float,h: float,l: float) -> void:
	var tint: Color = SCENIC_MASS[rng.randi_range(0,SCENIC_MASS.size()-1)]
	var hw := w*0.5
	var hl := l*0.5
	var pts := [
		center+Vector3(-hw,0,-hl),
		center+Vector3(hw,0,-hl),
		center+Vector3(hw,0,hl),
		center+Vector3(-hw,0,hl)
	]
	var up := Vector3.UP*h
	city.scenic_quad(pts[0]+up,pts[1]+up,pts[2]+up,pts[3]+up,tint)
	for i in 4:
		var j := (i+1)%4
		city.scenic_quad(pts[i],pts[j],pts[j]+up,pts[i]+up,tint)
