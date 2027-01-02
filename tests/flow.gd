class_name TestFlow
extends SceneTree
# Traffic on the real streets, in places as different as the avenue where the
# match starts and the tightest junctions of the old centre: nobody touches,
# nobody runs a red light, queues form and dissolve, and nothing seizes up.
const Phone = preload("phone.gd")
const Traffic = preload("../world/traffic.gd")
const Streets = preload("../world/streets.gd")
const Network = preload("../world/roads/network.gd")
const Plan = preload("../world/city_plan.gd")
const Soil = preload("../world/soil.gd")
const PLACES := [Vector2(-470,690),Vector2(-556,-141),Vector2(-624,-205),Vector2(-500,340),Vector2(117,-261),Vector2(114,321),
	Vector2(-439,-429),Vector2(411,395),Vector2(319,47),Vector2(-690,20),Vector2(-302,592),Vector2(340,500),
	# Over and under the ground, and among the shops of the Rua 25 de Março.
	Vector2(-350,372),Vector2(-305,-60),Vector2(205,-190),
	# Both layers of the Paulista and Viaduto do Chá crossings.
	Vector2(-144,704),Vector2(-91,202),Vector2(-91,202),Vector2(-144,704)]
const SECONDS := 100
var failed := false
var touching := {}
var reds := 0
var queues := 0
var waited := 0
var resumed := 0
var changes := 0
var slowest := INF
var stuck := 0.0
# How much each street is meant to have -> [vehicles seen, metres of lane], and more.
var crowds := {}
var paces := {}
var parked := 0
var buses := {}
var decks := {}
var squeezed := 0
# Up close, and beyond a hundred metres, where a vehicle is one point of its lane.
var leap := [0.0,0.0]
var spin := [0.0,0.0]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",label," ",detail)
	failed = failed or not ok

func run() -> void:
	Soil.guess = func(x: float,z: float) -> float: return Plan.point(x,z).y
	var t := Traffic.new()
	t.settle_in(Streets.open(load(Network.HERE)))
	root.add_child(t)
	# The places are shared by two runs.
	var args := Phone.words()
	for i in PLACES.size():
		if i%2==int("--odd" in args):
			live(t,PLACES[i])
	var share := 0.5
	check(touching.is_empty(),"vehicles never touch",touching)
	check(reds==0,"no red crossings",reds)
	check(queues>20 and waited>100*share,"queues form at the lights",[queues,waited])
	check(resumed>waited*0.7,"and move on when they open",resumed)
	check(changes>40*share,"lane changes",changes)
	# So many share the streets that queues are long, but they always move.
	check(slowest>2.2,"traffic keeps moving everywhere","%.1f m/s in the slowest place" % slowest)
	check(stuck<90,"nobody waits for ever","%.0f s" % stuck)
	# What each region is meant to have, GDD 12.3.1.
	var seen := {}
	for part: float in crowds:
		seen[part] = snappedf(crowds[part][0]/crowds[part][1]*1000,0.1)
	var busy: float = seen.get(1.0,0.0)
	var quiet := 0.0
	var room := 0.0
	for part: float in crowds:
		if part<=0.35:
			quiet += crowds[part][0]
			room += crowds[part][1]
	check(busy>quiet/room*1000*1.6,"avenues have far more traffic than quiet streets, per km of lane",seen)
	check(parked>=5,"some are parked",parked)
	check(not buses.is_empty() and buses.keys().filter(func(w): return w.half<5.5).size()<=buses.size()*0.15,"buses keep to the wide streets",buses.size())
	var slow: Array = paces.get("Rua Vinte e Cinco de Março",[0.0,0])
	if slow[1]>0:
		check(slow[1]>200 and slow[0]/slow[1]<3.2 and paces.most<=3.4,"slow going in the Rua 25 de Março","%.1f m/s, at most %.1f" % [slow[0]/slow[1],paces.most])
	# The current street graph has two named deck roads, one in each direction.
	var elevated := {}
	for way in t.streets.ways:
		if way.busy and not way.deck.is_empty():
			elevated[way.title] = true
	check(elevated.size()>=2 and elevated.keys().all(func(title): return decks.has(title)),"traffic on every tunnel and viaduct in the street graph",decks)
	check(squeezed==0,"never more than half of what the map of 4 km² had",squeezed)
	check(leap[0]<0.35 and spin[0]<4.5 and leap[1]<0.6 and spin[1]<6,"smooth paths","leap %.2f m, %.1f rad/s; in the distance %.2f m, %.1f rad/s" % [leap[0],spin[0],leap[1],spin[1]])
	quit(int(failed))

