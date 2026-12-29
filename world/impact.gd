extends Resource
# How vehicles of one category answer to a blow. The files are in impacts/, to be
# edited in the inspector. This is where the player has the upper hand: it is a rule
# of collisions, and the mass of the player is the same for everything else.
# tests/impacts.gd prints what comes out of each number.

# Share of the speed of the blow that it takes, for a player of one tonne.
@export var push := 0.9
# Metres per second from which it leaves the ground, and rolls over.
@export var hold := 9.0
# Upwards, for each metre per second above that, and the most of it.
@export var lift := 0.38
@export var highest := 6.0
# How much it turns around when hit away from its middle. 1: as a solid block would.
@export var spin := 0.7
# How much it rolls over, for each metre per second above `hold`.
@export var tumble := 0.3
# Share of the speed of the blow that the player loses.
@export var loss := 0.11
