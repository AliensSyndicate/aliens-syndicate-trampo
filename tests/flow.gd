extends SceneTree
const Traffic = preload("../world/traffic.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	failed = failed or not ok

func run() -> void:
	var t := Traffic.new()
	root.add_child(t)
	var stopped := [false,false,false,false]
	var resumed := stopped.duplicate()
	var waited := {}
	var queue := false
	var previous := {}
	var violations := 0
	var near := 0
	var counts := {}
	var fps := 60 if "--60" in OS.get_cmdline_user_args() else 30
	for tick in 180*fps:
		var dt := 1.0/fps
		t.lights.step(dt)
		t.flow.advance(dt,t.lights)
		check_exclusive(t.lights.states)
		for lane in 4:
			var stationary := 0
			for car in t.flow.groups[lane]:
				var gap := t.flow.gap_to_stop(car)
				var go: bool = t.lights.states[0 if lane<2 else 1]==2
				if previous.get(car,-1.0)>=-0.01 and gap< -0.01 and t.lights.states[0 if lane<2 else 1]==0:
					violations += 1
				previous[car] = gap
				if car.cruise<0.05 and gap>=-0.01 and gap<40:
					stationary += 1
					if gap<0.2:
						stopped[lane] = true
						waited[car] = true
				if waited.has(car) and go and gap< -2:
					resumed[lane] = true
				car.next_slot = t.flow.slot(car)
			if stationary>=2:
				queue = true
		if tick%3!=0:
			continue
		for i in 40:
			var a := t.fleet[i]
			for j in range(i+1,40):
				var b := t.fleet[j]
				var delta := b.next_slot.origin-a.next_slot.origin
				if delta.length_squared()>81:
					continue
				var overlap := true
				for axis in [a.next_slot.basis.x,a.next_slot.basis.z,b.next_slot.basis.x,b.next_slot.basis.z]:
					if absf(axis.dot(delta)) >= radius(a,axis)+radius(b,axis)-0.02:
						overlap = false
						break
				if overlap:
					near += 1
					var key := str(a.lane)+"/"+str(b.lane)
					counts[key] = counts.get(key,0)+1
					if counts[key]<=2:
						print(key," ",a.next_slot.origin," ",b.next_slot.origin)
	check(not stopped.has(false),"all approaches stop")
	check(not resumed.has(false),"all approaches resume")
	check(queue,"queue formed")
	check(t.flow.changes>10,"lane changes")
	check(violations==0,"no red crossings "+str(violations))
	check(near==0,"no NPC overlap "+str(counts))
	quit(int(failed))

func radius(car: Node,axis: Vector3) -> float:
	return (absf(axis.dot(car.next_slot.basis.x))*car.size.x + absf(axis.dot(car.next_slot.basis.z))*car.size.z)*0.5

func check_exclusive(states: Array) -> void:
	if states[0]!=0 and states[1]!=0:
		failed = true