func live(t: Traffic,place: Vector2) -> void:
	t.anchor = place
	t.look_from(Vector3.ZERO)
	t.reset()
	# At the edge of the map there are fewer streets.
	var about: int = t.vehicles.filter(func(npc): return npc.way!=null).size()
	check(about>=t.quota[0]-6,"as many vehicles as planned around %s" % place,[about,t.quota[0]])
	var fps := 60 if "--60" in Phone.words() else 30
	var dt := 1.0/fps
	var last := {}
	var line := {}
	var travelled := 0.0
	for tick in SECONDS*fps:
		t.lights.step(dt)
		t.flow.focus = place
		t.flow.advance(dt,t.lights)
		exclusive(t.lights.states)
		var standing := {}
		for npc in t.flow.cars:
			# In the distance they take turns.
			var its_turn: bool = npc.done==t.flow.tick
			if its_turn:
				npc.next_slot = t.flow.slot(npc)
			var before: Array = last.get(npc,[])
			if not its_turn and not before.is_empty():
				continue
			if not before.is_empty():
				var moved: float = npc.next_slot.origin.distance_to(before[0].origin)
				travelled += moved
				var far := int(npc.tier==2)
				leap[far] = maxf(leap[far],moved-npc.cruise*npc.lapse)
				var turned := absf(npc.next_slot.basis.z.signed_angle_to(before[0].basis.z,Vector3.UP))/npc.lapse
				if turned>4 and OS.has_environment("DETAIL"):
					print("  %.1f rad/s on %s, turn %s, %.1f long at %.1f m/s, at %.1f, yaw %.2f" % [turned,npc.way.title,npc.turn.id if npc.turn else -1,npc.size.z,npc.cruise,npc.distance,npc.yaw])
				spin[far] = maxf(spin[far],turned)
				# From behind the line into the junction.
				if npc.committed and not before[1] and before[2]==npc.way and npc.way.light>=0 and t.lights.look(npc.way.light)==0:
					reds += 1
			last[npc] = [npc.next_slot,npc.committed or npc.turn!=null,npc.way]
			stuck = maxf(stuck,npc.still)
			if OS.has_environment("DETAIL") and npc.still>55 and npc.still<55+dt:
				report(t,npc,place)
			if npc.cruise<0.05 and not npc.turn and npc.way.light>=0:
				standing[npc.way] = standing.get(npc.way,0)+1
				if t.flow.gap_to_stop(npc)<0.5 and not line.has(npc):
					line[npc] = npc.way
					waited += 1
			if line.has(npc) and (npc.turn or npc.way!=line[npc]):
				line.erase(npc)
				resumed += 1
		if tick%fps==0:
			tally(t,place)
			queues += standing.values().filter(func(n): return n>=2).size()
		if tick%(fps/10)==0:
			contacts(t.flow.cars)
		for npc in t.flow.cars:
			npc.transform = npc.next_slot
		if tick%(fps/10)==0:
			beside(t)
		t.turn = (t.turn+1)%16
		t.renew()
		for npc in t.vehicles:
			# Started again somewhere else.
			if last.has(npc) and npc.position!=last[npc][0].origin:
				last.erase(npc)
				line.erase(npc)
	changes += t.flow.changes
	slowest = minf(slowest,travelled/SECONDS/t.quota[0])

