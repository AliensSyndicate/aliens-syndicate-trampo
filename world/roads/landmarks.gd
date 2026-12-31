extends RefCounted
# The landmarks of the city, modelled in art/marcos, each on its lot. A building stands
# on a low terrace as large as the lot: that is what a car touches, whatever the front
# over it does. Those of OPEN_SITES in city_plan.gd stand on the ground itself, and a car
# drives between their pillars: `hard` has what stops it there.
# Read only while the map is being made; the game never opens these files.
const Fronts = preload("fronts.gd")
const Plan = preload("../city_plan.gd")
const Relief = preload("relief.gd")
const HERE := "res://art/marcos/"
# How high the terrace is over the highest ground beside it.
const TERRACE := 1.0
# Less where the building opens to a square of its own.
const LOW := {"Pátio do Colégio":0.6,"Theatro Municipal":0.25}
# Smaller triangles are left out from afar, in square metres.
const SPECK := 1.5
# Drawn by the game itself on the open ground of their lot, see world/luz/station.gd.
const LIVE := ["Estação da Luz"]
# No terrace: their lowest step is on the ground at the front of the lot, at the level of
# the street, and the ground rises behind them.
const AT_STREET := ["Catedral da Sé"]
# Shelters that follow the ground, as [height of their platforms in the model]. Those are
# drawn almost level, because cars cross them.
const SHELTERS := {"Terminal Parque Dom Pedro II":0.37,"Terminal Bandeira":0.56}
const PLATFORM := 0.08
# A model that follows the ground has no longer edges than this, in metres.
const PIECE := 6.0
# Pillars end this far below the ground.
const FOOT := 0.4
# Where the others get their height from: the ground at this place.
const LEVEL := {"MASP":Vector2(-420,659)}
# A part that starts below this and reaches over that stops a car, in metres.
const HIP := 2.2
const SHIN := 0.45
# Things closer than this are one obstacle. Nothing solid is thinner.
const CLOSE := 1.0
const STOUT := 0.3
# How high obstacles are at most: nothing flies higher below a roof.
const TALL := 7.0
# Steps of a stairway, from one edge to the next.
const TREAD := 1.3
# Name to [model, where its front looks, its height against that of the model].
const WHO := {
	"Catedral da Sé":["se",Vector2.UP,1.15],
	"Theatro Municipal":["theatro",Vector2.DOWN,0.97],
	"Mosteiro de São Bento":["mosteiro",Vector2.LEFT,0.9],
	"Terminal Parque Dom Pedro II":["terminal",Vector2.DOWN,1.25],
	"Mercado Municipal":["mercadao",Vector2.UP,1.05],
	"Pátio do Colégio":["patio",Vector2.LEFT,0.95],
	"Edifício Martinelli":["martinelli",Vector2.RIGHT,0.9],
	"Edifício Altino Arantes":["altino",Vector2.UP,1.0],
	"Shopping Light":["shopping_light",Vector2.UP,1.0],
	"Galeria do Rock":["rock",Vector2.UP,0.85],
	"Edifício Copan":["copan",Vector2.LEFT,0.95],
	"Edifício Itália":["italia",Vector2.UP,0.9],
	"Terminal Bandeira":["bandeira",Vector2.DOWN,1.0],
	"MASP":["masp",Vector2.DOWN,1.0],
	"Edifício da FIESP":["fiesp",Vector2.UP,1.0],
	"Méqui 1000":["mequi1000",Vector2.UP,1.0],
	"Edifício Gazeta":["gazeta",Vector2.DOWN,1.0],
	"Conjunto Nacional":["nacional",Vector2.UP,1.0],
	"Pinacoteca":["pinacoteca",Vector2.LEFT,0.95],
	# A normal house with this on its wall.
	"Impostômetro":["imposto",Vector2.UP,0.45],
}
var problems: Array[String] = []
# What is solid on open ground: [rectangle, its foot, height].
var hard := []
# Triangles of the open ground around a landmark, three corners each. The ground is made
# of large ones, and between their corners it is not quite as high as the relief.
var soil := PackedVector3Array()

