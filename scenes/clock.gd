extends "sheet.gd"
# What is left of the match, in the middle of the top. The server counts it.
const WIDE := 136.0
const TALL := 52.0
# Seconds of a match, shown until it starts.
const WHOLE := 600
# From here on it is red.
const LAST := 30
var net: Node
var top := 20.0
var shown := -1

func setup(language: RefCounted,client: Node) -> void:
	prepare(language)
	net = client

func box() -> Rect2:
	return Rect2((size.x-WIDE)/2,top,WIDE,TALL)

func seconds() -> int:
	match net.phase:
		net.Phase.RUNNING: return ceili(net.left())
		net.Phase.OVER: return 0
	return WHOLE

static func words(time: int) -> String:
	return "%02d:%02d" % [time/60,time%60]

func _process(_dt: float) -> void:
	var now := seconds()
	if now!=shown:
		shown = now
		queue_redraw()

func _draw() -> void:
	var at := box()
	var late: bool = shown<=LAST and net.phase==net.Phase.RUNNING
	plate(at.grow_individual(2,2,2,2),PAPER)
	plate(at,RED if late else INK)
	plate(Rect2(at.position,Vector2(WIDE,6)),PAPER if late else GOLD)
	text(at.position+Vector2(0,(TALL-font.get_height(38))/2+2),words(shown),38,PAPER,WIDE,HORIZONTAL_ALIGNMENT_CENTER)
