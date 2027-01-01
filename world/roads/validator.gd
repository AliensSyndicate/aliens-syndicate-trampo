extends RefCounted
# RoadNetworkValidator: says whether the road network may be used, and where it may
# not. The first two parts read the graph and its heights, before any geometry. The
# third reads the triangles. The last one asks the physics of the running game, so
# it finds what a wheel would find; tests/roads.gd runs it on the phone.
const Network = preload("network.gd")
const Planner = preload("planner.gd")
const Relief = preload("relief.gd")
const Atlas = preload("atlas.gd")
const Plan = preload("../city_plan.gd")
const ERROR := "erro"
const REVIEW := "revisao"
# May be changed before a check runs.
var limits := {
	"nos_proximos":14.0,
	"angulo_minimo":30.0,
	"trecho_minimo":30.0,
	"rampa_folga":0.002,
	"altura_livre":6.5,
	"degrau":0.05,
	"desvio":0.10,
	"desvio_rampa":0.20,
	"normal_minima":0.97,
	"passo":3.0,
	"grade":10.0,
	"circuito_da_borda":60.0,
	"rotas_minimas":2,
	"raio_minimo":15.0,
	"largada_inclinacao":0.03,
	"largada_saidas":6,
	"salto_inclinacao":0.205,
	"salto_pouso":0.055,
}
# What was looked at: check to number of samples.
var looked := {}
# What is wrong: check, severity, id, place, text.
var found: Array[Dictionary] = []

func see(check: String,count := 1) -> void:
	looked[check] = looked.get(check,0)+count

func say(check: String,id: Variant,at: Variant,text: String,severity := ERROR) -> void:
	found.append({"check":check,"severity":severity,"id":str(id),"at":at,"text":text})

func errors() -> int:
	return found.filter(func(f): return f.severity==ERROR).size()

func report() -> String:
	var lines := []
	for check: String in looked:
		var mine := found.filter(func(f): return f.check==check)
		var bad := mine.filter(func(f): return f.severity==ERROR).size()
		lines.append("  %s %s: %d verificados, %d erros, %d para revisar" % ["ok  " if bad==0 else "ERRO",check,looked[check],bad,mine.size()-bad])
		for f: Dictionary in mine.slice(0,6):
			lines.append("       [%s] %s em %s: %s" % [f.severity,f.id,f.at,f.text])
	return "\n".join(lines)

# --- 1. the graph -----------------------------------------------------------

