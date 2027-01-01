extends RefCounted
# What the buildings look like: fronts, shops, roofs and what stands out of them. All
# of it is made of the pieces of art/fachadas (see world/materials/facades), and all of
# it is only to be seen: volumes.gd decides where buildings are, how tall, and what is
# solid. Three versions come out of it, by square of the map:
#   near     everything flat: walls, shops, roofs
#   details  what stands out of the walls, shown only close to the player
#   far      the same buildings with few faces, for the distant city
# In every corner: a colour for the paint of the house, the number of the piece in the
# alpha channel, and where on the piece it is.
const Relief = preload("relief.gd")
const Plan = preload("../city_plan.gd")
# In the order of PIECES in art/fachadas/src/kit.py.
enum { ESTUQUE, BALCAO, DECO, TIJOLO, PASTILHA, SACADA, BRISE, GRELHA, VIDRO, GRANITO, COBOGO, EMPENA,
	LOJAS_A, LOJAS_B, LOJAS_C, FECHADAS, TERREO_ANTIGO, TERREO_NOVO,
	LAJE, TELHA, LISO, VIDRO_LISO, PEDRA, TIJOLINHO, MURAL_A, MURAL_B, TOLDOS, PLACAS,
	AZULEJO, GALPAO, PAINEL, ECLETICO, MOSAICO_A, MOSAICO_B, PISO }
# A window with its wall, a storey, a shop and a ground floor, in metres.
const BAY := 3.6
const STOREY := 3.1
const SHOP := 4.8
const GROUND := 4.0
const FOOT := 0.4
const CONCRETE := Color("c9c6bd")

# Paints of the houses. They multiply the light walls of the pieces.
const OLD := [Color("f4dfb4"),Color("ecc88e"),Color("e2ab8c"),Color("cbdac8"),Color("f2e9d6"),Color("dcbba4"),Color("bcd2da"),Color("ecd3a0"),Color("d9c9b4")]
const MODERN := [Color("e6eae7"),Color("d2dce0"),Color("ece3d3"),Color("bfcfd7"),Color("ddd0bd"),Color("cbd9d1"),Color("d6cfc6")]
const BRIGHT := [Color("f4bb62"),Color("e99274"),Color("86c0b0"),Color("f5d885"),Color("a3c8de"),Color("eaa8a8"),Color("cddb92"),Color("f5e8ca"),Color("bfa4d0")]
const BRICK := [Color("d0735a"),Color("bd6249"),Color("d98a62"),Color("a85a48")]
const STONE := [Color("a39c98"),Color("cfbfac"),Color("8b9095"),Color("bda692"),Color("d8d2c8")]
# The panels of the sixties are never pale.
const PANELS := [Color("5fa9b5"),Color("e08a52"),Color("e3b74a"),Color("6f9f78"),Color("cf6a5a"),Color("5d86b8"),Color("b9c2c6")]
const FRAME := [Color("d8e4ea"),Color("eae3d6"),Color("c9d3d6")]