# Who is where, once a second.
func tally(t: Traffic,place: Vector2) -> void:
	squeezed = maxi(squeezed,t.vehicles.filter(func(npc): return npc.way!=null).size()-t.VEHICLES)
	for w: Streets.Way in t.streets.ways_near(place,150):
		# Only those that are near from end to end.
		if maxf(w.points[0].distance_to(place),w.points[-1].distance_to(place))>t.FAR:
			continue
		var sum: Array = crowds.get_or_add(snappedf(w.share,0.01),[0,0.0])
		sum[0] += w.cars.size()
		sum[1] += w.length*w.lanes.size()
		parked = maxi(parked,w.parked.size())
	parked = maxi(parked,t.vehicles.filter(func(npc): return npc.parked).size())
	for npc in t.flow.cars:
		if npc.kind==npc.Kind.BUS and not npc.turn:
			buses[npc.way] = true
		if not npc.way.deck.is_empty():
			decks[npc.way.title] = decks.get(npc.way.title,0)+1
		if npc.way.title=="Rua Vinte e Cinco de Março" and not npc.turn and npc.distance>12:
			var pace: Array = paces.get_or_add(npc.way.title,[0.0,0])
			pace[0] += npc.cruise
			pace[1] += 1
			paces.most = maxf(paces.get("most",0.0),npc.cruise)

# Whoever drives keeps off whoever is parked.
func beside(t: Traffic) -> void:
	for npc in t.vehicles:
		if npc.parked:
			contacts([npc]+npc.way.cars)

func report(t: Traffic,npc: Node3D,place: Vector2) -> void:
	var knot := t.streets.knots[npc.way.end]
	print("  %.0f s on %s, way %d lane %d at %.1f/%.1f, %.0f m from %s, light %d, waited %.0f, detour %.1f" % [npc.still,npc.way.title,npc.way.id,npc.lane,npc.distance,npc.way.length,Vector2(npc.position.x,npc.position.z).distance_to(place),place,npc.way.light,npc.waited,npc.detour])
	if not npc.plan:
		return
	print("    to %s (%.0f m), room %s; there: %s" % [npc.plan.to.title,npc.plan.to.length,t.flow.room_beyond(npc,npc.plan),npc.plan.to.cars.map(func(o): return "lane %d at %.0f %.1f m/s still %.0f" % [o.lane,o.distance,o.cruise,o.still])])
	for o in knot.inside:
		var q: Streets.Turn = o.pass_through if o.pass_through and o.pass_through.from.end==knot.id else o.plan
		print("    inside: from %s to %s at %.0f/%.0f, clash %.0f, still %.0f" % [q.from.title,q.to.title,t.flow.progress(o,q),q.length,t.streets.clash(q,npc.plan),o.still])

func contacts(cars: Array) -> void:
	# From west to east, so that each looks only at the next few.
	cars = cars.duplicate()
	cars.sort_custom(func(a,b): return a.next_slot.origin.x<b.next_slot.origin.x)
	for i in cars.size():
		var a: Node3D = cars[i]
		for j in range(i+1,cars.size()):
			var b: Node3D = cars[j]
			var delta: Vector3 = b.next_slot.origin-a.next_slot.origin
			if delta.x>9:
				break
			if delta.length_squared()>81 or absf(delta.y)>3:
				continue
			var overlap := true
			for axis: Vector3 in [a.next_slot.basis.x,a.next_slot.basis.z,b.next_slot.basis.x,b.next_slot.basis.z]:
				if absf(axis.dot(delta))>=radius(a,axis)+radius(b,axis)-0.02:
					overlap = false
					break
			if overlap:
				var key := "%s x %s" % [a.way.title,b.way.title]
				touching[key] = touching.get(key,0)+1
				if OS.has_environment("DETAIL"):
					for npc in [a,b]:
						print("  %s way %d lane %d at %.1f/%.1f, turn %s of junction %s at %.1f/%.1f, offset %.1f, %.1f m/s, %.1f long, %s" % [key,npc.way.id,npc.lane,npc.distance,npc.way.length,npc.turn.id if npc.turn else -1,npc.turn.from.end if npc.turn else npc.way.end,npc.distance,npc.turn.length if npc.turn else 0.0,npc.offset,npc.cruise,npc.size.z,npc.next_slot.origin])

func radius(car: Node,axis: Vector3) -> float:
	return (absf(axis.dot(car.next_slot.basis.x))*car.size.x+absf(axis.dot(car.next_slot.basis.z))*car.size.z)*0.5

func exclusive(states: Array) -> void:
	for pair in range(0,states.size(),2):
		if states[pair]!=0 and states[pair+1]!=0:
			failed = true