func graph(net: Network) -> void:
	for part: Array in [["rede",net.everything],["rede no solo",net.on_ground]]:
		var sets := net.components(part[1])
		see(part[0]+": componentes",sets.size())
		for s: Array in sets.slice(1):
			say(part[0]+": componentes",s[0],net.nodes[s[0]].at,"%d nós separados do resto" % s.size())
		see(part[0]+": vias sem saída",net.nodes.size())
		for n: int in net.terminals(part[1]):
			say(part[0]+": vias sem saída",n,net.nodes[n].at,"um só acesso")
		var weak := net.weak(part[1])
		see(part[0]+": acesso único (pontes do grafo)",net.edges.size())
		for i: int in weak.bridges:
			say(part[0]+": acesso único (pontes do grafo)",i,net.nodes[net.edges[i].from].at,net.edges[i].name+" é a única ligação de uma região")
		see(part[0]+": pontos de articulação",net.nodes.size())
		for n: int in weak.joints:
			say(part[0]+": pontos de articulação",n,net.nodes[n].at,"uma região depende deste nó",REVIEW)
		see(part[0]+": mão única",net.edges.filter(func(e): return e.oneway).size())
		for n: int in net.one_way_traps(part[1]):
			say(part[0]+": mão única",n,net.nodes[n].at,"não se chega ou não se sai respeitando os sentidos")
	see("nós duplicados",net.nodes.size())
	for a in net.nodes:
		for b in net.nodes.slice(a.id+1):
			if a.level==b.level and a.at.distance_to(b.at)<limits.nos_proximos:
				say("nós duplicados","%d e %d" % [a.id,b.id],a.at,"a %.1f m um do outro" % a.at.distance_to(b.at))
	see("segmentos",net.edges.size())
	var pairs := {}
	for e in net.edges:
		var size := Network.length(e)
		if size<limits.trecho_minimo and e.structure=="solo":
			say("segmentos",e.id,net.nodes[e.from].at,"%s com só %.0f m" % [e.name,size])
		if e.from==e.to:
			say("segmentos",e.id,net.nodes[e.from].at,"começa e termina no mesmo nó")
		var key := Vector2i(mini(e.from,e.to),maxi(e.from,e.to))
		for other: Dictionary in pairs.get(key,[]):
			var middle: Vector3 = e.path[e.path.size()/2]
			if Planner.measure(Planner.flat(other),Vector2(middle.x,middle.z)).y<8:
				say("segmentos","%d e %d" % [e.id,other.id],net.nodes[e.from].at,"o mesmo trecho duas vezes")
		pairs.get_or_add(key,[]).append(e)
	see("referências",net.edges.size())
	for e in net.edges:
		for end: Array in [[e.from,e.path[0]],[e.to,e.path[-1]]]:
			var n: Dictionary = net.nodes[end[0]]
			if not n.edges.has(e.id) or n.at.distance_to(Vector2(end[1].x,end[1].z))>0.02 or absf(n.y-end[1].y)>0.02:
				say("referências",e.id,n.at,"%s não chega ao nó %d" % [e.name,n.id])
	crossings(net)
	see("ângulos nos cruzamentos",net.nodes.size())
	for n in net.nodes:
		var ways := Array(n.edges).filter(func(i): return net.edges[i].level==0 or n.edges.size()<3).map(func(i): return net.heading(net.edges[i],n.id).angle())
		ways.sort()
		for i in ways.size():
			var gap := rad_to_deg(fposmod(ways[(i+1)%ways.size()]-ways[i],TAU))
			if gap<limits.angulo_minimo and ways.size()>1:
				say("ângulos nos cruzamentos",n.id,n.at,"duas vias a %.0f graus" % gap)
	var loop := net.outer_loop()
	see("circuito periférico",loop.size())
	var inside := {}
	for i: int in loop:
		for n: int in [net.edges[i].from,net.edges[i].to]:
			for k: int in net.nodes[n].edges:
				if not loop.has(k):
					inside[k] = true
	var once := {}
	for i: int in loop:
		once[i] = true
	if loop.is_empty() or once.size()!=loop.size():
		say("circuito periférico","-",Vector2.ZERO,"não fecha")
	# With a gap at the edge the way around still closes, but through the inside.
	var edge := Plan.PLAYABLE_BOUNDS
	for i: int in loop:
		for p: Vector3 in net.edges[i].path:
			if minf(minf(p.x-edge.position.x,edge.end.x-p.x),minf(p.z-edge.position.y,edge.end.y-p.z))>limits.circuito_da_borda:
				say("circuito periférico",i,p,net.edges[i].name+" não acompanha a borda da cidade")
				break
	see("ligações do circuito com o centro",inside.size())
	see("limites da cidade",net.edges.size())
	for e in net.edges:
		var half: float = e.width/2+e.walk
		var ends := [net.nodes[e.from].at,net.nodes[e.to].at]
		for p: Vector3 in e.path:
			var at := Vector2(p.x,p.z)
			# A street that is wider than the ring ends in the middle of it.
			var near := ends.any(func(n): return n.distance_to(at)<=half)
			if not Plan.PLAYABLE_BOUNDS.grow(-(minf(half,11) if near else half)+0.5).has_point(at):
				say("limites da cidade",e.id,Vector2(p.x,p.z),e.name+" sai do perímetro")
				break
	see("pontos turísticos",Plan.PLACES.size())
	for place: Array in Plan.PLACES:
		var at := Vector2(place[2],place[3])
		var ways := {}
		for e in net.edges:
			if e.level==0:
				var m := Planner.measure(Planner.flat(e),at)
				if m.y<maxf(place[4],place[5])/2+80:
					ways[e.id] = true
		if ways.size()<2:
			say("pontos turísticos",place[0],at,"só %d vias por perto" % ways.size())

