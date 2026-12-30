class_name TestMatch
extends SceneTree
# The course of a match and its start, without any network: who gets in, what follows
# what, and ten cars of the largest kind in the circle of the Praça da Sé.
const Match = preload("../net/match.gd")
const Grid = preload("../net/grid.gd")
const Wire = preload("../net/wire.gd")
const Vehicle = preload("../world/vehicle.gd")
const Car = preload("../world/car.gd")
const Plan = preload("../world/city_plan.gd")
const Phase = Match.Phase
var failed := false

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	course()
	wire()
	await circle()
	var m := Match.new()
	m.fill = 30
	m.join(1,"alone","hatch")
	pass_time(m,29)
	var early: int = m.phase
	pass_time(m,2)
	var bots: Array = m.present().filter(func(p): return p.bot)
	var names := {}
	for p in bots:
		names[p.name] = true
	check(early==Phase.WAITING and m.phase==Phase.LOADING and bots.size()==9 and names.size()==9,"after half a minute made-up players take the seats left",[m.phase,bots.size(),names.size()])
	quit(int(failed))

func pass_time(m: Match,seconds: float) -> void:
	for i in roundi(seconds*10):
		m.step(0.1)

func course() -> void:
	var m := Match.new()
	# Waiting for ten real players, as long as it takes.
	m.fill = INF
	var seen := []
	m.began.connect(func(p): seen.append(p))
	for i in 9:
		m.join(100+i,"t%d" % i,"hatch")
	pass_time(m,60)
	check(m.phase==Phase.WAITING,"nine players wait for the tenth")
	m.leave(104,false)
	check(m.connected().size()==8 and m.players[4]==null,"who gives up before it begins frees the seat")
	check(m.join(200,"x","van").seat==4,"and somebody else takes it")
	m.join(109,"t9","hatch")
	m.step(0.1)
	check(m.phase==Phase.LOADING,"with ten it begins to load")
	check(m.join(300,"late","hatch")==null and m.refusal()=="net_running","nobody else gets in")
	pass_time(m,5)
	check(m.phase==Phase.LOADING,"it waits for every phone")
	for p in m.present():
		p.ready = true
	m.step(0.1)
	check(m.phase==Phase.GRID,"all ready: the countdown")
	var order := Array(m.places)
	order.sort()
	check(order==range(10),"ten different places",m.places)
	pass_time(m,Match.COUNT+0.1)
	check(m.phase==Phase.RUNNING and absf(m.left()-600)<0.2,"ten minutes to go",m.left())
	pass_time(m,100)
	m.leave(103,false)
	check(m.present().size()==10 and m.connected().size()==9,"a lost connection keeps its seat")
	check(m.join(777,"t3","hatch").seat==3 and m.connected().size()==10,"and gets it back")
	m.leave(105,true)
	check(m.present().size()==9 and m.join(778,"t5","hatch")==null,"who leaves does not come back")
	pass_time(m,501)
	check(m.phase==Phase.OVER,"it ends by itself")
	pass_time(m,Match.REST)
	check(m.phase==Phase.WAITING and seen==[Phase.LOADING,Phase.GRID,Phase.RUNNING,Phase.OVER,Phase.WAITING],"and then waits for the next one",seen)
	for p in m.present():
		m.leave(p.peer,true)
	check(m.present().is_empty(),"empty again")
	m.needed = 2
	m.join(1,"a","hatch")
	m.join(2,"b","hatch")
	pass_time(m,Match.LOAD+1)
	check(m.phase==Phase.GRID,"a phone that never gets ready holds nobody up for long")
	m.leave(1,false)
	m.leave(2,false)
	m.step(0.1)
	check(m.phase==Phase.WAITING and m.present().is_empty(),"with nobody left the match is over")
	# The draw is fair: every seat gets every place about as often.
	var count := PackedInt32Array()
	count.resize(100)
	for i in 4000:
		var places := Grid.deal(m.random)
		for seat in 10:
			count[seat*10+places[seat]] += 1
	var numbers := Array(count)
	check(numbers.min()>300 and numbers.max()<500,"places are drawn at random",[numbers.min(),numbers.max()])