func has(title: String) -> bool:
	return title in WHO and title!="Impostômetro"

static func terrace(title: String) -> float:
	return LOW.get(title,TERRACE)

# `wide` along its front, `deep` away from it, standing at `foot`.
func stand(fronts: Fronts,title: String,middle: Vector2,wide: float,deep: float,foot: float,facing := Vector2.ZERO) -> void:
	var who: Array = WHO[title]
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(HERE+who[0]+".json"))
	if not data is Dictionary:
		problems.append("the model of %s is missing" % title)
		return
	var points: Array = data.points
	var low := Vector3.INF
	var high := -Vector3.INF
	var spots := PackedVector3Array()
	for i in range(0,points.size(),3):
		var p := Vector3(points[i],points[i+1],points[i+2])
		spots.append(p)
		low = low.min(p)
		high = high.max(p)
	var size := high-low
	var scale := Vector3(wide*0.985/size.x,who[2],deep*0.985/size.z)
	var center := Vector3((low.x+high.x)/2,maxf(low.y,0),(low.z+high.z)/2)
	if title in AT_STREET:
		# The whole lot: nothing else is drawn under it.
		scale = Vector3((wide+0.3)/size.x,who[2],(deep+0.3)/size.z)
		center.y = 0
	var way: Vector2 = facing if facing else who[1]
	# The front of a model looks to +Z.
	var turn := Basis(Vector3.UP,atan2(way.x,way.y))
	if title in SHELTERS:
		center.y = 0
		var top: float = SHELTERS[title]
		for i in spots.size():
			spots[i].y = spots[i].y/top*PLATFORM if spots[i].y<top else spots[i].y-top+PLATFORM
	for i in spots.size():
		spots[i] = turn*((spots[i]-center)*scale)+Vector3(middle.x,foot,middle.y)
	var triangles := PackedInt32Array(data.triangles)
	var tones := PackedInt32Array(data.tones)
	if title in Plan.OPEN_SITES:
		settle(title,spots,triangles,tones,foot)
	var inks: Array[Color] = []
	var pieces: Array[int] = []
	for tone: Array in data.palette:
		var kind := int(tone[1])
		var piece := Fronts.VIDRO_LISO if kind==1 else (Fronts.LISO if kind==0 else kind)
		pieces.append(piece)
		inks.append(Fronts.paint(Color(tone[0]),piece))
	for i in tones.size():
		var p: Array[Vector3] = []
		for k in 3:
			p.append(spots[triangles[i*3+k]])
		var normal := (p[1]-p[0]).cross(p[2]-p[0])
		if normal.length_squared()<1e-8:
			continue
		var area := normal.length()/2
		normal = normal.normalized()
		var uv: Array[Vector2] = []
		var piece_id := pieces[tones[i]]
		# DECO / ECLETICO facade sheets hold 2 bays (7.2m) x 2 storeys (6.2m)
		var uv_div := Vector2(7.2,6.2) if piece_id in [Fronts.DECO,Fronts.ECLETICO] and absf(normal.y)<=0.7 else Vector2(4.0,4.0)
		for v in p:
			var raw := Vector2(v.x,v.z) if absf(normal.y)>0.7 else Vector2(v.x if absf(normal.z)>absf(normal.x) else v.z,-v.y)
			uv.append(raw/uv_div)
		var ink := inks[tones[i]]
		fronts.face(fronts.near,p,uv,ink,normal)
		if area>SPECK:
			fronts.face(fronts.far,p,uv,ink,normal)

# --- on open ground -----------------------------------------------------------