# Share of each piece on the fronts of a district, by how tall the house is:
# up to 5 storeys, up to 9, and taller.
const HISTORIC := [{ESTUQUE:3,BALCAO:3,ECLETICO:3,AZULEJO:1.5,TIJOLO:1},{ESTUQUE:2,DECO:3,ECLETICO:2.5,PASTILHA:1,GRELHA:1,PAINEL:1},{DECO:4,GRELHA:1.5,PASTILHA:1.5,BRISE:1,GRANITO:0.8,PAINEL:1.5,ESTUQUE:0.8}]
const CENTRAL := [{ESTUQUE:2.5,BALCAO:2.5,ECLETICO:2,PASTILHA:1.5,TIJOLO:1},{DECO:2,PASTILHA:2.5,SACADA:1.5,GRELHA:1.5,PAINEL:2,ECLETICO:1},{GRELHA:2,PASTILHA:2,DECO:2,BRISE:2,PAINEL:2.5,SACADA:1.5,GRANITO:1}]
const HOMES := [{TIJOLO:1.5,PASTILHA:2,COBOGO:1.5,ESTUQUE:2,BALCAO:1,PAINEL:1},{SACADA:3,PASTILHA:2.5,COBOGO:1,TIJOLO:1.5,GRELHA:1,PAINEL:2},{SACADA:4,PASTILHA:2,GRELHA:1.5,PAINEL:2,BRISE:1,TIJOLO:1}]
const VILLAGE := [{BALCAO:4,ESTUQUE:2.5,AZULEJO:2,TIJOLO:2,COBOGO:1.5,PASTILHA:0.7},{BALCAO:2,ESTUQUE:1.5,AZULEJO:1,PASTILHA:2,TIJOLO:1.5,SACADA:1.5,PAINEL:1.5},{SACADA:3,PASTILHA:2.5,PAINEL:2.5}]
const TRADE := [{ESTUQUE:2,PASTILHA:2,BALCAO:2,GALPAO:3,AZULEJO:1},{PASTILHA:2.5,GRELHA:1.5,GALPAO:2,PAINEL:2.5,DECO:1.5},{PASTILHA:2.5,GRELHA:2,PAINEL:3,DECO:1.5,BRISE:1}]
const CORPORATE := [{GRELHA:1,GRANITO:1,TIJOLO:1,ESTUQUE:0.8},{VIDRO:2,GRANITO:2,BRISE:2,GRELHA:1.5},{VIDRO:4,GRANITO:3,BRISE:2,GRELHA:1.5,SACADA:0.8}]
# And of each ground floor.
const SHOPS := {LOJAS_A:3,LOJAS_B:3,LOJAS_C:1.5,FECHADAS:1.6}
const BAZAARS := {LOJAS_C:5,LOJAS_A:2.5,LOJAS_B:2.5,FECHADAS:0.4}
const QUARTERS := {
	"Centro Histórico":[HISTORIC,SHOPS,OLD],"Sé":[HISTORIC,SHOPS,OLD],"São Bento":[HISTORIC,SHOPS,OLD],"Vale do Anhangabaú":[HISTORIC,SHOPS,OLD],
	"República":[CENTRAL,SHOPS,OLD],"Praça da Bandeira":[CENTRAL,SHOPS,MODERN],"Luz":[TRADE,SHOPS,OLD],"Santa Ifigênia":[TRADE,BAZAARS,OLD],
	"Rua 25 de Março":[TRADE,BAZAARS,BRIGHT],"Mercado Municipal":[TRADE,BAZAARS,OLD],"Parque Dom Pedro II":[TRADE,BAZAARS,OLD],
	"Consolação":[HOMES,SHOPS,MODERN],"Bela Vista":[HOMES,SHOPS,MODERN],"Bixiga":[VILLAGE,SHOPS,BRIGHT],"Liberdade":[VILLAGE,SHOPS,BRIGHT],
	"Avenida Paulista":[CORPORATE,SHOPS,MODERN],
}
const SHOPPING := [LOJAS_A,LOJAS_B,LOJAS_C]
const CLASSIC := [ESTUQUE,BALCAO,DECO,TIJOLO,AZULEJO,GALPAO,ECLETICO]
const SLICK := [VIDRO,GRANITO,BRISE]

var near := {}
var details := {}
var far := {}
var luck := RandomNumberGenerator.new()

# --- faces --------------------------------------------------------------------

static func paint(tint: Color,piece: int) -> Color:
	return Color(tint.r,tint.g,tint.b,piece/255.0)

# Corners with where they are on the piece, in any order around: the front is where `out` is.
func face(into: Dictionary,p: Array[Vector3],uv: Array[Vector2],ink: Color,out: Vector3) -> void:
	var cross := (p[2]-p[0]).cross(p[1]-p[0])
	if cross.length_squared()<1e-9:
		return
	var order := [0,1,2] if cross.dot(out)>=0 else [0,2,1]
	var key := Plan.sector((p[0]+p[1]+p[2])/3)
	if not into.has(key):
		into[key] = [PackedVector3Array(),PackedVector3Array(),PackedColorArray(),PackedVector2Array()]
	var piece: Array = into[key]
	var normal := out.normalized()
	for k: int in order:
		piece[0].append(p[k])
		piece[1].append(normal)
		piece[2].append(ink)
		piece[3].append(uv[k])

