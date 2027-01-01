extends RefCounted
# What travels between the phones and the server of a match, and how it is written.
# Anything that changes here needs another VERSION: different ones do not play together.
const VERSION := 8
const PORT := 7777
const SEATS := 10
# From a phone.
enum Ask { HELLO, READY, STATE, HIT, BREAK, BUMP, PING, LEAVE, ACCEPT, COLLECT, DELIVER }
# From the server. SOLO hands a lone human off to local_match.gd to save server cost.
enum Tell { WELCOME, REFUSE, ROSTER, PHASE, SNAP, FIX, RUIN, BUMPED, PONG, JOB, MONEY, SOLO }
# Of a car. AWAY: its player lost the connection.
enum Is { BOOST=1, PEDAL=2, REVERSING=4, FLYING=8, HELD=16, SLIDING=32, AWAY=64 }
# Metres per second that a crash may add to what the engine gives.
const LIMIT := 9.0

# A car at a certain time of the match.
class Pose:
	# Milliseconds of the server.
	var time := 0
	var at := Vector3.ZERO
	var yaw := 0.0
	var speed := Vector3.ZERO
	var flags := 0
	# Front wheels, from -1 to 1.
	var lock := 0.0

	static func of(car: Node3D,when: int) -> Pose:
		var p := Pose.new()
		p.time = when
		p.at = car.position
		p.yaw = car.rotation.y
		p.speed = car.velocity
		p.lock = car.lock
		p.flags = (Is.BOOST if car.boost>0 else 0)|(Is.PEDAL if car.pedal else 0)|(Is.REVERSING if car.reversing else 0) \
			|(Is.FLYING if car.flying else 0)|(Is.HELD if car.held else 0)|(Is.SLIDING if car.slide>0.6 else 0)
		return p

	func sound() -> bool:
		return at.is_finite() and speed.is_finite() and is_finite(yaw) and is_finite(lock)

	func write(b: StreamPeerBuffer) -> void:
		b.put_u32(time)
		for i in 3:
			b.put_float(at[i])
		b.put_16(int(wrapf(yaw,-PI,PI)*10000))
		for i in 3:
			b.put_16(int(clampf(speed[i],-300,300)*100))
		b.put_u8(flags)
		b.put_8(int(clampf(lock,-1,1)*100))

	static func read(b: StreamPeerBuffer) -> Pose:
		var p := Pose.new()
		p.time = b.get_u32()
		for i in 3:
			p.at[i] = b.get_float()
		p.yaw = b.get_16()/10000.0
		for i in 3:
			p.speed[i] = b.get_16()/100.0
		p.flags = b.get_u8()
		p.lock = b.get_8()/100.0
		return p

static func put(b: StreamPeerBuffer,v: Vector3) -> void:
	b.put_float(v.x)
	b.put_float(v.y)
	b.put_float(v.z)

static func take(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_float(),b.get_float(),b.get_float())

# Three small numbers in three bytes, for whatever needs no precision.
static func put_small(b: StreamPeerBuffer,v: Vector3,scale: float) -> void:
	for i in 3:
		b.put_8(int(clampf(v[i]*scale,-127,127)))

static func take_small(b: StreamPeerBuffer,scale: float) -> Vector3:
	return Vector3(b.get_8(),b.get_8(),b.get_8())/scale

static func start(kind: int) -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.put_u8(kind)
	return b

static func open(bytes: PackedByteArray) -> StreamPeerBuffer:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	return b

static func left(b: StreamPeerBuffer) -> int:
	return b.get_size()-b.get_position()

# --- vehicles of the traffic ------------------------------------------------

const LOOSE := 1<<10
const TURNING := 1<<11
const COMMITTED := 1<<12
const LANE := 10
const WRECK := 18

# On its lane: which one, how far along it, and what it is about to do. With that a phone
# moves it by itself until the next news. `choice` is the way out it will take.
static func put_vehicle(b: StreamPeerBuffer,npc: Node,streets: Resource) -> void:
	if npc.loose:
		b.put_u16(npc.id|LOOSE|(TURNING if npc.sleeping or npc.freeze else 0))
		for i in 3:
			b.put_16(int(clampf(npc.position[i],-1000,1000)*32))
		var q: Quaternion = npc.quaternion
		for part: float in [q.x,q.y,q.z,q.w]:
			b.put_8(int(part*127))
		put_small(b,npc.linear_velocity,3)
		put_small(b,npc.angular_velocity,10)
		return
	var turn: RefCounted = npc.turn if npc.turn else npc.plan
	var choice: int = streets.ways_out(npc.way,npc.lane).find(turn) if turn else -1
	b.put_u16(npc.id|(TURNING if npc.turn else 0)|(COMMITTED if npc.committed else 0))
	b.put_u16(npc.way.id)
	b.put_u8(npc.lane|(choice+1)<<4)
	b.put_u16(int(clampf(npc.distance,0,655)*100))
	b.put_8(int(clampf(npc.offset,-5,5)*25))
	b.put_u8(int(clampf(npc.cruise,0,12.7)*20))
	b.put_8(int(clampf(npc.yaw,-1.2,1.2)*100))