# Before a landmark that stands on open ground: the ground itself, by square of the map.
func dig(pieces: Dictionary,place: Array) -> void:
	var size := Vector2(place[4],place[5])
	var lot := Rect2(Vector2(place[2],place[3])-size/2,size).grow(1)
	soil.clear()
	for piece: Array in pieces.values():
		var p: PackedVector3Array = piece[0]
		for i in range(0,p.size(),3):
			var box := Rect2(p[i].x,p[i].z,0,0).expand(Vector2(p[i+1].x,p[i+1].z)).expand(Vector2(p[i+2].x,p[i+2].z))
			if box.intersects(lot):
				soil.append_array([p[i],p[i+1],p[i+2]])

func ground(at: Vector2) -> float:
	var best := -INF
	for i in range(0,soil.size(),3):
		var a := soil[i]
		var b := soil[i+1]
		var c := soil[i+2]
		var u := Vector2(b.x-a.x,b.z-a.z)
		var v := Vector2(c.x-a.x,c.z-a.z)
		var whole := u.cross(v)
		if absf(whole)<1e-6:
			continue
		var w := at-Vector2(a.x,a.z)
		var s := w.cross(v)/whole
		var t := u.cross(w)/whole
		if s>-1e-4 and t>-1e-4 and s+t<1.0001:
			best = maxf(best,a.y+(b.y-a.y)*s+(c.y-a.y)*t)
	return best if best>-INF else Relief.height(at.x,at.y)

# The lowest ground below a rectangle.
func lowest(r: Rect2) -> float:
	var low := INF
	for u: float in [0.0,0.5,1.0]:
		for v: float in [0.0,0.5,1.0]:
			low = minf(low,ground(r.position+r.size*Vector2(u,v)))
	return low

# Puts what stands on open ground down on it, and finds out what a car runs into there.
func settle(title: String,spots: PackedVector3Array,triangles: PackedInt32Array,tones: PackedInt32Array,floor_: float) -> void:
	var place: Array = Plan.PLACES[Plan.PLACES.find_custom(func(p): return p[0]==title)]
	var halves := Plan.halves(place)
	var foot := ground(LEVEL[title]) if title in LEVEL else 0.0
	if title in SHELTERS:
		divide(spots,triangles,tones)
	var found := []
	for part: PackedInt32Array in parts(spots,triangles):
		var low := spots[part[0]]
		var high := low
		for i in part:
			low = low.min(spots[i])
			high = high.max(spots[i])
		var box := Rect2(low.x,low.z,high.x-low.x,high.z-low.z)
		if halves[0].has_area() and halves[0].has_point(box.get_center()):
			continue
		low.y -= floor_
		high.y -= floor_
		if low.y<HIP and high.y>SHIN:
			found.append([box,high.y])
		if title in SHELTERS:
			for i in part:
				spots[i].y += ground(Vector2(spots[i].x,spots[i].z))
			continue
		# A slab lies on the ground, whatever stands on it goes down to the ground, and a
		# monument goes down whole.
		var fall := lowest(box)-FOOT if title in LEVEL else 0.0
		for i in part:
			if not title in LEVEL:
				spots[i].y += ground(box.get_center())-floor_-(0.5 if spots[i].y-floor_<0.2 else 0.0)
			elif low.y<0.05 and high.y<1:
				spots[i].y += lowest(box)
			elif low.y<0.05 and spots[i].y<0.05:
				spots[i].y = fall
			else:
				spots[i].y += foot
	# What is close together is one thing: a bench and the pillar beside it.
	var again := true
	while again:
		again = false
		for i in found.size():
			for j in range(found.size()-1,i,-1):
				if found[i][0].grow(CLOSE).intersects(found[j][0]):
					found[i] = [found[i][0].merge(found[j][0]),maxf(found[i][1],found[j][1])]
					found.remove_at(j)
					again = true
	for f: Array in found:
		var box: Rect2 = f[0]
		box = box.grow_individual(maxf(0,STOUT-box.size.x)/2,maxf(0,STOUT-box.size.y)/2,maxf(0,STOUT-box.size.x)/2,maxf(0,STOUT-box.size.y)/2)
		hard.append([box,lowest(box),minf(f[1]+maxf(0,foot-lowest(box)),TALL)])

