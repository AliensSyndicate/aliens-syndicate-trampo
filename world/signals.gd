extends Node3D
# All the traffic lights of the city. Junctions do not follow one another in
# step: there are four rhythms, and each has one light for either street, so
# eight pairs of lamps are enough for as many junctions as the map has.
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
			material.emission_energy_multiplier = 2.5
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

# Lenses follow the intact post and vanish with it when it breaks.
func mount(post: Node3D,height: float) -> void:
	var grounded: bool = preload("gataki/furniture.gd").enabled
	for i in 3:
		var bulb := SphereMesh.new()
		bulb.radius = 0.26 if grounded else 0.28
		bulb.height = 0.52 if grounded else 0.56
		bulb.radial_segments = 10
		bulb.rings = 5
		var node := MeshInstance3D.new()
		node.mesh = bulb
		node.position = Vector3(-4.85,7.18-0.68*i,0.25) if grounded else Vector3(-4.4,6.33-0.65*i-height/2.0,0.3)
		post.add_child(node)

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
			mat.albedo_color = COLORS[i] if state==i else Color("343944")
			mat.emission = COLORS[i] if state==i else Color.BLACK
