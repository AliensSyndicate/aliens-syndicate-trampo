class_name TestMarket
extends SceneTree
# Who gets a job: ten drivers on the real streets who all want it, with vehicles that do
# not take the same. No city and no network here; tests/net.gd has them.
const Market = preload("../work/market.gd")
const Job = Market.Job
const State = Market.State
const What = Market.What
const Streets = preload("../world/streets.gd")
const Network = preload("../world/roads/network.gd")
const Walks = preload("../world/crowd/walks.gd")
const Soil = preload("../world/soil.gd")
const Plan = preload("../world/city_plan.gd")
const Vehicle = preload("../world/vehicle.gd")
const Grid = preload("../net/grid.gd")
const DT := 1.0/60
var failed := false
var market := Market.new()
var drivers: Array = []
# Everything that was said: [step, seat, what, job].
var heard := []
var step := 0

class Driver:
	extends Node3D
	var velocity := Vector3.ZERO

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	await physics_frame
	Soil.survey(root.world_3d,func(x: float,z: float) -> float: return Plan.point(x,z).y)
	var streets := Streets.open(load(Network.HERE))
	Walks.streets = streets
	market.settle_in(streets,root.world_3d,Walks.new())
	market.random.seed = int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 11
	market.told.connect(func(seat,what,job): heard.append([step,seat,what,job]))
	for i in 10:
		var d := Driver.new()
		root.add_child(d)
		d.transform = Grid.place(i)
		drivers.append(d)
	begin()
	alone()
	await everybody()
	await rush()
	money()
	ranking()
	await lateness()
	await whole()
	await rules()
	await queued()
	quit(int(failed))

func begin() -> void:
	market.reset()
	for i in 10:
		var data := Vehicle.open(Vehicle.NAMES[i%4])
		market.hire(i,drivers[i],data.seats,data.room)
	heard.clear()
	step = 0

func go(seconds: float) -> void:
	for i in int(seconds*60):
		step += 1
		market.step(DT)
		if step%120==0:
			await physics_frame

func news(what: What) -> Array:
	return heard.filter(func(h): return h[2]==what)

# One driver alone has one offer at a time.
func alone() -> void:
	market.reset()
	market.hire(0,drivers[0],3,2)
	market.choice = 1
	var most := 0
	for i in 40*60:
		step += 1
		market.step(DT)
		most = maxi(most,market.open.size())
	market.choice = 2
	check(most==1 and news(What.OFFER).size() in [3,4],"a driver alone gets one offer after the other",[most,news(What.OFFER).size()])

func everybody() -> void:
	begin()
	var began := Time.get_ticks_usec()
	var worst := 0
	var idle := PackedInt32Array()
	idle.resize(10)
	var most := 0
	for i in 240*60:
		step += 1
		var from := Time.get_ticks_usec()
		market.step(DT)
		worst = maxi(worst,Time.get_ticks_usec()-from)
		for w in market.workers.values():
			var count := market.offers_for(w).size()
			most = maxi(most,count)
			idle[w.seat] += int(count==0 and step>6*60)
	var jobs := {}
	for h in news(What.OFFER):
		jobs.get_or_add(h[3],[]).append([h[0],h[1]])
	var wrong := []
	var apps := {}
	for job: Job in jobs:
		apps[job.app] = apps.get(job.app,0)+1
		var seats: Array = jobs[job].map(func(e): return e[1])
		var able: Array = market.workers.values().filter(func(w): return job.people<=w.seats and job.boxes<=w.room).map(func(w): return w.seat)
		seats.sort()
		if seats!=able or jobs[job].any(func(e): return e[0]!=jobs[job][0][0]):
			wrong.append([job.people,job.boxes,seats,able])
	check(jobs.size()>40 and wrong.is_empty(),"every offer goes to all who have room for it, at the same moment",[jobs.size(),wrong.slice(0,4)])
	check(jobs.keys().any(func(j): return j.boxes>4) and jobs.keys().any(func(j): return j.people==4),"also those that few vehicles take",[jobs.keys().map(func(j): return j.boxes).max(),jobs.keys().map(func(j): return j.people).max()])
	check(apps.size()==3 and apps.values().min()>jobs.size()/5,"the three companies take turns",apps)
	check(most<=Market.MOST,"never more than fit on the screen",most)
	check(Array(idle).max()<60*4,"and nobody is left with nothing to choose, in seconds",Array(idle).map(func(n): return snappedf(n/60.0,0.1)))
	check(news(What.LAPSED).size()>50 and market.open.all(func(j): return j.patience>0),"offers that nobody takes go away",news(What.LAPSED).size())
	print("INFO microseconds per step ",(Time.get_ticks_usec()-began)/14400,", worst ",worst)