# What describe() wrote, and what follows from it: numbers of the streets, curves,
# ways from one district to another, the square where a match begins and the slopes
# that end in a break.
func details(net: Network) -> void:
	see("identidade das vias",net.streets.size())
	var names := {}
	var owners := {}
	for i in net.streets.size():
		var s := net.streets[i]
		if s.id!=i or names.has(s.name):
			say("identidade das vias",s.id,Vector2.ZERO,"%s com número ou nome repetido" % s.name)
		names[s.name] = true
		for id: int in s.edges:
			if owners.has(id) or id>=net.edges.size() or net.edges[id].name!=s.name:
				say("identidade das vias",s.id,Vector2.ZERO,"%s tem um trecho que não é dela" % s.name)
			owners[id] = i
	see("dados dos trechos",net.edges.size())
	see("raio das curvas",net.edges.size())
	for e in net.edges:
		var at: Vector2 = net.nodes[e.from].at
		if not e.has_all(["street","bend","rise","low","high","cars","people"]) or owners.get(e.id,-1)!=e.get("street",-2):
			say("dados dos trechos",e.id,at,"%s sem todos os dados" % e.name)
			continue
		if e.lanes<1 or e.width/e.lanes<2.9 or e.width/e.lanes>6 or e.walk<0 or e.low>e.high or e.cars<=0 or e.people<0:
			say("dados dos trechos",e.id,at,"%s: %d faixas em %.1f m, de %.1f a %.1f m, trânsito %.1f, pedestres %.1f" % [e.name,e.lanes,e.width,e.low,e.high,e.cars,e.people])
		if e.bend>0 and e.bend<limits.raio_minimo:
			say("raio das curvas",e.id,at,"%s: %.0f m" % [e.name,e.bend])
	var places := {}
	for name: String in Plan.DISTRICTS:
		places[name] = net.nearest(Plan.DISTRICTS[name])
	var titles := places.keys()
	see("rotas entre regiões",0)
	for i in titles.size():
		for j in range(i+1,titles.size()):
			if places[titles[i]]==places[titles[j]]:
				continue
			see("rotas entre regiões")
			var ways := net.routes(places[titles[i]],places[titles[j]],limits.rotas_minimas)
			if ways<limits.rotas_minimas:
				say("rotas entre regiões",places[titles[i]],net.nodes[places[titles[i]]].at,"só %d de %s a %s" % [ways,titles[i],titles[j]])
	var area: Rect2 = Plan.START_AREA
	# The cars begin in a circle: the corners of the square do not count.
	see("largada na Praça da Sé",25)
	for i in 3:
		for j in (1 if i==0 else 12):
			var p := area.get_center()+Vector2.RIGHT.rotated(TAU*j/12)*minf(area.size.x,area.size.y)/4*i
			var tilt := Relief.slope(p.x,p.y).length()
			if tilt>limits.largada_inclinacao:
				say("largada na Praça da Sé","-",p,"o chão sobe %.1f%%" % (tilt*100))
	var out := 0
	for n in net.nodes:
		if n.level==0 and area.grow(30).has_point(n.at):
			for id: int in n.edges:
				out += int(not area.grow(30).has_point(net.nodes[Network.other(net.edges[id],n.id)].at))
	see("saídas da Praça da Sé",out)
	if out<limits.largada_saidas:
		say("saídas da Praça da Sé","-",Vector2.ZERO,"só %d" % out)
	see("ladeiras com salto",net.brows.size())
	for b in net.brows:
		var level := 0.0
		for d in range(4,int(Atlas.BROW)-1,3):
			level = maxf(level,absf(Relief.slope(b.place.x+b.way.x*d,b.place.y+b.way.y*d).dot(b.way)))
		if b.down> -limits.salto_inclinacao or level>limits.salto_pouso:
			say("ladeiras com salto",b.edge,b.place,"%s: sobe %.1f%% até a quebra e o pouso tem até %.1f%%" % [b.street,-b.down*100,level*100])