func quad(into: Dictionary,a: Vector3,b: Vector3,c: Vector3,d: Vector3,ink: Color,out: Vector3,from := Vector2.ZERO,to := Vector2.ONE) -> void:
	# a and b below, c over b, d over a. On the piece, from the lower left to the upper right.
	var ua := Vector2(from.x,-from.y)
	var ub := Vector2(to.x,-from.y)
	var uc := Vector2(to.x,-to.y)
	var ud := Vector2(from.x,-to.y)
	face(into,[a,b,c],[ua,ub,uc],ink,out)
	face(into,[a,c,d],[ua,uc,ud],ink,out)

# An upright rectangle over the line from p to q.
func wall(into: Dictionary,p: Vector2,q: Vector2,low: float,high: float,ink: Color,out: Vector2,from: Vector2,to: Vector2) -> void:
	if high-low<0.02 or p.distance_to(q)<0.02:
		return
	quad(into,Vector3(p.x,low,p.y),Vector3(q.x,low,q.y),Vector3(q.x,high,q.y),Vector3(p.x,high,p.y),ink,Vector3(out.x,0,out.y),from,to)

# The same with a surface that is measured in metres, four to a piece.
func plain(into: Dictionary,p: Vector2,q: Vector2,low: float,high: float,ink: Color,out: Vector2,size := 4.0,start := 0.0) -> void:
	wall(into,p,q,low,high,ink,out,Vector2(start,low)/size,Vector2(start+p.distance_to(q),high)/size)

func roof(into: Dictionary,line: PackedVector2Array,high: float,ink: Color,size: float) -> bool:
	var order := Geometry2D.triangulate_polygon(line)
	for i in range(0,order.size(),3):
		var p: Array[Vector3] = []
		var uv: Array[Vector2] = []
		for k in 3:
			var q := line[order[i+k]]
			p.append(Vector3(q.x,high,q.y))
			uv.append(q/size)
		face(into,p,uv,ink,Vector3.UP)
	return not order.is_empty()

func box(into: Dictionary,at: Vector3,size: Vector3,turn: float,ink: Color,lid: Color) -> void:
	var x := Vector2.from_angle(turn)
	var z := x.orthogonal()
	var c := Vector2(at.x,at.z)
	var corner := [c-x*size.x/2-z*size.z/2,c+x*size.x/2-z*size.z/2,c+x*size.x/2+z*size.z/2,c-x*size.x/2+z*size.z/2]
	for i in 4:
		var p: Vector2 = corner[i]
		var q: Vector2 = corner[(i+1)%4]
		plain(into,p,q,at.y,at.y+size.y,ink,(p+q)/2-c)
	roof(into,PackedVector2Array(corner),at.y+size.y,lid,4)

# A ledge along a wall: its front and what is seen from below, or from above.
func ledge(p: Vector2,q: Vector2,low: float,high: float,deep: float,ink: Color,out: Vector2,over := false) -> void:
	var o := out.normalized()*deep
	plain(details,p+o,q+o,low,high,ink,out)
	for y: Array in ([[low,Vector3.DOWN],[high,Vector3.UP]] if over else [[low,Vector3.DOWN]]):
		quad(details,Vector3(p.x,y[0],p.y),Vector3(q.x,y[0],q.y),Vector3(q.x+o.x,y[0],q.y+o.y),Vector3(p.x+o.x,y[0],p.y+o.y),ink,y[1],Vector2.ZERO,Vector2(p.distance_to(q),deep)/4)

func pick(shares: Dictionary) -> int:
	var sum := 0.0
	for k: int in shares:
		sum += shares[k]
	var at := luck.randf()*sum
	for k: int in shares:
		at -= shares[k]
		if at<=0:
			return k
	return shares.keys()[-1]

# --- one house ------------------------------------------------------------------

