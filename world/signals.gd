extends Node3D
# All the traffic lights of the city. Junctions do not follow one another in
# step: there are four rhythms, and each has one light for either street, so
# eight pairs of lamps are enough for as many junctions as the map has.
const Kit = preload("poles/signal_kit.gd")
enum Light { RED, AMBER, GREEN }
const PERIOD := 26.0
const RHYTHMS := 4
const COLORS := [Color("ff251a"), Color("ffad00"), Color("2eff83")]
var elapsed := 0.0
var lenses: Array[StandardMaterial3D] = []
# Of each pair of lamps: rhythm*2, plus one for the narrower street.
var states: Array[int] = []

func _ready() -> void:
	for group in RHYTHMS*2:
		states.append(-1)
		for i in 3:
			var material := StandardMaterial3D.new()
			# Always on: switching emission off would compile another shader mid-game.
			material.emission_enabled = true
			material.emission_energy_multiplier = 1.2
			lenses.append(material)
	reset()

# Seconds since that light last turned green.
func phase(group: int) -> float:
	return fposmod(elapsed+(group%2)*PERIOD/2+(group/2)*PERIOD/RHYTHMS/2,PERIOD)

func look(group: int) -> int:
	return states[group]

# Seconds left for people to cross in front of it, or zero.
func open(group: int) -> float:
	var time := phase(group)
	return PERIOD-time if time>10.9 else 0.0

# Lenses follow the intact post and vanish with it when it breaks. Which lenses,
# and the name on the plate, come with the place: see poles/signal_kit.gd.
func mount(post: Node3D) -> void:
	for i in 3:
		post.add_child(MeshInstance3D.new())
	var plate := Label3D.new()
	plate.name = "Street"
	plate.font_size = 64
	plate.outline_size = 8
	plate.outline_modulate = Color.WHITE
	plate.double_sided = false
	plate.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	plate.position = Kit.PLATE+Vector3(0,0,0.075)
	post.add_child(plate)

# A post that moves to another junction shows the lights of that one.
func wire(post: Node3D,group: int) -> void:
	for i in 3:
		(post.get_child(i) as MeshInstance3D).material_override = lenses[group*3+i]

func reset() -> void:
	elapsed = 0
	step(0)

func step(dt: float) -> void:
	elapsed = fposmod(elapsed+dt,PERIOD)
	for group in states.size():
		var time := phase(group)
		var state := Light.GREEN if time<8 else (Light.AMBER if time<10 else Light.RED)
		if states[group]==state:
			continue
		states[group] = state
		for i in 3:
			var mat := lenses[group*3+i]
			mat.albedo_color = COLORS[i].darkened(0.6) if state==i else Kit.OFF[i]
			mat.emission = COLORS[i] if state==i else Color.BLACK
