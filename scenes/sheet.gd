extends Control
# What everything drawn on the game screen has in common: the letters and the leaning
# plates behind them.
const INK := Color("101319")
const GOLD := Color("ffd426")
const TEAL := Color("1ce8b5")
const PAPER := Color("f8fafc")
const PALE := Color("d5dde8")
const RED := Color("ef3e36")
# One for each seat of a match, the same in every phone.
const CREW := [Color("ff6b5e"),Color("4aa8ff"),Color("62d66b"),Color("ffb02e"),Color("c77dff"),Color("2fd9c4"),Color("ff7ad9"),Color("b8e04a"),Color("a3adff"),Color("e8c39e")]
var lang: RefCounted
var font := FontVariation.new()

func prepare(language: RefCounted) -> void:
	lang = language
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.75

func text(at: Vector2,words: String,pixels: int,color := Color.WHITE,wide := -1.0,align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if wide>0:
		words = fit(words,pixels,wide)
	draw_string(font,(at+Vector2(0,font.get_ascent(pixels))).round(),words,align,wide,pixels,color)

func fit(words: String,pixels: int,wide: float) -> String:
	if width(words,pixels)<=wide:
		return words
	while words.length()>1 and width(words+"…",pixels)>wide:
		words = words.left(-1)
	return words.strip_edges()+"…"

func width(words: String,pixels: int) -> float:
	return font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x

func plate(box: Rect2,color: Color) -> void:
	var lean := box.size.y*0.06
	draw_colored_polygon(PackedVector2Array([box.position+Vector2(lean,0),Vector2(box.end.x+lean,box.position.y),box.end-Vector2(lean,0),Vector2(box.position.x-lean,box.end.y)]),color)
