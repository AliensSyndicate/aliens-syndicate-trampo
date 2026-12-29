extends "../world/traffic.gd"
# The traffic of a server: one for all the players, wherever they are. Nobody looks at
# it, so what breaks is only written down: every phone makes its own pieces.
# How hard the object that is falling now was hit, for the phones to show it.
var gust := Vector3.ZERO

func can_break() -> bool:
	return false

func fallen(prop: Body,relative: Vector3) -> void:
	gust = relative
	prop.spot.back = clock+MENDS
	super(prop,relative)

func recover(npc: Body,dt: float) -> void:
	if npc.lane<0:
		put_away(npc)
	else:
		super(npc,dt)

# An object that a player broke.
func break_spot(id: int,incoming: Vector3) -> void:
	var s := streets.spots[id]
	if not ruins.standing(id):
		return
	gust = incoming
	s.back = clock+MENDS
	ruins.mark(id,s.at,true)
	if s.owner:
		put_away(s.owner)

# Wrecks give way to the cars of the players, who are felt here as in their phones.
func lean(car: Node3D) -> void:
	for result in touching(car):
		var npc := result.collider as Body
		if npc and npc.loose and npc.lane>=0:
			npc.shove(car.velocity,probe.transform.origin,Body.Blow.between(probe.transform,probe.shape.size,npc.transform,npc.size),car.mass)
