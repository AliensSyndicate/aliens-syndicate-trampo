extends RefCounted
# The jobs of a match on the network, in a phone: the same questions and answers as in
# work/market.gd, but whoever answers is the server.
const Wire = preload("wire.gd")
const Job = preload("../work/job.gd")
const Market = preload("../work/market.gd")
const What = Market.What
signal told(seat: int,what: What,job: Job)
var net: Node
# Of this driver, by number.
var known: Dictionary[int,Job] = {}
# Of every seat: the money and how many jobs it did. Then the seats, best first.
var purses := PackedInt32Array()
var done := PackedInt32Array()
var order: Array = []

func _init(client: Node) -> void:
	net = client
	purses.resize(Wire.SEATS)
	done.resize(Wire.SEATS)

# The match starts again.
func reset() -> void:
	known.clear()

# Time goes by here too until the next news.
func step(dt: float) -> void:
	for job: Job in known.values():
		if job.state==Job.State.OFFERED:
			job.patience -= dt
			if job.patience< -1 and not job.total:
				# The news of its end was lost with the connection.
				known.erase(job.id)
				told.emit(0,What.LAPSED,job)
		else:
			job.left -= dt

func purse(_seat: int) -> int:
	return purses[net.seat] if net.seat>=0 else 0

func standings() -> Array:
	return order

func ask(kind: int,id: int) -> bool:
	var b := Wire.start(kind)
	b.put_u16(id)
	net.link.send(1,b,true)
	return true

func accept(_seat: int,id: int) -> bool:
	return net.online() and ask(Wire.Ask.ACCEPT,id)

func collect(_seat: int,id: int) -> bool:
	return ask(Wire.Ask.COLLECT,id)

func deliver(_seat: int,id: int) -> bool:
	return ask(Wire.Ask.DELIVER,id)

# --- on the wire ------------------------------------------------------------

static func put_stop(b: StreamPeerBuffer,s: Job.Stop) -> void:
	b.put_u16(s.way.id)
	for value: float in [s.along,s.place.x,s.place.y,s.high,s.road.x,s.road.y]:
		b.put_float(value)
	b.put_u16(s.loop)
	b.put_u16(s.index)
	b.put_utf8_string(s.title)

static func take_stop(b: StreamPeerBuffer,streets: Resource) -> Job.Stop:
	var s := Job.Stop.new()
	s.way = streets.ways[b.get_u16()]
	s.along = b.get_float()
	s.place = Vector2(b.get_float(),b.get_float())
	s.high = b.get_float()
	s.road = Vector2(b.get_float(),b.get_float())
	s.loop = b.get_u16()
	s.index = b.get_u16()
	s.title = b.get_utf8_string()
	return s

static func write(what: What,job: Job) -> StreamPeerBuffer:
	var b := Wire.start(Wire.Tell.JOB)
	b.put_u8(what)
	b.put_u16(job.id)
	b.put_u8(job.state)
	b.put_float(job.left)
	b.put_16(job.bonus)
	if what==What.OFFER or what==What.GIVEN:
		b.put_u8(Job.APPS.find(job.app))
		b.put_u8(job.people)
		b.put_u8(job.boxes)
		b.put_u16(job.pay)
		b.put_float(job.length)
		b.put_float(job.limit)
		b.put_float(job.patience)
		b.put_u8(job.number)
		b.put_u8(job.total)
		b.put_float(job.fetch)
		put_stop(b,job.from)
		put_stop(b,job.to)
	return b

static func write_money(market: Market) -> StreamPeerBuffer:
	var b := Wire.start(Wire.Tell.MONEY)
	for i in Wire.SEATS:
		b.put_32(market.purse(i))
		b.put_u8(mini(255,market.deeds(i)))
	var seats := market.standings()
	b.put_u8(seats.size())
	for i: int in seats:
		b.put_u8(i)
	return b

func hear_money(b: StreamPeerBuffer) -> void:
	for i in Wire.SEATS:
		purses[i] = b.get_32()
		done[i] = b.get_u8()
	order = range(b.get_u8()).map(func(_i): return b.get_u8())

func hear(b: StreamPeerBuffer,streets: Resource) -> void:
	var what := b.get_u8() as What
	var id := b.get_u16()
	var state := b.get_u8()
	var left := b.get_float()
	var bonus := b.get_16()
	var job: Job = known.get(id)
	if what==What.OFFER or what==What.GIVEN:
		if not job:
			job = Job.new()
			job.id = id
			known[id] = job
		job.app = Job.APPS[b.get_u8()]
		job.people = b.get_u8()
		job.boxes = b.get_u8()
		job.pay = b.get_u16()
		job.length = b.get_float()
		job.limit = b.get_float()
		job.patience = b.get_float()
		job.number = b.get_u8()
		job.total = b.get_u8()
		job.fetch = b.get_float()
		job.from = take_stop(b,streets)
		job.to = take_stop(b,streets)
		job.left = left
	if not job:
		return
	job.bonus = bonus
	if what in [What.GIVEN,What.STATE]:
		job.state = state as Job.State
		job.left = left
	elif what!=What.OFFER:
		known.erase(id)
	told.emit(0,what,job)