# They all want the same one, over and over again.
func rush() -> void:
	begin()
	await go(8)
	var owners := {}
	var twice := []
	var asked := 0
	for i in 30*60:
		step += 1
		market.step(DT)
		if i%240==0:
			# They lose what they have, so that there is always somebody free.
			for w in market.workers.values():
				market.call_off(w)
		if i%15!=0 or market.open.is_empty():
			continue
		var id := market.open[0].id
		var order := range(10)
		order.shuffle()
		var quickest := -1
		for seat: int in order:
			var w := market.workers[seat]
			if quickest<0 and w.job==null and market.open.any(func(j): return j.id==id and j.fits(w.seats,w.room)):
				quickest = seat
			asked += 1
			if market.accept(seat,id):
				if owners.has(id) or seat!=quickest:
					twice.append([id,owners.get(id),seat,quickest])
				owners[id] = seat
	check(owners.size()>15 and twice.is_empty(),"the first valid request gets the job, and only that one",[owners.size(),"of %d requests" % asked,twice.slice(0,3)])
	var given := news(What.GIVEN)
	check(given.size()==owners.size() and given.all(func(h): return owners[h[3].id]==h[1] and h[3].owner==h[1]),"who gets it is told so",given.size())
	var silent := []
	for h in given:
		var job: Job = h[3]
		# Whoever had been offered it and is still free hears that it is gone.
		for o in news(What.OFFER):
			if o[3]==job and o[1]!=h[1] and not given.any(func(g): return g[1]==o[1] and g[0]>=o[0] and g[0]<=h[0]):
				if not news(What.TAKEN).any(func(t): return t[3]==job and t[1]==o[1] and t[0]==h[0]):
					silent.append([job.id,o[1]])
	check(silent.is_empty(),"and it disappears for the others in the same step",silent.slice(0,5))
	var busy := []
	for h in news(What.OFFER):
		var last := 0
		for e in heard:
			if e[0]>h[0] or e==h:
				break
			if e[1]==h[1] and e[2]==What.GIVEN:
				last = 1
			elif e[1]==h[1] and e[2] in [What.DROPPED,What.PAID]:
				last = 0
		if last:
			busy.append([h[1],h[0]])
	check(busy.is_empty(),"nobody hears of offers during a job",busy.slice(0,4))

# Metres in a second of each vehicle, from what `tests/work.gd -- times` measured.
const PACE := {"hatch":24.0,"sedan":25.5,"perua":24.0,"van":21.5}

