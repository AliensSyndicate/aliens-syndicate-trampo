extends Node3D

enum Light { RED, AMBER, GREEN }
const PERIOD := 26.0
const COLORS := [Color("ff251a"), Color("ffad00"), Color("2eff83")]
var elapsed := 0.0
var lenses: Array[StandardMaterial3D] = []
var states := [-1,-1]

func _ready() -> void:
	for axis in 2:
		for i in 3:
			var material := StandardMaterial3D.new()
			# Always on: switching emission off would compile another shader mid-game.
			material.emission_enabled = true
			material.emission_energy_multiplier = 2.5
			lenses.append(material)
	reset()

# Where each of the four posts stands and which pair of lenses it carries.
static func posts() -> Array:
	var list := []
	for axis in 2:
		for side in [-1,1]:
			var turn := Basis(Vector3.UP,axis*PI/2+(PI if side<0 else 0.0))
			list.append([axis,Transform3D(turn,turn*Vector3(8.6,0,12))])
	return list

# Lenses follow the intact post and vanish with it when it breaks.
func mount(post: Node3D,height: float,axis: int) -> void:
	for i in 3:
		var bulb := SphereMesh.new()
		bulb.radius = 0.28
		bulb.height = 0.56
		bulb.radial_segments = 10
		bulb.rings = 5
		var node := MeshInstance3D.new()
		node.mesh = bulb
		node.position = Vector3(-4.4,6.33-0.65*i-height/2,0.3)
		node.material_override = lenses[axis*3+i]
		post.add_child(node)

func reset() -> void:
	elapsed = 0
	step(0)

func step(dt: float) -> void:
	elapsed = fposmod(elapsed+dt,PERIOD)
	for axis in 2:
		var phase := fposmod(elapsed+axis*PERIOD/2,PERIOD)
		var state := Light.GREEN if phase<8 else (Light.AMBER if phase<10 else Light.RED)
		if states[axis]==state:
			continue
		states[axis] = state
		for i in 3:
			var mat := lenses[axis*3+i]
			mat.albedo_color = COLORS[i] if state==i else Color("343944")
			mat.emission = COLORS[i] if state==i else Color.BLACK
