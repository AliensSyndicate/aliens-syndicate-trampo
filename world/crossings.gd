extends RefCounted
const Plan = preload("city_plan.gd")
const Relief = Plan.Relief
const CityMesh = preload("city_mesh.gd")
const CONCRETE := Color("9ca5b3")
const LINING := Color("657381")
const SOFFIT := Color("414f62")
const BAND := Color("f6bf49")
const DOWN := Vector3.DOWN*Relief.SLAB
var city: CityMesh

func _init(target: CityMesh) -> void:
	city = target

# A geometria de contenção recebe os mesmos vértices das duas pistas.
# Cada face voltada para o vão também é sólida para o carro e a câmera.
func barrier(a: Vector3,b: Vector3) -> void:
	var up := Vector3.UP*1.15
	var trim := Vector3.UP*0.18
	for pair in [[a,b],[b,a]]:
		var p: Vector3 = pair[0]
		var q: Vector3 = pair[1]
		city.quad(p,q,q+up,p+up,CONCRETE,true)
		city.quad(p+up,q+up,q+up+trim,p+up+trim,BAND,true)

func retaining(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	var u := a.lerp(d,0.33)
	var v := b.lerp(c,0.33)
	var w := a.lerp(d,0.37)
	var t := b.lerp(c,0.37)
	city.quad(a,b,v,u,LINING,true)
	city.quad(u,v,t,w,BAND,true)
	city.quad(w,t,c,d,CONCRETE,true)

func fascia(a: Vector3,b: Vector3) -> void:
	city.quad(a+DOWN,b+DOWN,b,a,LINING,true)
	barrier(a,b)

# Vale e Nove. A pista inferior é contínua mesmo sob as lajes.
func trench(a: Vector3,b: Vector3,c: Vector3,d: Vector3,z0: float,z1: float) -> void:
	var entry := Vector3.DOWN*Relief.cutting(z0)
	var exit := Vector3.DOWN*Relief.cutting(z1)
	retaining(a+entry,d+exit,d,a)
	retaining(c+exit,b+entry,b,c)
	var span := Relief.cover((z0+z1)/2)
	if span==Vector2.ZERO:
		barrier(a,d)
		barrier(c,b)
		return
	city.quad(d+DOWN,c+DOWN,b+DOWN,a+DOWN,SOFFIT,true)
	if z0==span.x:
		fascia(a,b)
	if z1==span.y:
		fascia(c,d)

# Ligação Leste-Oeste. Rampas maciças e um tabuleiro vazado no trecho
# central. Pilares ficam nas calçadas, além do gabarito das faixas.
func express(a: Vector3,b: Vector3,c: Vector3,d: Vector3,x0: float,x1: float) -> void:
	var left := Vector3.UP*Relief.viaduct(x0)
	var right := Vector3.UP*Relief.viaduct(x1)
	var p := a+left
	var q := b+right
	var r := c+right
	var s := d+left
	if x1<=-Relief.SPAN or x0>=Relief.SPAN:
		retaining(a,b,q,p)
		retaining(c,d,s,r)
		barrier(p,q)
		barrier(r,s)
		if x1==-Relief.SPAN:
			retaining(b,c,r,q)
		if x0==Relief.SPAN:
			retaining(d,a,p,s)
	else:
		city.quad(s+DOWN,r+DOWN,q+DOWN,p+DOWN,SOFFIT,true)
		fascia(p,q)
		fascia(r,s)

func piers() -> void:
	for x in [-110,-63,-18,18,63,110]:
		for z in [195,209]:
			var center := Plan.point(x,z)-Vector3.UP*0.4
			var foot := [center+Vector3(-1,0,-1),center+Vector3(1,0,-1),
				center+Vector3(1,0,1),center+Vector3(-1,0,1)]
			for i in 4:
				var a: Vector3 = foot[i]
				var b: Vector3 = foot[(i+1)%4]
				city.quad(a,b,b+Vector3.UP*8.3,a+Vector3.UP*8.3,CONCRETE,true)
