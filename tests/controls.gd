class_name TestControls
extends SceneTree
# The layouts of the buttons: chosen in the settings, remembered, in the right
# order on every kind of screen, and doing the same under any combination of fingers.
const Router = preload("../services/scene_router.gd")
const Preferences = preload("../services/preferences.gd")
const Controls = preload("../scenes/controls.gd")
const ORDER := {"default":["left","brake","brake2","right"],"alternative":["brake","reverse","left","right"],"reversed":["left","right","reverse","brake"]}
var failed := false
var hud: Control
var tour: Node3D

func check(ok: bool,title: String,detail: Variant = "") -> void:
	print("PASS " if ok else "FAIL ",title," ",detail)
	failed = failed or not ok

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Router.unlocked = true
	Preferences.place = "user://test_controls.cfg"
	check(Controls.chosen()=="default","layout 01 for who has never chosen")
	Preferences.write("controls","something else")
	check(Controls.chosen()=="default","and for a choice that no longer exists")
	Preferences.write("vehicle","van")
	for id: String in ["alternative","reversed","default"]:
		change_scene_to_file("res://scenes/home.tscn")
		await scene_changed
		current_scene.open(preload("../scenes/settings.gd"))
		await process_frame
		var cards: Dictionary = current_scene.sheet.cards
		cards[id].pressed.emit()
		check(cards.values().filter(func(c): return c.on).size()==1 and cards[id].on,id+": marked in the settings")
		if id=="alternative":
			await fits()
			await vibration()
			await camera_setting()
		current_scene.close()
		check(Controls.chosen()==id and Preferences.read("vehicle","")=="van",id+": remembered, and nothing else was lost")
		change_scene_to_file("res://scenes/game.tscn")
		await scene_changed
		hud = current_scene.get_node("HUD")
		tour = current_scene.get_node("Tour")
		await go(10)
		await place(id)
		await fingers(id)
		await drives(id)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Preferences.place))
	quit(int(failed))

func go(steps: int) -> void:
	for i in steps:
		await physics_frame

const SCREENS := [Vector2i(1280,720),Vector2i(1520,720),Vector2i(1600,720),Vector2i(1280,960)]

