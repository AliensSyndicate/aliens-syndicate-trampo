extends SceneTree
const Streets = preload("../../world/streets.gd")
const Kind = preload("../../world/traffic_body.gd").Kind
func _initialize() -> void:
	var city: Streets = load("res://world/streets.res")
	city.unfold()
	for s in city.spots:
		if (s.at.x>=-525 and s.at.x<=-370 and s.at.y>=676) or (s.at.x>=-220 and s.at.x<=-78 and s.at.y>=582 and s.at.y<=602):
			print(s.id," ",Kind.keys()[s.kind] if s.kind<Kind.size() else "people"," ",s.at," ",snappedf(s.turn,0.01)," y ",snappedf(s.high,0.01))
	quit()