# Height of the ground floor, storeys over it, and all that is chosen for a house.
# `high` is the highest ground beside it, `up` how tall it is meant to be.
func plan(middle: Vector2,high: float,up: float,least := -INF) -> Dictionary:
	luck.seed = hash([1429,roundi(middle.x*10),roundi(middle.y*10)])
	var quarter: Array = QUARTERS[Plan.nearest_district(Vector3(middle.x,0,middle.y))]
	# The Paulista is what stands along it, whatever is closer.
	if middle.y>700:
		quarter = QUARTERS["Avenida Paulista"]
	var storeys := maxi(1,roundi(up/STOREY)-1)
	var base := high+GROUND
	var piece := pick(quarter[0][0 if storeys<5 else (1 if storeys<9 else 2)])
	var paints: Array = quarter[2]
	if piece==TIJOLO or piece==GALPAO:
		paints = BRICK
	elif piece==GRANITO:
		paints = STONE
	elif piece==PAINEL:
		paints = PANELS
	elif piece==VIDRO:
		paints = FRAME
	elif piece==DECO:
		paints = OLD if luck.randf()<0.5 else STONE
	var tint: Color = paints[luck.randi()%paints.size()]
	var edge := 1.5 if piece in CLASSIC else (0.7 if piece in SLICK else 1.1)
	var top := base+storeys*STOREY
	while top+edge<least:
		storeys += 1
		top += STOREY
	var ground := pick(quarter[1])
	if piece in SLICK and luck.randf()<0.8 or quarter[0]==HOMES and luck.randf()<0.35:
		ground = TERREO_NOVO
	elif quarter[0]==HISTORIC and piece in CLASSIC and luck.randf()<0.42:
		ground = TERREO_ANTIGO
	return {"piece":piece,"ground":ground,"tint":tint,"trim":(CONCRETE if piece==PAINEL else tint).lerp(Color.WHITE,0.55),"dark":tint.darkened(0.25),
		# What the shops and the sides are painted with.
		"plain":CONCRETE.lightened(0.3) if piece==PAINEL else tint,"high":high,"base":base,"top":top,"storeys":storeys,
		"roof":top+edge,"shops":quarter[1],"bazaar":quarter[1]==BAZAARS,"canopy":ground in SHOPPING+[TERREO_NOVO] and not (piece in CLASSIC and piece!=DECO) and luck.randf()<0.45,
		"awning":Color(1,1,1),"tiles":storeys<=2 and piece in CLASSIC,"seed":luck.randi()}

# Neighbouring walls that go on more or less straight, each as a line of points from
# left to right as they are seen from the street.
static func chains(walls: Array) -> Array:
	var out := []
	var line := []
	for w: Array in walls:
		var a: Vector2 = w[0]
		var c: Vector2 = w[1]
		if not line.is_empty() and line[-1].distance_to(a)<0.02 and (line[-1]-line[-2]).normalized().dot((c-a).normalized())>0.94:
			line.append(c)
			continue
		if not line.is_empty():
			out.append(line)
		line = [a,c]
	if not line.is_empty():
		out.append(line)
	if out.size()>1 and out[-1][-1].distance_to(out[0][0])<0.02:
		var last: Array = out[-1]
		var first: Array = out[0]
		if (last[-1]-last[-2]).normalized().dot((first[1]-first[0]).normalized())>0.94:
			out[0] = last+first.slice(1)
			out.pop_back()
	return out