func fits() -> void:
	var wrong := []
	var before := root.size
	for extent: Vector2i in SCREENS:
		root.size = extent
		var texts: Dictionary = current_scene.lang.messages
		for language in ["en","pt-BR","es"]:
			current_scene.close()
			await process_frame
			current_scene.lang.messages = {"en":texts[language],"pt-BR":texts[language],"es":texts[language]}
			current_scene.open(preload("../scenes/settings.gd"))
			for i in 3:
				await process_frame
			var sheet: Control = current_scene.sheet
			var all: Array = sheet.cards.values()+[sheet.graphics,sheet.vibration,sheet.camera,sheet.privacy,current_scene.leave,sheet.title]
			for i in all.size():
				var box: Rect2 = all[i].get_global_rect()
				if not Rect2(Vector2.ZERO,sheet.size).encloses(box):
					wrong.append([extent,language,"outside",i])
				for k in i:
					if box.intersects(all[k].get_global_rect()):
						wrong.append([extent,language,"overlap",i,k])
			var font: Font = sheet.get_theme_default_font()
			for card in sheet.cards.values():
				if font.get_string_size(card.caption,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x>card.size.x-36:
					wrong.append([extent,language,card.caption])
		current_scene.lang.messages = texts
	root.size = before
	check(wrong.is_empty(),"the settings fit on every screen, in every language",wrong.slice(0,4))

func vibration() -> void:
	var b: Button = current_scene.sheet.vibration
	var first := b.text
	b.pressed.emit()
	check(b.text!=first and Preferences.read("vibration",true)==false,"vibration can be turned off",b.text)

func camera_setting() -> void:
	var b: Button = current_scene.sheet.camera
	var first := b.text
	b.pressed.emit()
	check(b.text!=first and Preferences.read("camera","default")=="close","camera angle can be toggled to close",b.text)
	b.pressed.emit()
	check(Preferences.read("camera","default")=="default","camera angle toggles back to default",b.text)

func place(id: String) -> void:
	var wrong := []
	var before := root.size
	var texts: Dictionary = hud.lang.messages
	for extent: Vector2i in SCREENS:
		root.size = extent
		for language in ["en","pt-BR","es"]:
			hud.lang.messages = {"en":texts[language],"pt-BR":texts[language],"es":texts[language]}
			for i in 3:
				await process_frame
			var x := -1.0
			for i in ORDER[id].size():
				var key: String = ORDER[id][i]
				var box: Rect2 = hud.buttons[key].get_global_rect()
				if box.position.x<=x:
					wrong.append([extent,language,key,"order"])
				x = box.end.x
				var first: bool = key in Controls.LAYOUTS[id][0]
				if (first and box.end.x>hud.size.x*0.4) or (not first and box.position.x<hud.size.x*0.6) or box.position.y<hud.size.y*0.7:
					wrong.append([extent,language,key,"side",box])
				if not Rect2(Vector2.ZERO,hud.size).grow(-20).encloses(box) or box.size!=Vector2(166,144):
					wrong.append([extent,language,key,"size",box])
	root.size = before
	hud.lang.messages = texts
	for i in 3:
		await process_frame
	check(wrong.is_empty(),id+": in its order, each under its thumb, on every screen",wrong.slice(0,4))

func at(key: String) -> Vector2:
	if key=="nitro":
		return hud.dash.nitro_area().get_center()
	return hud.buttons[key].get_global_rect().get_center()

func touch(finger: int,where: Vector2,down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = where
	event.pressed = down
	hud._input(event)

func slide(finger: int,where: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = where
	hud._input(event)

func held() -> Array:
	var keys: Array = tour.controls.keys()
	keys.sort()
	return keys

func fingers(id: String) -> void:
	var keys: Array = ORDER[id]+["nitro"]
	for key: String in keys:
		touch(0,at(key),true)
		var one := held()
		touch(0,at(key),false)
		check(one==[key.trim_suffix("2")] and held().is_empty(),id+": "+key+" answers at once and lets go at once",one)
	tour.trigger = false
	touch(0,at("brake"),true)
	touch(1,at("right"),true)
	touch(2,at("nitro"),true)
	check(held()==["brake","nitro","right"],id+": three fingers at the same time",held())
	touch(1,at("right"),false)
	check(held()==["brake","nitro"],id+": letting one go keeps the others",held())
	touch(0,at("brake"),false)
	touch(2,at("nitro"),false)
	# Every spot from one side of the group to the other answers something.
	for side: Array in hud.sides.filter(func(s): return s.size()>1):
		var from: Vector2 = at(side[0])
		var to: Vector2 = at(side[1])
		var seen := []
		touch(0,from,true)
		for i in 101:
			slide(0,from.lerp(to,i/100.0))
			if seen.is_empty() or seen.back()!=held():
				seen.append(held())
		touch(0,to,false)
		var one: Array = [side[0].trim_suffix("2")]
		var other: Array = [side[1].trim_suffix("2")]
		var both: Array = one+other
		both.sort()
		var drift := ("brake" in side or "brake2" in side) and ("left" in side or "right" in side)
		check(seen==([one,both,other] if drift else [one,other]) ,id+": sliding from "+side[0]+" to "+side[1],seen)
	# Nitro is asked for once for each touch, however much the finger moves.
	tour.trigger = false
	touch(0,at("nitro"),true)
	var asked: bool = tour.trigger
	tour.trigger = false
	slide(0,at("nitro")+Vector2(12,8))
	check(asked and not tour.trigger,id+": nitro is asked for once")
	touch(0,at("nitro"),false)
	touch(0,at("left"),true)
	hud.action("pause")
	check(held().is_empty() and hud.fingers.is_empty(),id+": a pause lets everything go")
	touch(0,at("left"),true)
	check(held().is_empty(),id+": nothing is driven during it")
	hud.action("pause")
	touch(0,at("left"),false)

# On the street, from the touch to the car.
func drives(id: String) -> void:
	for key: String in ["left","right"]:
		hud.action("restart")
		await go(100)
		var before: float = tour.car.rotation.y
		touch(0,at(key),true)
		await go(12)
		touch(0,at(key),false)
		var turned: float = angle_difference(before,tour.car.rotation.y)
		check(turned>0.05 if key=="left" else turned< -0.05,id+": "+key+" turns the car that way",snappedf(turned,0.01))
	if id=="default":
		hud.action("restart")
		await go(110)
		var before_tap: float = tour.car.rotation.y
		touch(0,at("left"),true)
		await go(6)
		var tap_lock: float = absf(tour.car.lock)
		touch(0,at("left"),false)
		var tap_turn: float = absf(angle_difference(before_tap,tour.car.rotation.y))
		hud.action("restart")
		await go(110)
		var before_mid: float = tour.car.rotation.y
		touch(0,at("left"),true)
		await go(18)
		var mid_lock: float = absf(tour.car.lock)
		var mid_slide: float = tour.car.slide
		touch(0,at("left"),false)
		var mid_turn: float = absf(angle_difference(before_mid,tour.car.rotation.y))
		hud.action("restart")
		await go(110)
		var before_whip: float = tour.car.rotation.y
		touch(0,at("left"),true)
		var whip_slide := 0.0
		var whip_drift := false
		for i in 48:
			await go(1)
			whip_slide = maxf(whip_slide,tour.car.slide)
			whip_drift = whip_drift or tour.car.drift
		var whip_lock: float = absf(tour.car.lock)
		touch(0,at("left"),false)
		var whip_turn: float = absf(angle_difference(before_whip,tour.car.rotation.y))
		check(tap_turn>0.01 and tap_turn<0.05 and tap_lock<0.22 and mid_lock>tap_lock*2.0 and mid_slide==0.0 and mid_turn>tap_turn*4.0 and whip_lock>0.99 and whip_slide>0.9 and whip_drift and whip_turn>mid_turn*5.0,id+": hold time scales from nudge to cavalinho de pau",[snappedf(tap_turn,0.001),snappedf(mid_turn,0.01),snappedf(whip_turn,0.01),snappedf(tap_lock,0.01),snappedf(mid_lock,0.01),snappedf(whip_slide,0.01)])
		# Switching direction mid-hold starts gentle again instead of whipping at full lock.
		hud.action("restart")
		await go(110)
		touch(0,at("left"),true)
		await go(48)
		touch(0,at("right"),true)
		await go(3)
		var swap_lock: float = absf(tour.car.lock)
		touch(0,at("right"),false)
		check(swap_lock<=0.25,id+": switching direction resets to gentle steer",snappedf(swap_lock,0.01))
		# In the default layout, one brake stops & unlocks look-around; both brakes reverse.
		hud.action("restart")
		await go(60)
		touch(0,at("brake"),true)
		await go(180)
		var one_parks: bool = tour.hold_brake and not tour.car.reversing and tour.car.speed<0.1
		var look_from := Vector2(hud.size.x*0.5,hud.size.y*0.35)
		touch(2,look_from,true)
		slide(2,look_from+Vector2(180,-40))
		await go(2)
		var orbited: bool = tour.look_active and absf(tour.look_yaw)>0.5
		touch(2,look_from+Vector2(180,-40),false)
		touch(1,at("brake2"),true)
		await go(60)
		var both_reverse: bool = not tour.hold_brake and not tour.look_active and tour.car.reversing
		touch(1,at("brake2"),false)
		await go(120)
		var release_one_stops: bool = tour.hold_brake and not tour.car.reversing and tour.car.speed<0.1
		touch(0,at("brake"),false)
		check(one_parks and orbited and both_reverse and release_one_stops,id+": one brake parks + looks around, both reverse",[one_parks,orbited,both_reverse,release_one_stops,snappedf(tour.look_yaw,0.01)])
		# brake2 alone also parks without reversing.
		hud.action("restart")
		await go(60)
		touch(0,at("brake2"),true)
		await go(180)
		var brake2_parks: bool = tour.hold_brake and not tour.car.reversing and tour.car.speed<0.1
		touch(0,at("brake2"),false)
		check(brake2_parks,id+": brake2 alone also parks without reversing",[brake2_parks,snappedf(tour.car.speed,0.01)])
	else:
		# Dedicated reverse pedal beside brake: brake parks & looks around, reverse backs up.
		hud.action("restart")
		await go(60)
		touch(0,at("brake"),true)
		await go(180)
		var parks: bool = tour.hold_brake and not tour.car.reversing and tour.car.speed<0.1
		var look_from := Vector2(hud.size.x*0.5,hud.size.y*0.35)
		touch(2,look_from,true)
		slide(2,look_from+Vector2(180,-40))
		await go(2)
		var orbited: bool = tour.look_active and absf(tour.look_yaw)>0.5
		touch(2,look_from+Vector2(180,-40),false)
		touch(0,at("brake"),false)
		touch(0,at("reverse"),true)
		await go(30)
		var backs_up: bool = tour.force_reverse and not tour.hold_brake and not tour.look_active and tour.car.reversing
		touch(0,at("reverse"),false)
		check(parks and orbited and backs_up,id+": brake parks + looks around, reverse backs up",[parks,orbited,backs_up])
	hud.action("restart")
	await go(110)
	var thumbs: Array = hud.sides[0]
	if id=="default":
		touch(0,at(thumbs[0]).lerp(at(thumbs[1]),0.5),true)
	else:
		touch(0,at("brake"),true)
		touch(1,at("left"),true)
	await go(20)
	check(tour.car.slide>0.5,id+": drifts to the left"+(" with one thumb" if id=="default" else ""),snappedf(tour.car.slide,0.01))
	touch(0,at("brake"),false)
	touch(1,at("left"),false)