func wire() -> void:
	var p := Wire.Pose.new()
	p.time = 123456
	p.at = Vector3(-612.34,31.2,501.77)
	p.yaw = -2.71
	p.speed = Vector3(21.5,-3.2,-30.1)
	p.flags = Wire.Is.BOOST|Wire.Is.FLYING
	p.lock = -0.6
	var b := StreamPeerBuffer.new()
	p.write(b)
	b.seek(0)
	var q := Wire.Pose.read(b)
	check(q.time==p.time and q.at.distance_to(p.at)<0.001 and absf(q.yaw-p.yaw)<0.001 and q.speed.distance_to(p.speed)<0.02 and q.flags==p.flags and absf(q.lock-p.lock)<0.02,"a car survives the trip",[b.get_size(),"bytes"])

func circle() -> void:
	preload("../services/scene_router.gd").unlocked = true
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var tour := current_scene.get_node("Tour")
	for i in 3:
		await physics_frame
	tour.set_physics_process(false)
	tour.stream.arrive(PackedVector3Array([Vector3.ZERO]))
	await physics_frame
	var van := Vehicle.open("van")
	var closest := INF
	var steep := 0.0
	var off := 0.0
	var out := 1.0
	for i in 10:
		var a := Grid.place(i)
		out = minf(out,-a.basis.z.dot(Vector3(a.origin.x,0,a.origin.z).normalized()))
		off = maxf(off,absf(a.origin.y-0.05-Plan.point(a.origin.x,a.origin.z).y))
		for side: Vector3 in [a.basis.z,a.basis.x]:
			var from := Plan.point(a.origin.x-side.x*2,a.origin.z-side.z*2)
			var to := Plan.point(a.origin.x+side.x*2,a.origin.z+side.z*2)
			steep = maxf(steep,absf(to.y-from.y)/4)
		for corner: Vector3 in [Vector3(1,0,1),Vector3(-1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1)]:
			var tip: Vector3 = a*(corner*van.size/2)
			if not Plan.START_AREA.has_point(Vector2(tip.x,tip.z)):
				closest = -1
		for k in 10:
			if k!=i:
				closest = minf(closest,gap(a,Grid.place(k),van.size))
	check(closest>2,"ten vans do not touch each other, inside the free area",snappedf(closest,0.01))
	check(out>0.999 and off<0.01 and steep<0.03,"noses out, on flat ground",[out,off,snappedf(steep,0.001)])
	var near: Array = tour.streets.spots_near(Vector2.ZERO,Grid.RADIUS+5)
	var blocking := near.filter(func(s): return range(10).any(func(k):
		var local: Vector3 = Grid.place(k).affine_inverse()*Vector3(s.at.x,0,s.at.y)
		return absf(local.x)<1.6 and local.z<3.2 and local.z> -8))
	check(blocking.is_empty(),"no object where a car stands or just ahead of it",blocking.size())
	# Straight ahead and with a little steering, each of them gets away from the square.
	var worst := []
	for name: String in ["hatch","van"]:
		for i in 10:
			var car := Car.new()
			car.take(Vehicle.open(name))
			car.collision_layer = 0
			car.collision_mask = 1
			tour.add_child(car)
			car.transform = Grid.place(i)
			var best := 0.0
			for steer: float in [0.0,0.35,-0.35,0.7,-0.7]:
				car.transform = Grid.place(i)
				car.velocity = Vector3.ZERO
				car.lock = 0
				for n in 260:
					# Straight, a bend, and straight again.
					car.drive(1.0/60,steer if n>50 and n<120 else 0.0,false,false)
				best = maxf(best,Vector2(car.position.x,car.position.z).length())
				if best>60:
					break
			if best<60:
				worst.append([name,i,snappedf(best,0.1)])
			car.free()
	check(worst.is_empty(),"every place has a way out of the square in four seconds",worst)

# Between two boxes seen from above.
func gap(a: Transform3D,b: Transform3D,box: Vector3) -> float:
	var best := -INF
	for frame: Basis in [a.basis,b.basis]:
		for i in [0,2]:
			var to := frame[i]
			var half := 0.0
			for other: Basis in [a.basis,b.basis]:
				half += (absf(other.x.dot(to))*box.x+absf(other.z.dot(to))*box.z)/2
			best = maxf(best,absf((b.origin-a.origin).dot(to))-half)
	return best
