extends RefCounted
# What has been broken in this match and where: the part of the destruction that all
# players share. Bodies and pieces come and go around each player; this does not. The
# side with authority calls mark(); the others receive its entries and call merge(),
# which leaves out whatever is older than what they know. Whoever joins later, or gets
# to a square for the first time, asks for of_square().
signal changed(entry: Entry)
const Plan = preload("city_plan.gd")

class Entry:
	# Number of the place, in Streets.spots.
	var spot: int
	var square: Vector2i
	var down: bool
	var revision: int

var entries: Dictionary[int,Entry] = {}

func standing(spot: int) -> bool:
	return not entries.has(spot) or not entries[spot].down

func mark(spot: int,at: Vector2,down: bool) -> void:
	if standing(spot)!=down:
		return
	merge(spot,at,down,entries[spot].revision+1 if entries.has(spot) else 1)

# A phone that breaks something shows it at once, before the server has said so. Whatever
# the server then says of that place is newer than this.
func guess(spot: int,at: Vector2) -> void:
	if not standing(spot):
		return
	var known: int = entries[spot].revision if entries.has(spot) else 0
	merge(spot,at,true,known+1)
	entries[spot].revision = known-1

func merge(spot: int,at: Vector2,down: bool,revision: int) -> bool:
	var e: Entry = entries.get(spot)
	if e and e.revision>=revision:
		return false
	if not e:
		e = Entry.new()
		e.spot = spot
		e.square = Plan.sector(Vector3(at.x,0,at.y))
		entries[spot] = e
	e.down = down
	e.revision = revision
	changed.emit(e)
	return true

func of_square(square: Vector2i) -> Array:
	return entries.values().filter(func(e): return e.square==square)

func down() -> Array:
	return entries.values().filter(func(e): return e.down)