# Places for crossings, stop lines and lights, once there is a mesh: one set for each
# street that arrives at a junction, the lights on the sidewalk.
func reference_points(net: Network) -> void:
	see("pontos de referência",0)
	for n in net.nodes:
		if n.level!=0:
			continue
		var ways := {}
		for a: Dictionary in n.get("arms",[]):
			see("pontos de referência")
			ways[a.edge] = true
			var e := net.edges[a.edge]
			if a.into!=(not e.oneway or e.to==n.id):
				say("pontos de referência",n.id,n.at,"%s no sentido errado" % e.name)
			var width: float = Vector2(a.crossing[0].x-a.crossing[1].x,a.crossing[0].z-a.crossing[1].z).length()
			var road := Planner.measure(Planner.flat(e),Vector2(a.signal.x,a.signal.z)).y
			if absf(width-e.width)>1.2 or not a.ramp and (road<e.width/2 or road>e.width/2+e.walk) or Planner.measure(Planner.flat(e),Vector2(a.stop.x,a.stop.z)).y>e.width/2:
				say("pontos de referência",n.id,n.at,"%s: travessia de %.1f m, semáforo a %.1f m do eixo" % [e.name,width,road])
		for id: int in n.edges:
			if not ways.has(id):
				say("pontos de referência",n.id,n.at,"%s sem pontos" % net.edges[id].name)

# Roads of one level that touch where there is no junction.
func crossings(net: Network) -> void:
	see("cruzamentos sem conexão",net.edges.size())
	see("sobreposição de vias",net.edges.size())
	var lines := net.edges.map(func(e): return Planner.flat(e))
	var boxes := []
	for line: PackedVector2Array in lines:
		var box := Rect2(line[0],Vector2.ZERO)
		for p in line:
			box = box.expand(p)
		boxes.append(box)
	for a in net.edges:
		for b in net.edges.slice(a.id+1):
			# Streets, open cuts and banks share the ground; the rest does not.
			var ground: Array = ["solo","corte","aterro"]
			var same: bool = ground.has(a.structure) and ground.has(b.structure) or a.structure==b.structure
			var need: float = (a.width+b.width)/2
			if not same or not boxes[a.id].grow(need).intersects(boxes[b.id]):
				continue
			var shared := []
			for n: int in [a.from,a.to]:
				if n==b.from or n==b.to:
					shared.append(net.nodes[n].at)
			for i in lines[a.id].size()-1:
				for j in lines[b.id].size()-1:
					var p: Variant = Geometry2D.segment_intersects_segment(lines[a.id][i],lines[a.id][i+1],lines[b.id][j],lines[b.id][j+1])
					if p!=null and not shared.any(func(s): return s.distance_to(p)<1):
						say("cruzamentos sem conexão","%d e %d" % [a.id,b.id],p,"%s e %s se cruzam no mesmo nível" % [a.name,b.name])
			for p: Vector2 in lines[a.id]:
				var m := Planner.measure(lines[b.id],p)
				if m.y<need and not shared.any(func(s): return s.distance_to(p)<need*1.9+8):
					say("sobreposição de vias","%d e %d" % [a.id,b.id],p,"%s e %s a %.1f m" % [a.name,b.name,m.y])
					break

# --- 2. heights -------------------------------------------------------------

