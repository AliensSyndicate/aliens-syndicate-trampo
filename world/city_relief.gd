extends RefCounted
# Altura do chão da cidade em qualquer ponto. É a mesma superfície de onde saem as
# ruas, as calçadas e os quarteirões: ver roads/relief.gd e roads/altimetry.gd.
#   - Várzea do Tamanduateí -> ~ -10 m
#   - Vale do Anhangabaú e Praça da Bandeira -> ~ 0 a 3 m
#   - Centro Histórico e Sé -> ~ +11 m
#   - Espigão da Avenida Paulista -> ~ +45 m
const Ground = preload("roads/relief.gd")

static func terrain(x: float,z: float) -> float:
	if Ground.field.is_empty():
		Ground.open()
	return Ground.height(x,z)