# Ten minutes of ten drivers who take what pays best for the time it takes, none of them
# as good as the automatic one, to know how much work there is and what each makes.
func whole() -> void:
	var takings := {}
	var counts := []
	var slack := []
	var lost := 0
	var tips := 0
	var late := 0
	for game in maxi(1,int(OS.get_environment("MATCHES"))):
		begin()
		var until := PackedFloat32Array()
		var idle := PackedFloat32Array()
		var skill := range(10).map(func(_i): return market.random.randf_range(0.55,0.95))
		until.resize(10)
		idle.resize(10)
		for i in 600*60:
			step += 1
			market.step(DT)
			if step%600==0:
				await physics_frame
			var now := i*DT
			for w in market.workers.values():
				var pace: float = PACE[Vehicle.NAMES[w.seat%4]]*skill[w.seat]
				if w.job:
					if now<until[w.seat]:
						continue
					var d: Driver = drivers[w.seat]
					if w.job.state==State.COLLECT:
						d.position = Walks.ground(w.job.from.road)
						market.collect(w.seat,w.job.id)
						until[w.seat] = now+6+w.job.length/pace*market.random.randf_range(0.9,1.3)
					else:
						d.position = Walks.ground(w.job.to.road)
						market.deliver(w.seat,w.job.id)
						until[w.seat] = now+1.5
					continue
				idle[w.seat] += DT
				var fit := market.offers_for(w)
				# A second and a half to read the cards.
				if now>until[w.seat] and not fit.is_empty():
					var way := func(j): return w.at().distance_to(j.from.place)*1.35
					fit.sort_custom(func(a,b): return a.pay/(way.call(a)+a.length+200)>b.pay/(way.call(b)+b.length+200))
					if market.accept(w.seat,fit[0].id):
						until[w.seat] = now+4+way.call(fit[0])/pace
		for w in market.workers.values():
			takings.get_or_add(Vehicle.NAMES[w.seat%4],[]).append(w.earned)
			counts.append(w.done)
			slack.append(roundi(idle[w.seat]))
		lost += news(What.FAILED).size()
		tips += news(What.PAID).filter(func(h): return h[3].bonus>0).size()
		late += news(What.PAID).filter(func(h): return h[3].bonus<0).size()
	check(counts.min()>=4 and slack.max()<120,"there is work for ten during a whole match",{jobs=counts.slice(0,10),idle=slack.slice(0,10)})
	var mean := func(list: Array) -> int: return list.reduce(func(x,y): return x+y)/list.size()
	var each := takings.values().map(mean)
	print("INFO earned by vehicle ",takings.keys().map(func(k): return [k,mean.call(takings[k])]),", tips ",tips," late ",late," lost ",lost," of ",counts.reduce(func(x,y): return x+y))
	check(each.min()>each.max()*0.5,"and no vehicle is left behind",each)

# What a job pays, with the examples of the document.
func money() -> void:
	var job := Job.new()
	job.length = 600
	job.price()
	check(job.pay==60 and is_equal_approx(job.limit,60),"R$ 100 a kilometre, and a minute for 600 metres",[job.pay,job.limit])
	job.state = State.DELIVER
	var wrong := []
	# [seconds, on top of the pay, given up]
	for c: Array in [[1,6,false],[30,6,false],[31,0,false],[60,0,false],[66,-6,false],[75,-15,false],[89,-29,false],[90,-30,true],[99,-30,true]]:
		job.left = job.limit-c[0]
		if job.extra()!=c[1] or job.over()!=c[2]:
			wrong.append([c,job.extra(),job.over()])
	check(wrong.is_empty(),"the tip, the whole pay, less when late and nothing at one and a half times",wrong)

# Who wins, also with the same money.
func ranking() -> void:
	begin()
	for c: Array in [[0,100,3,50],[1,250,4,90],[2,100,5,95],[3,100,3,40],[4,0,0,0],[5,250,4,80]]:
		var w: Market.Worker = market.workers[c[0]]
		w.earned = c[1]
		w.done = c[2]
		w.since = c[3]
	check(market.standings().slice(0,5)==[5,1,2,3,0],"the most money wins, then the most jobs, then who was first",market.standings())

