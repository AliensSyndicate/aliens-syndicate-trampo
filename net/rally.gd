extends RefCounted
# A gathering of supporters: whether a match has one, when, where and of which club.
# It comes out of what all the players of a match already know, so all of them draw the
# same without a word more over the network: see the places of the start in grid.gd.
const CLUBS := ["Corinthians","Santos","São Paulo","Palmeiras"]
# How often a match has one, the seconds of the match between which it may begin, how
# long it lasts and how many are there.
const CHANCE := 0.75
const FROM := 60.0
const TO := 420.0
const LASTS := 150.0
const CROWD := 36

static func draw(places: PackedInt32Array) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = hash(places)
	return {
		happens=random.randf()<CHANCE,
		at=random.randf_range(FROM,TO),
		club=random.randi_range(0,CLUBS.size()-1),
		spot=random.randi(),
	}