# The front of a house on a street. All lines run so that the house is on the same side:
# `out` says on which side the street is.
func front(house: Dictionary,line: Array,out: Vector2) -> void:
	# On which side of the line the street is, all along, however it bends.
	var way: Vector2 = line[1]-line[0]
	var hand := signf(way.orthogonal().dot(out))
	# From left to right, as the street sees it.
	if Vector3(-out.x,0,-out.y).cross(Vector3.UP).dot(Vector3(way.x,0,way.y))<0:
		line = line.duplicate()
		line.reverse()
		hand = -hand
	var at := [0.0]
	for i in line.size()-1:
		at.append(at[-1]+line[i].distance_to(line[i+1]))
	var long: float = at[-1]
	var ink := paint(house.tint,house.piece)
	var flat := paint(house.trim if house.piece==PAINEL else house.tint,LISO)
	var trim := paint(house.trim,LISO)
	var stone := paint(house.dark.lerp(CONCRETE,0.6),PEDRA)
	var windows := maxi(1,roundi(long/BAY))
	var blind := long<BAY*0.6
	var shops := maxi(1,roundi(long/SHOP))
	var closed := long<SHOP*0.6
	var ends := []
	for i in line.size()-1:
		var p: Vector2 = line[i]
		var q: Vector2 = line[i+1]
		var o := (q-p).orthogonal().normalized()*hand
		ends.append(o)
		var u := Vector2(at[i],at[i+1])/long*windows/2
		if blind:
			plain(near,p,q,house.base,house.roof,flat,o)
		else:
			wall(near,p,q,house.base,house.top,ink,o,Vector2(u.x,0),Vector2(u.y,house.storeys/2.0))
			plain(near,p,q,house.top,house.roof,flat,o)
		# From afar.
		var low := lowest(p,q)-FOOT
		var v := Vector2(at[i],at[i+1])/long*shops/2
		wall(far,p,q,low,house.base,stone if closed else paint(house.plain,house.ground),o,Vector2(v.x,(low-house.base)/8.4),Vector2(v.y,0))
		wall(far,p,q,house.base,house.roof,flat if blind else ink,o,Vector2(u.x,0),Vector2(u.y,(house.roof-house.base)/STOREY/2))
		# The line over the ground floor, and the end of the wall against the sky.
		if not house.piece in [VIDRO,BRISE,SACADA]:
			ledge(p,q,house.base-0.12,house.base+0.2,0.16,trim,o,true)
		if house.piece in CLASSIC:
			ledge(p,q,house.top+0.2,house.top+0.5,0.24,trim,o)
			ledge(p,q,house.top+0.5,house.top+0.85,0.5,trim,o,true)
		else:
			ledge(p,q,house.roof-0.35,house.roof,0.14,trim,o)
	if closed:
		for i in line.size()-1:
			plain(near,line[i],line[i+1],lowest(line[i],line[i+1])-FOOT,house.base,stone,ends[i])
		return
	# Shop by shop, each with its door at the height of the sidewalk.
	for k in shops:
		var from := long*k/shops
		var to := long*(k+1)/shops
		var spots := [from]
		for d: float in at:
			if d>from+0.02 and d<to-0.02:
				spots.append(d)
		spots.append(to)
		var floor_ := -INF
		for j in 6:
			var p := along(line,at,lerpf(from,to,j/5.0))
			floor_ = maxf(floor_,Relief.height(p.x,p.y))
		floor_ = minf(floor_,house.high)
		var room: float = house.base-floor_-GROUND
		var more := floori(room/STOREY+0.001)
		var rest := room-more*STOREY
		var shop := shop_of(house)
		var tile := Vector2(shop[1]%2,shop[1]/2)
		var out_here := Vector2.ZERO
		for j in spots.size()-1:
			var p := along(line,at,spots[j])
			var q := along(line,at,spots[j+1])
			var o := (q-p).orthogonal().normalized()*hand
			out_here = o
			var x := Vector2(spots[j]-from,spots[j+1]-from)/(to-from)
			plain(near,p,q,lowest(p,q)-FOOT,floor_,stone,o)
			wall(near,p,q,floor_,floor_+GROUND,paint(house.plain,shop[0]),o,(tile+Vector2(x.x,0))/2,(tile+Vector2(x.y,1))/2)
			if rest>0.02:
				plain(near,p,q,floor_+GROUND,floor_+GROUND+rest,flat,o)
			if more>0:
				var u := Vector2(spots[j],spots[j+1])/long*windows/2
				wall(near,p,q,floor_+GROUND+rest,house.base,flat if blind else ink,o,Vector2(u.x,-more/2.0),Vector2(u.y,0))
		if spots.size()==2:
			furnish(house,shop,along(line,at,from),along(line,at,to),floor_,out_here)
	if house.canopy:
		for i in line.size()-1:
			ledge(line[i],line[i+1],house.base-0.42,house.base-0.18,1.25,paint(house.trim,LISO),ends[i],true)
	if house.piece==SACADA and not blind:
		balconies(house,line,at,windows,hand)

func shop_of(house: Dictionary) -> Array:
	var piece: int = house.ground
	# A house has more than one kind of shop, and one of them may be closed.
	if piece in SHOPPING or piece==FECHADAS:
		piece = pick(house.shops)
	return [piece,luck.randi()%4]

static func along(line: Array,at: Array,d: float) -> Vector2:
	for i in at.size()-1:
		if d<=at[i+1]:
			return line[i].lerp(line[i+1],clampf(inverse_lerp(at[i],at[i+1],d),0,1))
	return line[-1]