func heights(net: Network) -> void:
	see("inclinação",0)
	see("curvas verticais",0)
	see("altura livre",0)
	see("cobertura dos túneis",0)
	for e in net.edges:
		var path: PackedVector3Array = e.path
		var worst := 0.0
		var where := 0
		see("inclinação",path.size()-1)
		for i in path.size()-1:
			var rise := absf(path[i+1].y-path[i].y)/Vector2(path[i+1].x-path[i].x,path[i+1].z-path[i].z).length()
			if rise>worst:
				worst = rise
				where = i
		if worst>e.limit+limits.rampa_folga:
			say("inclinação",e.id,path[where],"%s sobe %.1f%%, com limite de %.1f%%" % [e.name,worst*100,e.limit*100])
		see("curvas verticais",maxi(0,path.size()-2))
		for i in range(1,path.size()-1):
			var a := Vector2(path[i].x-path[i-1].x,path[i].z-path[i-1].z).length()
			var b := Vector2(path[i+1].x-path[i].x,path[i+1].z-path[i].z).length()
			var bend := absf((path[i+1].y-path[i].y)/b-(path[i].y-path[i-1].y)/a)*2/(a+b)
			if bend*e.crest>2 and not net.brows.any(func(b): return b.place.distance_to(Vector2(path[i].x,path[i].z))<Atlas.BROW+Atlas.RUN+22):
				say("curvas verticais",e.id,path[i],"%s: raio de %.0f m, com meta de %.0f m" % [e.name,1/bend,e.crest],REVIEW)
				break
		for o: Dictionary in e.over:
			see("altura livre")
			var mine := level_at(e,o.place)
			var low := INF
			# The other road may have been cut into stretches since.
			for q in net.edges:
				if q.name==net.edges[mini(o.edge,net.edges.size()-1)].name or q.level==0 or q.level!=e.level:
					var m := Planner.measure(Planner.flat(q),o.place)
					if m.y<2:
						low = minf(low,absf(level_at(q,o.place)-mine)-0.8)
			if low<limits.altura_livre-0.02:
				say("altura livre",e.id,o.place,"%s: %.2f m" % [e.name,low])
		if e.structure=="tunel":
			for p: Vector3 in path:
				see("cobertura dos túneis")
				if Relief.height(p.x,p.z)-p.y<limits.altura_livre+0.6:
					say("cobertura dos túneis",e.id,p,"%s: só %.2f m até o chão de cima" % [e.name,Relief.height(p.x,p.z)-p.y])
	see("altitude nos nós",net.nodes.size())
	for n in net.nodes:
		for i: int in n.edges:
			var e := net.edges[i]
			var y: float = e.path[0].y if e.from==n.id else e.path[-1].y
			if absf(y-n.y)>0.02:
				say("altitude nos nós",n.id,n.at,"%s chega %.2f m fora" % [e.name,y-n.y])

static func level_at(e: Dictionary,p: Vector2) -> float:
	var path: PackedVector3Array = e.path
	var best := INF
	var y := 0.0
	for i in path.size()-1:
		var a := Vector2(path[i].x,path[i].z)
		var b := Vector2(path[i+1].x,path[i+1].z)
		var q := Geometry2D.get_closest_point_to_segment(p,a,b)
		if q.distance_to(p)<best:
			best = q.distance_to(p)
			y = lerpf(path[i].y,path[i+1].y,a.distance_to(q)/maxf(a.distance_to(b),0.001))
	return y

# --- 3. the triangles -------------------------------------------------------

# Every side of every triangle on the ground has to have a neighbour, except along
# the ramps and at the foot of the last buildings. Then there is no hole, no step
# and nothing on top of anything else, anywhere.
func surface(ground: PackedVector3Array,limit_lines: Array,area: float) -> void:
	see("buracos na malha",ground.size())
	see("faces sobrepostas",ground.size()/3)
	var sides := {}
	var sum := 0.0
	for i in range(0,ground.size(),3):
		var t := [ground[i],ground[i+1],ground[i+2]]
		sum += absf(Vector2(t[1].x-t[0].x,t[1].z-t[0].z).cross(Vector2(t[2].x-t[0].x,t[2].z-t[0].z)))/2
		for k in 3:
			var key := [spot(t[k]),spot(t[(k+1)%3])]
			if sides.has(key):
				say("faces sobrepostas",i/3,t[k],"o mesmo lado duas vezes")
			sides[key] = true
	var free := {}
	for line: PackedVector2Array in limit_lines:
		for i in line.size():
			free[Vector2i((line[i]*1000).round())] = true
	for key: Array in sides:
		if not sides.has([key[1],key[0]]):
			var a := Vector2i(key[0].x,key[0].z)
			var b := Vector2i(key[1].x,key[1].z)
			if not (free.has(a) and free.has(b)):
				say("buracos na malha","-",Vector3(key[0])/1000,"lado sem vizinho")
	see("área da malha")
	if absf(sum-area)>5:
		say("área da malha","-",Vector2.ZERO,"%.0f m2 em vez de %.0f m2" % [sum,area])