# Corners of the triangles that hang together, each group once.
static func parts(spots: PackedVector3Array,triangles: PackedInt32Array) -> Array:
	var same := {}
	var up := PackedInt32Array(range(spots.size()))
	var top := func(i: int) -> int:
		while up[i]!=i:
			up[i] = up[up[i]]
			i = up[i]
		return i
	for i in spots.size():
		var key := Vector3i((spots[i]*200).round())
		if same.has(key):
			up[i] = top.call(same[key])
		else:
			same[key] = i
	for i in range(0,triangles.size(),3):
		for k: int in [1,2]:
			var a: int = top.call(triangles[i])
			var b: int = top.call(triangles[i+k])
			up[maxi(a,b)] = mini(a,b)
	var groups := {}
	for i in spots.size():
		groups.get_or_add(top.call(i),[]).append(i)
	return groups.values().map(func(g): return PackedInt32Array(g))

# Halves every edge that is too long to follow the ground. An edge that two triangles
# share is cut at the same point in both.
static func divide(spots: PackedVector3Array,triangles: PackedInt32Array,tones: PackedInt32Array) -> void:
	var i := 0
	while i<tones.size():
		var most := PIECE*PIECE
		var long := -1
		for k in 3:
			var off := spots[triangles[i*3+k]]-spots[triangles[i*3+(k+1)%3]]
			var far := off.x*off.x+off.z*off.z
			if far>most:
				most = far
				long = k
		if long<0:
			i += 1
			continue
		var a := triangles[i*3+long]
		var b := triangles[i*3+(long+1)%3]
		var c := triangles[i*3+(long+2)%3]
		var m := spots.size()
		spots.append((spots[a]+spots[b])/2)
		triangles[i*3] = a
		triangles[i*3+1] = m
		triangles[i*3+2] = c
		triangles.append_array([m,b,c])
		tones.append(tones[i])

# Steps all the way down a slope, one a little lower than the other. Only drawn: a car
# rolls down the slope below them.
func steps(fronts: Fronts,title: String,lot: Rect2) -> void:
	var stone := Fronts.paint(Color("d8d2c4"),Fronts.PEDRA)
	var edge := Fronts.paint(Color("8c8578"),Fronts.PEDRA)
	var many := roundi(lot.size.y/TREAD)
	var wide := ceili(lot.size.x/5.5)
	var up := ground(lot.position+lot.size*Vector2(0.5,1))>ground(lot.position+lot.size*Vector2(0.5,0))
	for i in many:
		var a := lot.position.y+lot.size.y*i/many
		var b := lot.position.y+lot.size.y*(i+1)/many
		# As high as its upper edge.
		var back := b if up else a
		var nose := a if up else b
		for k in wide:
			var l := lot.position.x+lot.size.x*k/wide
			var r := lot.position.x+lot.size.x*(k+1)/wide
			var hl := ground(Vector2(l,back))+0.02
			var hr := ground(Vector2(r,back))+0.02
			var p: Array[Vector3] = [Vector3(l,hl,nose),Vector3(r,hr,nose),Vector3(r,hr,back),Vector3(l,hl,back)]
			fronts.quad(fronts.near,p[0],p[1],p[2],p[3],stone,Vector3.UP,Vector2(l,nose)/4,Vector2(r,back)/4)
			var low := ground(Vector2(l,nose))-0.02
			var right := ground(Vector2(r,nose))-0.02
			fronts.quad(fronts.near,Vector3(l,low,nose),Vector3(r,right,nose),p[1],p[0],edge,Vector3(0,0,-1 if up else 1),Vector2(l,0)/4,Vector2(r,0.2)/4)