static func lowest(p: Vector2,q: Vector2) -> float:
	var steps := maxi(1,ceili(p.distance_to(q)/3))
	var low := INF
	for k in steps+1:
		var m := p.lerp(q,float(k)/steps)
		low = minf(low,Relief.height(m.x,m.y))
	return low

# --- what stands out --------------------------------------------------------------

# An awning and a sign over one shop.
func furnish(house: Dictionary,shop: Array,p: Vector2,q: Vector2,low: float,out: Vector2) -> void:
	var u := (q-p).normalized()
	var o := out.normalized()
	var chance := 0.75 if house.bazaar else 0.42
	if shop[0] in SHOPPING and not house.canopy and luck.randf()<chance:
		var a := p+u*0.3
		var b := q-u*0.3
		var kind := luck.randi()%8
		var wide := Vector2(0,roundf(a.distance_to(b)))/8
		var high := low+2.98
		var reach := 1.15
		var drop := 0.55
		var ink := paint(Color.WHITE,TOLDOS)
		var c := a+o*reach
		var d := b+o*reach
		var slope := Vector3(o.x*drop,reach,o.y*drop)
		quad(details,Vector3(c.x,high-drop,c.y),Vector3(d.x,high-drop,d.y),Vector3(b.x,high,b.y),Vector3(a.x,high,a.y),ink,slope,Vector2(wide.x,(kind+0.2)/8.0),Vector2(wide.y,(kind+0.98)/8.0))
		quad(details,Vector3(c.x,high-drop,c.y),Vector3(d.x,high-drop,d.y),Vector3(b.x,high,b.y),Vector3(a.x,high,a.y),paint(Color(0.55,0.55,0.6),TOLDOS),-slope,Vector2(wide.x,(kind+0.2)/8.0),Vector2(wide.y,(kind+0.98)/8.0))
		quad(details,Vector3(c.x,high-drop-0.24,c.y),Vector3(d.x,high-drop-0.24,d.y),Vector3(d.x,high-drop,d.y),Vector3(c.x,high-drop,c.y),ink,Vector3(o.x,0,o.y),Vector2(wide.x,(kind+0.2)/8.0),Vector2(wide.y,(kind+0.5)/8.0))
	if shop[0]!=TERREO_NOVO and shop[0]!=TERREO_ANTIGO and luck.randf()<(0.5 if house.bazaar else 0.26):
		blade(p,o,low,luck.randi()%16,luck.randf()<0.5)

# A board that sticks out over the sidewalk, to be read from both sides.
func blade(p: Vector2,o: Vector2,low: float,which: int,tall: bool) -> void:
	var size := Vector2(0.55,2.2) if tall else Vector2(1.5,0.42)
	var foot := low+(4.3 if tall else 3.3)
	var a := p+o*0.18
	var b := p+o*(0.18+size.x)
	var tile := Vector2(which%2*0.5,which/2*0.125)
	var ink := paint(Color.WHITE,PLACAS)
	var side := Vector3(-o.y,0,o.x)
	for s: float in [1.0,-1.0]:
		var n := side*s
		var shift := Vector2(n.x,n.z)*0.05
		# Which end is on the left for who looks at this side.
		var right := (-n).cross(Vector3.UP)
		var l := a if right.dot(Vector3(o.x,0,o.y))>0 else b
		var r := b if l==a else a
		l += shift
		r += shift
		var p1 := Vector3(l.x,foot,l.y)
		var p2 := Vector3(r.x,foot,r.y)
		var up := Vector3.UP*size.y
		var t0 := Vector2(tile.x,-tile.y)
		var t1 := Vector2(tile.x+0.5,-tile.y)
		var t2 := Vector2(tile.x+0.5,-tile.y-0.125)
		var t3 := Vector2(tile.x,-tile.y-0.125)
		if tall:
			# Read upwards.
			face(details,[p2,p2+up,p1+up],[t0,t1,t2],ink,n)
			face(details,[p2,p1+up,p1],[t0,t2,t3],ink,n)
		else:
			face(details,[p1,p2,p2+up],[t0,t1,t2],ink,n)
			face(details,[p1,p2+up,p1+up],[t0,t2,t3],ink,n)
	var e := b+o*0.002
	quad(details,Vector3(e.x,foot,e.y)-side*0.05,Vector3(e.x,foot,e.y)+side*0.05,Vector3(e.x,foot+size.y,e.y)+side*0.05,Vector3(e.x,foot+size.y,e.y)-side*0.05,paint(Color("55585a"),LISO),Vector3(o.x,0,o.y))