# Whoever takes too long loses the job, and nothing else.
func lateness() -> void:
	begin()
	for part in 2:
		await go(8)
		var w: Market.Worker = market.workers[3]
		var d: Driver = drivers[3]
		var job: Job = market.offers_for(w)[0]
		market.accept(3,job.id)
		w.earned = 80
		heard.clear()
		if part==0:
			d.position = Walks.ground(job.from.road)+Vector3(400,0,0)
			await go(59.5)
			check(w.job==job,"a minute to get there")
			await go(1)
		else:
			d.position = Walks.ground(job.from.road)
			market.collect(3,job.id)
			await go(job.limit*1.5-0.5)
			check(w.job==job,"half as long again to deliver")
			await go(1)
		check(w.job==null and news(What.FAILED).size()==1 and w.earned==80 and w.done==0,"then the job is lost, and no money goes away",[w.earned,news(What.FAILED).size()])
		check(news(What.OFFER).any(func(h): return h[1]==3) or market.offers_for(w).is_empty(),"and there are offers again")
	# Whoever stands there already may finish.
	await go(8)
	var last: Job = market.offers_for(market.workers[3])[0]
	market.accept(3,last.id)
	drivers[3].position = Walks.ground(last.from.road)
	await go(61)
	check(market.workers[3].job==last and market.collect(3,last.id),"nobody loses what is being loaded")
	drivers[3].position = Walks.ground(last.to.road)
	await go(last.limit*1.5+2)
	check(market.deliver(3,last.id) and last.bonus==-roundi(last.pay*0.5) and market.purse(3)==80+last.pay+last.bonus,"nor unloaded, for half the pay",[last.pay,last.bonus])

func rules() -> void:
	begin()
	await go(6)
	var small := market.open.filter(func(j): return j.people<=3 and j.boxes<=2)
	while small.is_empty():
		await go(1)
		small = market.open.filter(func(j): return j.people<=3 and j.boxes<=2)
	var job: Job = small[0]
	var big := Job.new()
	big.id = 60001
	big.app = "mercado"
	big.boxes = 8
	big.from = job.from
	big.to = job.to
	big.length = 500
	big.price()
	big.patience = 12
	market.open.append(big)
	check(not market.accept(0,big.id) and not market.accept(1,big.id) and not market.accept(2,big.id) and big.owner<0,"eight boxes are not for a hatch, a sedan or a perua")
	check(market.accept(3,big.id) and big.owner==3,"but for a van")
	check(market.accept(0,job.id) and not market.accept(0,market.open[0].id if not market.open.is_empty() else 0),"one job at a time")
	check(not market.accept(4,job.id) and not market.accept(4,12345),"nobody gets what is taken, or what never was")
	var d: Driver = drivers[0]
	check(not market.collect(0,job.id) and job.state==State.COLLECT,"nothing is loaded from far away")
	d.position = Walks.ground(job.from.road)
	d.velocity = Vector3(9,0,0)
	check(not market.collect(0,job.id),"nor while driving past")
	d.velocity = Vector3.ZERO
	d.position.y += 6
	check(not market.collect(0,job.id),"nor from a viaduct above")
	d.position.y -= 6
	check(not market.collect(1,job.id) and market.collect(0,job.id) and job.state==State.DELIVER,"only by its owner, stopped beside it")
	check(not market.deliver(0,job.id) and market.purse(0)==0,"nothing is delivered where it began")
	d.position = Walks.ground(job.to.road)
	heard.clear()
	market.rest = INF
	check(market.deliver(0,job.id) and market.purse(0)==job.pay+job.bonus and market.workers[0].job==null,"delivered and paid",[job.pay,job.bonus])
	check(not market.deliver(0,job.id) and market.purse(0)==job.pay+job.bonus,"and paid only once")
	var fit := market.offers_for(market.workers[0])
	check(news(What.OFFER).filter(func(h): return h[1]==0).size()==fit.size(),"free again, the driver hears of what is still open",fit.size())
	# The connection is lost for a while.
	var lost := market.workers[3]
	lost.here = false
	await go(2)
	check(lost.job==big,"whoever loses the connection keeps the job")
	heard.clear()
	lost.here = true
	market.greet(lost)
	check(heard.size()==1 and heard[0][2]==What.GIVEN and heard[0][3]==big,"and hears of it on the way back")
	market.close()
	check(lost.job==null and market.open.is_empty() and market.purse(0)>0,"the end of the match calls everything off, and the money stays")