static func spot(p: Vector3) -> Vector3i:
	return Vector3i((p*1000).round())

# --- 4. what the wheels find ------------------------------------------------

var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()

func cast(from: Vector3,to: Vector3) -> Dictionary:
	ray.collision_mask = 1
	ray.from = from
	ray.to = to
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		# Exactly between two triangles a ray may slip through; a wheel does not.
		ray.from += Vector3(0.006,0,0.004)
		ray.to += Vector3(0.006,0,0.004)
		hit = space.intersect_ray(ray)
	return hit

# One edge at a time, so that a phone can do a few per frame.
func drive_over(net: Network,e: Dictionary) -> void:
	var line := Planner.flat(e)
	var path: PackedVector3Array = e.path
	var whole := Planner.total(line)
	var count := maxi(1,ceili(whole/limits.passo))
	var ground: bool = e.structure=="solo"
	var half: float = e.width/2
	var before := {}
	for k in count+1:
		var d := whole*k/count
		var p := Planner.at(line,d)
		var u := (Planner.at(line,minf(d+0.5,whole))-Planner.at(line,maxf(d-0.5,0))).normalized()
		var side := u.orthogonal()
		var y := level_at(e,p)
		# How far from the junctions on the ground where a ramp begins. The other end
		# of a ramp, and both ends of a deck or a tunnel, get no allowance at all.
		var free := INF
		if net.nodes[e.from].level==0 and net.nodes[e.from].edges.size()>2:
			free = d
		if net.nodes[e.to].level==0 and net.nodes[e.to].edges.size()>2:
			free = minf(free,whole-d)
		var near := free<(26 if ground else 40)
		for f: float in [-0.92,-0.5,0.0,0.5,0.92]:
			# The rounded corners of a junction may begin a little before its middle.
			var q := p+side*half*(f if minf(d,whole-d)>16 else f*0.88)
			var want := Relief.height(q.x,q.y) if ground else y
			# Out of a junction, a ramp still leans with the ground.
			var other := lerpf(Relief.height(q.x,q.y),want,smoothstep(24,40,free)) if near else want
			see("pista: chão sob as rodas")
			var hit := cast(Vector3(q.x,want+limits.altura_livre-0.15,q.y),Vector3(q.x,want-3,q.y))
			if hit.is_empty():
				say("pista: chão sob as rodas",e.id,Vector3(q.x,want,q.y),e.name+": não há chão")
				before.erase(f)
				continue
			var off: float = hit.position.y-clampf(hit.position.y,minf(want,other),maxf(want,other))
			var slack: float = limits.desvio if ground or not near else limits.desvio_rampa
			see("pista: nada no caminho")
			if off>slack:
				say("pista: nada no caminho",e.id,hit.position,"%s: algo %.2f m acima da pista" % [e.name,off])
			elif off<-slack:
				say("pista: chão sob as rodas",e.id,hit.position,"%s: a pista está %.2f m abaixo" % [e.name,-off])
			elif hit.normal.y<limits.normal_minima:
				say("pista: chão sob as rodas",e.id,hit.position,"%s: chão inclinado demais, %.2f" % [e.name,hit.normal.y])
			see("pista: degraus")
			if before.has(f):
				var step: float = absf(hit.position.y-before[f].y)-Vector2(hit.position.x-before[f].x,hit.position.z-before[f].z).length()*(e.limit+(0.03 if ground or not near else 0.05))
				if step>limits.degrau:
					say("pista: degraus",e.id,hit.position,"%s: degrau de %.2f m" % [e.name,step])
			before[f] = hit.position
		for f: float in [-1.0,1.0]:
			if ground:
				if minf(d,whole-d)<30:
					continue
				var q: Vector2 = p+side*f*(half+e.walk*0.6)
				var want := Relief.height(q.x,q.y)+preload("paving.gd").KERB
				see("calçadas")
				var hit := cast(Vector3(q.x,want+2.5,q.y),Vector3(q.x,want-2,q.y))
				if hit.is_empty() or absf(hit.position.y-want)>limits.desvio:
					say("calçadas",e.id,Vector3(q.x,want,q.y),"%s: calçada %s" % [e.name,"sem chão" if hit.is_empty() else "a %.2f m" % (hit.position.y-want)])
			elif d>3 and d<whole-3 or e.structure in ["tunel","viaduto"]:
				see("guarda-corpos e paredes")
				var from := Vector3(p.x,y+0.7,p.y)
				var hit := cast(from,from+Vector3(side.x,0,side.y)*f*(half+1.5))
				# At the mouth of a ramp the ground beside it is as high as the road.
				if hit.is_empty() and free>26:
					say("guarda-corpos e paredes",e.id,from,e.name+": lateral aberta")