# The balconies of the first storeys really stand out.
func balconies(house: Dictionary,line: Array,at: Array,windows: int,hand: float) -> void:
	var long: float = at[-1]
	var trim := paint(house.trim,LISO)
	var glass := paint(Color("a9cbd0"),VIDRO_LISO)
	for k in windows:
		var a := along(line,at,long*(k+0.05)/windows)
		var b := along(line,at,long*(k+0.95)/windows)
		var o := (b-a).orthogonal().normalized()*hand
		for f in mini(3,house.storeys):
			var y: float = house.base+f*STOREY
			ledge(a,b,y-0.06,y+0.14,0.85,trim,o,true)
			plain(details,a+o*0.8,b+o*0.8,y+0.14,y+1.1,glass if house.seed%2 else trim,o)
			for s: Array in [[a,a-b],[b,b-a]]:
				plain(details,s[0],s[0]+o*0.85,y-0.06,y+1.1,trim,s[1])

# On a side that faces nobody's window: paint, stains and sometimes a picture.
func party(house: Dictionary,p: Vector2,q: Vector2,low: float,out: Vector2) -> void:
	var way := q-p
	if Vector3(-out.x,0,-out.y).cross(Vector3.UP).dot(Vector3(way.x,0,way.y))<0:
		var t := p
		p = q
		q = t
	var ink := paint(house.plain.lerp(CONCRETE,0.25),EMPENA)
	var wide := p.distance_to(q)
	var up: float = house.roof-low
	for into: Dictionary in [near,far]:
		wall(into,p,q,low,house.roof,ink,out,Vector2(0,low/(STOREY*2)),Vector2(wide/(BAY*2),house.roof/(STOREY*2)))
	if wide>10 and up>11 and luck.randf()<0.3:
		var size := minf(minf(wide,up)-1.4,17)
		var u := (q-p).normalized()
		var a := p+u*(wide-size)/2+out.normalized()*0.06
		var foot: float = house.roof-0.7-size
		var picture := paint(Color.WHITE,MURAL_A if luck.randf()<0.5 else MURAL_B)
		for into: Dictionary in [near,far]:
			wall(into,a,a+u*size,foot,foot+size,picture,out,Vector2.ZERO,Vector2.ONE)

# The roof, and what stands on it.
func crown(house: Dictionary,line: PackedVector2Array) -> bool:
	var ink := paint(Color("c4664a") if house.tiles else Color("e4dfd6"),TELHA if house.tiles else LAJE)
	var fine := roof(near,line,house.roof,ink,4.0 if house.tiles else 8.0)
	roof(far,line,house.roof,ink,4.0 if house.tiles else 8.0)
	if house.storeys<4 or not fine:
		return fine
	var middle := Vector2.ZERO
	var most := 0
	for i in line.size():
		middle += line[i]/line.size()
		if line[i].distance_to(line[(i+1)%line.size()])>line[most].distance_to(line[(most+1)%line.size()]):
			most = i
	var turn := (line[(most+1)%line.size()]-line[most]).angle()
	var size := Vector3(luck.randf_range(3.5,6),luck.randf_range(2.6,3.8),luck.randf_range(3,4.6))
	# Only where it is well inside.
	var reach := Vector2(size.x,size.z).length()/2+0.5
	for i in line.size():
		if Geometry2D.get_closest_point_to_segment(middle,line[i],line[(i+1)%line.size()]).distance_to(middle)<reach:
			return fine
	if not Geometry2D.is_point_in_polygon(middle,line):
		return fine
	for into: Dictionary in [near,far]:
		box(into,Vector3(middle.x,house.roof,middle.y),size,turn,paint(house.trim,LISO),paint(CONCRETE,LAJE))
	if luck.randf()<0.35:
		box(near,Vector3(middle.x,house.roof+size.y,middle.y),Vector3(0.16,luck.randf_range(5,11),0.16),turn,paint(Color("c8503a") if luck.randf()<0.5 else Color("8b9299"),LISO),paint(Color("8b9299"),LISO))
	return fine