# The list of a match: made whole before it, offered in order, and then it is over.
func queued() -> void:
	begin()
	for seat in range(1,10):
		market.workers[seat].bot = true
	var began := Time.get_ticks_msec()
	market.prepare()
	print("INFO list made in ",Time.get_ticks_msec()-began," ms")
	var numbers := market.queue.map(func(j): return j.number)
	check(market.total==Market.TOTAL and numbers==range(1,101),"a hundred jobs, numbered",market.total)
	check(market.queue.all(func(j): return market.workers.values().any(func(w): return j.fits(w.seats,w.room))),"each fits one of the vehicles")
	spread()
	await go(30)
	var offered := news(What.OFFER).map(func(h): return h[3].number)
	var mine := market.offers_for(market.workers[0])
	check(mine.size()==Market.MOST and offered==mine.map(func(j): return j.number) and news(What.LAPSED).is_empty(),"the next ones wait on the table, in order",offered)
	check(market.accept(0,mine[0].id) and mine[0].left>=Job.FETCH and not market.finished(),"taken by whoever accepts it",mine[0].number)
	var seen := {mine[0]: true}
	market.call_off(market.workers[0])
	for turn in 200:
		for seat in range(1,10):
			var w := market.workers[seat]
			if w.holding:
				var held := w.holding
				var before := w.earned
				w.car.position = Walks.ground(held.from.road)
				w.car.velocity = Vector3(9,0,0)
				if market.collect_holding(seat) or market.deliver_holding(seat):
					check(false,"a moving bot cannot collect or deliver")
				w.car.velocity = Vector3.ZERO
				if not market.collect_holding(seat) or market.deliver_holding(seat) or w.earned!=before:
					check(false,"no payment before arrival")
				w.car.position = Walks.ground(held.to.road)
				if not market.deliver_holding(seat) or market.deliver_holding(seat) or w.earned!=before+held.pay+held.bonus:
					check(false,"a real delivery is paid once")
			var job := market.claim_best(seat)
			if job:
				check_twice(seen,job)
		await go(1)
		if market.finished():
			break
	var paid := range(1,10).map(func(seat): return market.deeds(seat))
	check(market.finished() and seen.size()==100,"all of them are done once, and then it is over",[seen.size(),paid])

# The jobs of a match use the whole map: they start and end in every part of it, and
# there are short, medium and long ones.
func spread() -> void:
	var starts := {}
	var ends := {}
	for job: Job in market.queue:
		var a := Market.square(job.from.place)
		var b := Market.square(job.to.place)
		starts[a] = starts.get(a,0)+1
		ends[b] = ends.get(b,0)+1
	var sizes := [0,0,0]
	for job: Job in market.queue:
		sizes[mini(2,int((job.length-market.shortest)/(market.longest-market.shortest)*3))] += 1
	print("INFO starts by square ",starts)
	print("INFO ends by square ",ends)
	print("INFO short, medium, long ",sizes)
	var squares := Market.SQUARES*Market.SQUARES
	check(starts.size()==squares and starts.values().min()>=2 and starts.values().max()<=12,"they start all over the map",[starts.size(),starts.values().min(),starts.values().max()])
	check(ends.size()==squares and ends.values().min()>=2 and ends.values().max()<=12,"and end all over it",[ends.size(),ends.values().min(),ends.values().max()])
	check(sizes.min()>=20,"short, medium and long ones",sizes)

func check_twice(seen: Dictionary,job: Job) -> void:
	if seen.has(job):
		check(false,"no job is given twice",job.number)
	seen[job] = true
