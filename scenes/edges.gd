extends RefCounted
# How close to the rim of the screen things may be. The game fills all of it. What is
# only looked at starts 20 pixels from the rim and steps aside for a camera or a notch.
# What is touched also stays out of the strip where the system waits for a swipe.
const RIM := 20.0
# Between a cutout and what steps aside.
const GAP := 8.0
# Width of that strip on Android, in 1/160 of an inch.
const SWIPE := 24.0
# Tests put another phone here: {cuts = [Rect2, …], swipe = pixels, foot = pixels}.
static var pretend := {}

static func mobile() -> bool:
	return pretend.is_empty() and OS.has_feature("mobile")

# Pixels of the interface for one of the display.
static func ratio(extent: Vector2) -> Vector2:
	return extent/Vector2(DisplayServer.window_get_size()).max(Vector2.ONE)

# The free part that the system tells, from each side: left, top, right and bottom.
static func insets(extent: Vector2) -> Vector4:
	var free := Rect2(DisplayServer.get_display_safe_area())
	var by := ratio(extent)
	return Vector4(free.position.x*by.x,free.position.y*by.y,extent.x-free.end.x*by.x,extent.y-free.end.y*by.y).max(Vector4.ZERO)

# Holes in the picture, in pixels of the interface.
static func cutouts(extent: Vector2) -> Array[Rect2]:
	var found: Array[Rect2] = []
	if not mobile():
		found.assign(pretend.get("cuts",[]))
		return found
	var by := ratio(extent)
	for hole: Rect2 in DisplayServer.get_display_cutouts():
		if hole.has_area():
			found.append(Rect2(hole.position*by,hole.size*by))
	if found.is_empty() and OS.has_feature("ios"):
		# Only the depth is known there, and it is the same on both sides. The notch is in
		# the middle of one of them.
		var free := insets(extent)
		if free.x>RIM:
			found.append(Rect2(0,extent.y*0.23,free.x,extent.y*0.54))
		if free.z>RIM:
			found.append(Rect2(extent.x-free.z,extent.y*0.23,free.z,extent.y*0.54))
	return found

# How far from the sides and from the bottom a button has to be.
static func grip(extent: Vector2) -> Vector2:
	var side: float = pretend.get("swipe",0.0)
	var foot: float = pretend.get("foot",0.0)
	if mobile():
		if OS.has_feature("android"):
			side = SWIPE*DisplayServer.screen_get_dpi()/160.0*ratio(extent).x
		else:
			foot = insets(extent).w
	return Vector2(maxf(RIM,side),maxf(RIM,foot))

# The same box beside the cutouts that it touches.
static func clear(box: Rect2,cuts: Array[Rect2],extent: Vector2) -> Rect2:
	for hole in cuts:
		if box.intersects(hole):
			box.position.x = hole.end.x+GAP if hole.get_center().x<extent.x/2 else hole.position.x-GAP-box.size.x
	return box

# The same for something round, which has nothing in its corners. A hole may take some
# of its rim, where it fades away.
static func clear_round(box: Rect2,cuts: Array[Rect2],extent: Vector2) -> Rect2:
	var middle := box.get_center()
	for hole in cuts:
		if middle.clamp(hole.position,hole.end).distance_to(middle)<box.size.x*0.2:
			return clear(box,[hole],extent)
	return box
