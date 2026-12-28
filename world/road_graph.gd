extends RefCounted
const Plan = preload("city_plan.gd")
const SPData = preload("sp_osm_data.gd")

# Grafo lógico e geométrico oficial do Centro de São Paulo (OpenStreetMap).
var nodes: Array[Dictionary] = []
var edges: Array[Dictionary] = []
var adjacency: Dictionary[int,Array] = {}

static func build() -> RefCounted:
	var g := new()
	g._populate()
	return g

func _populate() -> void:
	var raw_nodes: Array = SPData.NODES
	for i in raw_nodes.size():
		var rn: Array = raw_nodes[i]
		var gx := float(rn[0])
		var gz := float(rn[1])
		var lv := int(rn[2])
		var p := Plan.along_level(gx,gz,lv)
		nodes.append({
			"id":i,
			"grid":Vector2(gx,gz),
			"pos":p,
			"level":lv,
			"district":Plan.nearest_district(p),
			"sector":Plan.sector(p)
		})
		adjacency[i] = []

	var raw_edges: Array = SPData.EDGES
	for i in raw_edges.size():
		var re: Array = raw_edges[i]
		var u := int(re[0])
		var v := int(re[1])
		var name := String(re[2])
		var width := float(re[3])
		var lv := int(re[4])
		var pu: Vector3 = nodes[u].pos
		var pv: Vector3 = nodes[v].pos
		edges.append({
			"id":i,
			"from":u,
			"to":v,
			"road_name":name,
			"width":width,
			"level":lv,
			"length":pu.distance_to(pv)
		})
		adjacency[u].append(i)
		adjacency[v].append(i)

func nearest_node(pos: Vector3,level := 0) -> int:
	var best := -1
	var best_d2 := INF
	for n in nodes:
		if n.level != level:
			continue
		var d2 := pos.distance_squared_to(n.pos)
		if d2 < best_d2:
			best_d2 = d2
			best = n.id
	return best

func validate() -> Dictionary:
	var visited := {}
	if not nodes.is_empty():
		var q: Array[int] = [0]
		visited[0] = true
		while not q.is_empty():
			var u: int = q.pop_front()
			for eid: int in adjacency[u]:
				var e := edges[eid]
				var v: int = e.to if e.from == u else e.from
				if not visited.has(v):
					visited[v] = true
					q.append(v)
	var out_of_bounds := 0
	for n in nodes:
		if not Plan.PLAYABLE_BOUNDS.grow(1.0).has_point(n.grid):
			out_of_bounds += 1
	var isolated_districts: Array[String] = []
	for title: String in Plan.DISTRICTS:
		var c: Vector2 = Plan.DISTRICTS[title]
		var nid := nearest_node(Plan.point(c.x,c.y),0)
		if nid < 0 or not visited.has(nid):
			isolated_districts.append(title)
	var tunnels := 0
	var bridges := 0
	for e in edges:
		if e.level < 0:
			tunnels += 1
		elif e.level > 0:
			bridges += 1
	return {
		"node_count":nodes.size(),
		"edge_count":edges.size(),
		"connected_nodes":visited.size(),
		"disconnected_nodes":nodes.size()-visited.size(),
		"out_of_bounds":out_of_bounds,
		"isolated_districts":isolated_districts,
		"tunnels":tunnels,
		"bridges":bridges,
		"ok":visited.size()==nodes.size() and out_of_bounds==0 and isolated_districts.is_empty()
	}
