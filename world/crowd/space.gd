extends RefCounted
# Personal space: nobody walks into anybody. Each one is drawn a little aside of where the
# routine has them (Agent.nudge), looking ahead so as to go around rather than bump.
# Only near the player, and only the picture: routes and the drive do not change.
const Agent = preload("agent.gd")
const Walks = preload("walks.gd")
const Mode = Agent.Mode
const Kind = Agent.Kind
# Metres around the player within which it matters.
const REACH := 35.0
# Side of a square for finding neighbours: at least the widest pair.
const SQUARE := 1.2
# How far ahead somebody who walks looks.
const AHEAD := 0.8
# The most somebody is put aside, how fast, and how fast they drift back.
const MOST := 0.8
const PACE := 1.5
const BACK := 0.4
# Escaping a vehicle comes first.
const HURRY := [Mode.DODGE,Mode.RUN,Mode.SHOCK,Mode.FLY,Mode.LAND]

static func part(crowd: Node3D,dt: float) -> void:
	var near: Array[Agent] = []
	var at := PackedVector2Array()
	var heading := PackedVector2Array()
	var weight := PackedFloat32Array()
	var squares := {}
	var focus: Vector2 = crowd.focus
	var low := Vector2i(((focus-Vector2.ONE*REACH)/crowd.CELL).floor())
	var high := Vector2i(((focus+Vector2.ONE*REACH)/crowd.CELL).floor())
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for a: Agent in crowd.grid.get(Vector2i(x,y),crowd.NOTHING):
				if a.mode==Mode.AWAY or a.mode in crowd.ABOARD or a.kind==Kind.BIRD or a.lift>0.5:
					a.nudge = Vector2.ZERO
					continue
				if a.mode in HURRY:
					a.nudge = a.nudge.move_toward(Vector2.ZERO,PACE*2*dt)
					continue
				var seated := a.seat!=Vector2.INF
				var walking := a.mode in [Mode.WALK,Mode.GO,Mode.ROAM,Mode.CROSS,Mode.COME] and a.clip!="idle"
				var p := a.drawn()+a.nudge
				var i := near.size()
				near.append(a)
				at.append(p)
				heading.append(Vector2(sin(a.yaw),cos(a.yaw)) if walking else Vector2.ZERO)
				# The seated do not budge, those at their post hardly.
				weight.append(0.0 if seated else (0.2 if a.fixed and a.mode==Mode.STAND else 1.0))
				squares.get_or_add(Vector2i((p/SQUARE).floor()),PackedInt32Array()).append(i)
	for i in near.size():
		if weight[i]==0:
			continue
		var a := near[i]
		var p := at[i]
		var forward := heading[i]
		var push := Vector2.ZERO
		var crowded := false
		var cell := Vector2i((p/SQUARE).floor())
		for x in range(-1,2):
			for y in range(-1,2):
				for j: int in squares.get(cell+Vector2i(x,y),PackedInt32Array()):
					if j==i:
						continue
					var b := near[j]
					var room := (a.radius+b.radius)*0.95
					var d := p-at[j]
					var gap := d.length()
					var share := weight[i]/(weight[i]+weight[j])
					if gap<room+0.2:
						crowded = true
					if gap<room:
						var out := d/gap if gap>0.01 else Vector2.from_angle(a.id*2.4)
						push += out*(room-gap)*share
					# Somebody in the way a moment from now: round them, to the right when dead ahead.
					if forward!=Vector2.ZERO and gap<room+AHEAD:
						var to := at[j]-p
						var ahead := to.dot(forward)
						var right := Vector2(-forward.y,forward.x)
						var side := to.dot(right)
						if ahead>0 and absf(side)<room:
							push += right*(1.0 if side<=0.05 else -1.0)*(room-absf(side))*share*0.6
		var nudge := a.nudge
		if push!=Vector2.ZERO:
			nudge = (nudge+push.limit_length(PACE*dt)).limit_length(MOST)
		elif not crowded:
			nudge = nudge.move_toward(Vector2.ZERO,BACK*dt)
		# Never into a wall nor out into the traffic because of somebody else.
		if nudge.length_squared()>0.06:
			var to := a.place+nudge
			if Walks.on_road(to) and not Walks.on_road(a.place):
				nudge = a.nudge*0.5
			elif (a.id+crowd.look/2)%6==0:
				nudge *= crowd.way_out(a.place,to)
		a.nudge = nudge