func junction(net: Network,n: Dictionary) -> void:
	if n.level!=0:
		return
	see("cruzamentos: superfície",0)
	# Not on the kerb across from the end of a narrow street.
	var most := INF
	for i: int in n.edges:
		most = minf(most,net.edges[i].width/2-0.3)
	for ring: float in [0.0,2.5,minf(5.0,most)]:
		for k in (1 if ring==0 else 8):
			var q: Vector2 = n.at+Vector2.RIGHT.rotated(TAU*k/8)*ring
			var want := Relief.height(q.x,q.y)
			see("cruzamentos: superfície")
			var hit := cast(Vector3(q.x,want+limits.altura_livre-0.15,q.y),Vector3(q.x,want-3,q.y))
			if hit.is_empty() or absf(hit.position.y-want)>limits.desvio+0.1 or hit.normal.y<limits.normal_minima:
				say("cruzamentos: superfície",n.id,Vector3(q.x,want,q.y),"não há chão" if hit.is_empty() else "%.2f m fora" % (hit.position.y-want))

# A line of the whole city, from above: something solid under every point.
func row(net: Network,z: float) -> void:
	var outline: PackedVector2Array = net.blocks.filter(func(b): return b.outside)[0].outline
	var x: float = Plan.PLAYABLE_BOUNDS.position.x+2
	while x<Plan.PLAYABLE_BOUNDS.end.x-1:
		if not Geometry2D.is_point_in_polygon(Vector2(x,z),outline):
			x += limits.grade
			continue
		see("buracos na cidade")
		if cast(Vector3(x,260,z),Vector3(x,-60,z)).is_empty():
			say("buracos na cidade","-",Vector2(x,z),"nada sólido")
		x += limits.grade

# From the ring outwards there is always a wall.
func closed(net: Network) -> void:
	var loop := net.outer_loop()
	for i: int in loop:
		var e := net.edges[i]
		var line := Planner.flat(e)
		var whole := Planner.total(line)
		var d := 0.0
		while d<whole:
			var p := Planner.at(line,d)
			var u := (Planner.at(line,minf(d+0.5,whole))-Planner.at(line,maxf(d-0.5,0))).normalized().orthogonal()
			if u.dot(p)<0:
				u = -u
			for high: float in [0.8,2.5]:
				see("perímetro fechado")
				var from := Vector3(p.x,Relief.height(p.x,p.y)+high,p.y)
				if cast(from,from+Vector3(u.x,0,u.y)*(e.width/2+e.walk+3)).is_empty():
					say("perímetro fechado",e.id,from,e.name+": abertura para fora")
			d += 2.0
