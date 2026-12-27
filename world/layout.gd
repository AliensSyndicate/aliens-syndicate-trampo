extends RefCounted
# Street furniture as data: [kind, x, z, turn]. Breakable, on the sidewalks.
const Kind = preload("traffic_body.gd").Kind

static func props() -> Array:
	var list := []
	for side in [-1,1]:
		for end in [-1,1]:
			for i in 5:
				list.append([Kind.CONE,side*7.15,end*(24+i*3),0.0])
			list.append([Kind.BARRICADE,side*9.4,end*45,0.0])
	for side in [-1,1]:
		var turn := 0.0 if side>0 else PI
		for end in [-1,1]:
			for i in 4:
				# Lamps lean over the avenue and over the inner side of the outer streets.
				list.append([Kind.POLE,side*8.9,end*(26+i*23),turn])
				list.append([Kind.POLE,side*71.1,end*(26+i*23),turn+PI])
				list.append([Kind.TREE,side*10,end*(14+i*23),0.0])
				list.append([Kind.TREE,side*70,end*(14+i*23),0.0])
			for i in range(-3,4):
				list.append([Kind.TREE,side*40+i*6,end*10.3,0.0])
			for z in [31,78]:
				list.append([Kind.CART,side*10.2,end*z,side*PI/2])
	return list
