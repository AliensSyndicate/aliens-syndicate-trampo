extends Node3D
# The one train of the Luz, three times: it comes out of the western tunnel, stops at the
# platform, leaves into the eastern one and comes again. Only seen, never touched.
const Brush = preload("brush.gd")
const PAINT = preload("station.gdshader")
const CAR := 18.0
const GAP := 0.7
const LONG := CAR*3+GAP*2
const RED := Color("e0261f")
const SILVER := Color("aeb3bf")
const BLACK := Color("1d2029")
const PANE := Color("26344f")
const LAMP := Color("fff0b8")
# Seconds: coming in, standing, going out, away.
const COME := 11.0
const STAND := 12.0
const GO := 11.0
const AWAY := 8.0
const ROUND := COME+STAND+GO+AWAY

var trains: Array[Node3D] = []
var starts := PackedFloat32Array()
var stop := 0.0
var mouth := Vector2.ZERO
var words := []
var from := 0.0
var to := 0.0
var clock := 0.0

# `rail`: top of the rails. `west` and `east`: the mouths. `at`: the middle of the train when it stands.
func _init(rail: float,tracks: Array,west: float,east: float,at: float) -> void:
	stop = at
	mouth = Vector2(west,east)
	from = west-LONG/2-1
	to = east+LONG/2+1
	var material := ShaderMaterial.new()
	material.shader = PAINT
	material.set_shader_parameter("west",west)
	material.set_shader_parameter("east",east)
	var body := build(material)
	for i in tracks.size():
		var train := Node3D.new()
		train.position = Vector3(from,rail,tracks[i])
		var seen := MeshInstance3D.new()
		seen.mesh = body
		train.add_child(seen)
		for end: int in [-1,1]:
			var name_ := TextMesh.new()
			name_.text = "CPTM"
			name_.font_size = 48
			name_.pixel_size = 0.44/48
			name_.depth = 0.02
			var white := StandardMaterial3D.new()
			white.albedo_color = Color.WHITE
			name_.material = white
			var sign_ := MeshInstance3D.new()
			sign_.mesh = name_
			# On the red of the nose.
			sign_.position = Vector3(end*(LONG/2+0.17),1.62,0)
			sign_.rotation.y = end*PI/2
			sign_.visibility_range_end = 90
			train.add_child(sign_)
			words.append(sign_)
		add_child(train)
		trains.append(train)
		starts.append(ROUND*i/tracks.size())
	# The first one is already standing when the game starts.
	clock = COME+2.0

func _process(delta: float) -> void:
	clock += delta
	for i in trains.size():
		var t := fposmod(clock-starts[i],ROUND)
		var x := from
		if t<COME:
			x = lerpf(from,stop,1-pow(1-t/COME,2))
		elif t<COME+STAND:
			x = stop
		elif t<COME+STAND+GO:
			x = lerpf(stop,to,pow((t-COME-STAND)/GO,2))
		trains[i].position.x = x
		trains[i].visible = t<COME+STAND+GO
		# The names are not cut by the shader: gone as they reach a mouth.
		for k in 2:
			var at: float = x+words[i*2+k].position.x
			words[i*2+k].visible = at>mouth.x and at<mouth.y

static func build(material: Material) -> ArrayMesh:
	var b := Brush.new()
	for c in 3:
		var mid := (c-1)*(CAR+GAP)
		var x0 := mid-CAR/2
		var x1 := mid+CAR/2
		# A cab at both ends of the train.
		var back := c==0
		var front := c==2
		var a := x0+(2.2 if back else 0.0)
		var z := x1-(2.2 if front else 0.0)
		b.box(a,z,0.75,1.25,-1.5,1.5,BLACK)
		b.box(a,z,1.25,3.7,-1.55,1.55,SILVER)
		b.box(a,z,3.15,3.55,-1.57,1.57,RED)
		b.box(a,z,1.25,1.6,-1.57,1.57,RED)
		b.box(a+0.4,z-0.4,3.7,4.0,-1.25,1.25,Color("8d93a1"))
		for side: int in [-1,1]:
			var face := side*1.6
			var n := Vector3(0,0,side)
			b.quad(Vector3(a+0.3,2.05,face),Vector3(z-0.3,2.05,face),Vector3(z-0.3,3.0,face),Vector3(a+0.3,3.0,face),n,PANE)
			var x := a+2.2
			while x<z-1.5:
				b.box(x,x+1.5,1.3,3.1,face-0.04,face+0.04,Color("9aa1b0"))
				b.box(x+0.12,x+0.7,1.9,2.9,face-0.06,face+0.06,PANE)
				b.box(x+0.8,x+1.38,1.9,2.9,face-0.06,face+0.06,PANE)
				x += 4.6
		for x: float in [x0+3.0,x1-3.0]:
			b.box(x-1.5,x+1.5,0.25,0.75,-1.15,1.15,BLACK)
			for wheel: float in [-0.9,0.9]:
				for side: int in [-0.8,0.8]:
					b.box(x+wheel-0.42,x+wheel+0.42,0.0,0.82,side-0.1,side+0.1,Color("45464f"))
		for end: int in [-1,1]:
			if not (end<0 and back or end>0 and front):
				continue
			var root := mid+end*(CAR/2-2.2)
			# The nose: the outline of the cab seen from the side, as wide as the car.
			var line := [Vector2(0,0.75),Vector2(2.0,0.75),Vector2(2.35,1.3),Vector2(2.2,2.0),Vector2(1.35,3.55),Vector2(0.5,3.9),Vector2(0,3.9)]
			var inks := [BLACK,RED,RED,BLACK,RED,RED]
			for i in line.size()-1:
				var p: Vector2 = line[i]
				var q: Vector2 = line[i+1]
				var w0 := 1.55 if p.x<1.0 else 1.35
				var w1 := 1.55 if q.x<1.0 else 1.35
				var n := Vector3(end*(q.y-p.y),p.x-q.x,0).normalized()
				b.quad(Vector3(root+end*p.x,p.y,-w0),Vector3(root+end*p.x,p.y,w0),Vector3(root+end*q.x,q.y,w1),Vector3(root+end*q.x,q.y,-w1),n,inks[i],Brush.LIT if i==3 else Brush.PLAIN)
				for side: int in [-1,1]:
					b.quad(Vector3(root,p.y,side*1.55),Vector3(root+end*p.x,p.y,side*w0),Vector3(root+end*q.x,q.y,side*w1),Vector3(root,q.y,side*1.55),Vector3(0,0,side),RED)
			for side: float in [-0.85,0.85]:
				b.box(root+end*2.2-0.12,root+end*2.2+0.2,1.45,1.75,side-0.25,side+0.25,LAMP,Brush.LIT)
			b.box(root+end*1.75-0.1,root+end*1.75+0.1,3.05,3.3,-0.6,0.6,Color("ffb52e"),Brush.LIT)
		if c==1:
			b.beam(Vector3(mid-1.2,4.0,0),Vector3(mid+0.4,4.75,0),0.12,RED)
			b.beam(Vector3(mid+0.4,4.75,0),Vector3(mid-0.5,5.35,0),0.12,RED)
			b.box(mid-0.65,mid-0.35,5.33,5.4,-0.9,0.9,BLACK)
		if not front:
			b.box(x1,x1+GAP,1.2,3.5,-1.25,1.25,BLACK)
	return b.mesh(material)
