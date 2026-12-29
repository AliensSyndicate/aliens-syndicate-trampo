extends "sheet.gd"
# Match countdown clock sitting at the top of the right column above the ranking.
const WIDE := 120.0
const TALL := 40.0
const WHOLE := 600
const LAST := 30
var net: Node
var top := 20.0
var right_x := -1.0
var shown := -1
var _bg := StyleBoxFlat.new()

func setup(language: RefCounted,client: Node) -> void:
	prepare(language)
	net = client
	_bg.set_corner_radius_all(8)
	_bg.set_border_width_all(2)
	_bg.anti_aliasing = true

func place(at_right: float,at_top: float) -> void:
	right_x = at_right
	top = at_top
	queue_redraw()

func box() -> Rect2:
	var x := (size.x-WIDE)/2.0 if right_x<0.0 else right_x-WIDE
	return Rect2(x,top,WIDE,TALL)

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
	_bg.bg_color = RED if late else Color(INK,0.92)
	_bg.border_color = PAPER if late else GOLD
	draw_style_box(_bg,at)
	var txt := words(shown)
	var y := at.position.y+(TALL-font.get_height(28))*0.5+font.get_ascent(28)
	draw_string(font,Vector2(at.position.x,y).round(),txt,HORIZONTAL_ALIGNMENT_CENTER,WIDE,28,PAPER)
