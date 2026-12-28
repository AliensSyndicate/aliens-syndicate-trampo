extends RefCounted
# An engine that is listened to, not simulated: turns, load and gears are
# guessed from how the vehicle moves. Five layers recorded over the same crank
# turns fade into one another, so the tone follows both turns and load.
const Sound = preload("sound.gd")
const LAYERS := ["lenta","baixa","media","alta","solto"]
# Turns per minute at which the layer files sound at their natural pitch.
const NATURAL := 3000.0
# idle, red line, speed at the red line of each gear in m/s, loudness in dB.
const KINDS := {
	"hatch":{idle=850.0,red=6400.0,gears=[6.0,11.0,17.0,24.5,34.0],gain=0.0},
	"sedan":{idle=780.0,red=6000.0,gears=[7.0,12.5,19.0,27.0,37.0],gain=-1.5},
	"perua":{idle=760.0,red=5600.0,gears=[6.5,12.0,18.0,26.0,35.0],gain=-0.5},
	"van":{idle=780.0,red=4200.0,gears=[5.0,9.5,15.0,22.0,31.0],gain=0.5},
	"moto":{idle=1500.0,red=8800.0,gears=[8.0,13.0,19.0,26.0,36.0],gain=0.0},
	"onibus":{idle=600.0,red=2500.0,gears=[4.5,8.0,12.5,18.0,25.0],gain=2.0},
	"caminhao":{idle=580.0,red=2300.0,gears=[3.5,6.0,9.5,14.0,20.0],gain=2.0},
	"emergencia":{idle=700.0,red=5400.0,gears=[7.0,13.0,20.0,29.0,40.0],gain=1.0},
}
var kind := ""
var data: Dictionary
var stream := AudioStreamSynchronized.new()
var line: Sound.Line
var gear := 0
var turns := 0.0
var load := 0.0
# Time left with the clutch pressed.
var clutch := 0.0
# What happened in this step: "", "up" or "down".
var shift := ""
var beat := 0

func _init(type: String,hub: Node,follow: Node3D = null) -> void:
	kind = type
	data = KINDS[type]
	stream.stream_count = LAYERS.size()
	for i in LAYERS.size():
		stream.set_sync_stream(i,hub.pick("motor/%s_%s" % [type,LAYERS[i]]))
		stream.set_sync_stream_volume(i,-60)
	line = hub.line("motor/"+type,follow,stream)
	line.gain += data.gain
	line.rise = 0.12
	line.fall = 0.35
	turns = data.idle

# Share of the usable range, 0 at idle and 1 at the red line.
func share() -> float:
	return clampf((turns-data.idle)/(data.red-data.idle),0,1.1)

# throttle from 0 to 1. slip raises the turns: wheels spinning or in the air.
func step(dt: float,speed: float,throttle: float,slip := 0.0) -> void:
	shift = ""
	clutch = maxf(0,clutch-dt)
	var gears: Array = data.gears
	if clutch<=0:
		if gear<gears.size()-1 and speed>gears[gear]*0.9 and throttle>0.3 and slip<0.5:
			gear += 1
			shift = "up"
			clutch = 0.16
		elif gear>0 and speed<gears[gear-1]*0.55:
			gear -= 1
			shift = "down"
			clutch = 0.12
	var wheel: float = data.red*speed/gears[gear]
	# The clutch slips on the way out of a stop.
	var least: float = data.idle+(data.red-data.idle)*0.30*throttle*clampf(speed/1.5,0.4,1)
	var goal := maxf(wheel,least)
	if clutch>0 and shift=="" and throttle>0.3:
		goal *= 0.9
	goal = lerpf(goal,data.red*0.97,clampf(slip,0,1)*maxf(throttle,0.2))
	turns = lerpf(turns,clampf(goal,data.idle*0.92,data.red*1.04),1-exp(-dt/(0.07 if goal>turns else 0.11)))
	var pull := throttle if clutch<=0 else throttle*0.25
	load = lerpf(load,pull,1-exp(-dt/0.05))

func settle_layers() -> void:
	var x := share()
	var on := sqrt(clampf(load,0,1))
	var off := sqrt(clampf(1-load,0,1))
	var slow := clampf(1-x/0.2,0,1)
	var gains := [sin(slow*PI/2),hill(x,0.0,0.22,0.5)*on,hill(x,0.22,0.52,0.88)*on,clampf((x-0.52)/0.36,0,1)*on,sin((1-slow)*PI/2)*off*0.85]
	for i in gains.size():
		stream.set_sync_stream_volume(i,linear_to_db(maxf(gains[i],0.001)))

static func hill(x: float,a: float,b: float,c: float) -> float:
	var up := clampf((x-a)/(b-a),0,1) if x<b else clampf((c-x)/(c-b),0,1)
	return sin(up*PI/2)

# Louder with turns and load; `level` is the share of the mix it may take.
func sing(level: float) -> void:
	beat += 1
	if beat%2==0:
		settle_layers()
	line.set_level(level*(0.42+0.3*share()+0.28*load),turns/NATURAL)
