extends RefCounted
# Gerador procedural de texturas de placas, bandeiras nobori e toldos da Liberdade.
# Sem arquivos externos: tudo criado em ImageTexture nítido com cache estático.

static var _cache := {}

static func get_torii_plaque() -> ImageTexture:
	if _cache.has("torii_plaque"):
		return _cache["torii_plaque"]
	var W := 512
	var H := 128
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color("1c1a1e"))
	# Moldura dourada dupla
	img.fill_rect(Rect2i(6, 6, W - 12, H - 12), Color("d9a838"))
	img.fill_rect(Rect2i(14, 14, W - 28, H - 28), Color("19161b"))
	img.fill_rect(Rect2i(20, 20, W - 40, H - 40), Color("c49228"))
	img.fill_rect(Rect2i(24, 24, W - 48, H - 48), Color("19161b"))
	# Texto "LIBERDADE" em dourado luminoso centralizado
	_stamp_text(img, "LIBERDADE", 48, 36, 9, Color("ffebb3"))
	# Selos laterais vermelhos (estética hanko)
	img.fill_rect(Rect2i(28, 52, 12, 24), Color("c82820"))
	img.fill_rect(Rect2i(W - 40, 52, 12, 24), Color("c82820"))
	var tex := ImageTexture.create_from_image(img)
	_cache["torii_plaque"] = tex
	return tex

static func get_stall_sign(key: String, label_pt: String, bg: Color) -> ImageTexture:
	var cid := "stall_" + key
	if _cache.has(cid):
		return _cache[cid]
	var W := 512
	var H := 160
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(bg)
	# Faixa creme superior e inferior sutil
	img.fill_rect(Rect2i(0, 0, W, 10), Color("f5eedc"))
	img.fill_rect(Rect2i(0, H - 10, W, 10), Color("f5eedc"))
	img.fill_rect(Rect2i(10, 10, 6, H - 20), Color("e6c88a"))
	img.fill_rect(Rect2i(W - 16, 10, 6, H - 20), Color("e6c88a"))
	# Estampa em estilo pincel japonês estilizado (traços brancos) + tigela/ícone à direita
	_draw_jp_motif(img, key, 34, 28, Color("fbf6ea"))
	_draw_food_icon(img, key, 392, 28, Color("f5c84b"))
	# Nome em português limpo e legível na base
	var scale := 6 if label_pt.length() <= 7 else 5
	var text_w := label_pt.length() * 5 * scale
	var tx := maxi(36, int((360 - text_w) * 0.5) + 20)
	_stamp_text(img, label_pt, tx, 100, scale, Color("fff6df"))
	var tex := ImageTexture.create_from_image(img)
	_cache[cid] = tex
	return tex

static func get_nobori(kind: int) -> ImageTexture:
	var cid := "nobori_%d" % kind
	if _cache.has(cid):
		return _cache[cid]
	var W := 128
	var H := 384
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	if kind == 0:
		# Bandeira Sakura & Ondas Seigaiha (vermelho cereja + azul marinho)
		img.fill(Color("b9222b"))
		img.fill_rect(Rect2i(0, H - 120, W, 120), Color("1f3a6e"))
		# Ondas brancas estilizadas na base
		for wy in [278, 314, 350]:
			var off := 0 if (wy / 36) % 2 == 0 else 28
			for wx in range(-28, W + 40, 56):
				_draw_ring(img, wx + off, wy, 26, 4, Color("f4f1ea"))
		# Flores de sakura rosa claro
		for f: Array in [[36, 62, 22], [88, 120, 26], [42, 188, 20], [92, 232, 18], [26, 134, 14]]:
			_draw_sakura(img, f[0], f[1], f[2], Color("ffd4e2"), Color("e85c88"))
		# Borda lateral branca fina
		img.fill_rect(Rect2i(0, 0, 5, H), Color("f7f2e8"))
		img.fill_rect(Rect2i(W - 5, 0, 5, H), Color("f7f2e8"))
	else:
		# Bandeira Bambu Verde sobre creme
		img.fill(Color("f2ead3"))
		img.fill_rect(Rect2i(0, 0, 6, H), Color("2f6b36"))
		img.fill_rect(Rect2i(W - 6, 0, 6, H), Color("2f6b36"))
		# Caule principal e secundário de bambu
		for seg in 6:
			var y0 := 30 + seg * 56
			img.fill_rect(Rect2i(42 + (seg % 2) * 2, y0, 12, 48), Color("3c823b"))
			img.fill_rect(Rect2i(39 + (seg % 2) * 2, y0 + 48, 18, 5), Color("235726"))
		for seg in 4:
			var y0 := 140 + seg * 56
			img.fill_rect(Rect2i(82, y0, 9, 48), Color("4f9940"))
			img.fill_rect(Rect2i(79, y0 + 48, 15, 4), Color("2d6629"))
		# Folhas diagonais de bambu
		for leaf: Array in [[52, 72, 1], [44, 128, -1], [54, 190, 1], [86, 160, 1], [80, 224, -1], [52, 270, 1], [88, 288, -1]]:
			_draw_bamboo_leaf(img, leaf[0], leaf[1], leaf[2], Color("2c6e2f"))
		# Selo vermelho sutil no topo
		img.fill_rect(Rect2i(84, 24, 22, 34), Color("c42820"))
	var tex := ImageTexture.create_from_image(img)
	_cache[cid] = tex
	return tex

static func get_striped_awning(a: Color, b: Color, sakura := false) -> ImageTexture:
	var cid := "awning_%s_%s_%s" % [a.to_html(false), b.to_html(false), str(sakura)]
	if _cache.has(cid):
		return _cache[cid]
	var W := 256
	var H := 128
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var stripe := 32
	for x in W:
		var col := a if (x / stripe) % 2 == 0 else b
		img.fill_rect(Rect2i(x, 0, 1, H), col)
	if sakura:
		img.fill(a)
		for f: Array in [[42, 46, 16], [116, 72, 20], [198, 42, 18], [238, 86, 14], [78, 96, 12]]:
			_draw_sakura(img, f[0], f[1], f[2], Color("ffcadb"), Color("d94575"))
	# Barra inferior escura para volume
	img.fill_rect(Rect2i(0, H - 10, W, 10), a.darkened(0.28))
	var tex := ImageTexture.create_from_image(img)
	_cache[cid] = tex
	return tex

static func get_lantern_ribbed(warm := true) -> ImageTexture:
	var cid := "lantern_ribbed_%s" % str(warm)
	if _cache.has(cid):
		return _cache[cid]
	var W := 128
	var H := 128
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		var v := float(y) / float(H - 1)
		# Gradiente quente do centro brilhante para as bordas âmbar/vermelho escuro
		var core := 1.0 - pow(absf(v * 2.0 - 1.0), 1.65)
		var base_col := Color("f7c059").lerp(Color("fff8e0"), core) if warm else Color("8f1110").lerp(Color("e62b22"), core)
		# Costelas horizontais finas de bambu (chochin autêntico!)
		var rib := 0.80 if (y % 16 == 0 or y % 16 == 1) else 1.0
		var col := Color(base_col.r * rib, base_col.g * rib, base_col.b * rib, 1.0)
		img.fill_rect(Rect2i(0, y, W, 1), col)
	if not warm:
		# Detalhe discreto de caligrafia / faixa escura nas laterais da lanterna vermelha
		img.fill_rect(Rect2i(58, 36, 12, 56), Color("241212"))
		img.fill_rect(Rect2i(54, 48, 20, 8), Color("241212"))
		img.fill_rect(Rect2i(56, 68, 16, 8), Color("241212"))
	var tex := ImageTexture.create_from_image(img)
	_cache[cid] = tex
	return tex

static func get_kawara_roof() -> ImageTexture:
	if _cache.has("kawara_roof"):
		return _cache["kawara_roof"]
	var W := 256
	var H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color("28303a"))
	for y in range(0, H, 16):
		var off := 0 if (y / 16) % 2 == 0 else 16
		for x in range(-16, W + 16, 32):
			# Telha japonesa curva (kawara) em cinza-azulado metálico
			img.fill_rect(Rect2i(x + off, y, 30, 14), Color("36404d"))
			img.fill_rect(Rect2i(x + off + 2, y + 2, 24, 5), Color("4b5768"))
			img.fill_rect(Rect2i(x + off, y + 14, 32, 2), Color("181d24"))
	var tex := ImageTexture.create_from_image(img)
	_cache["kawara_roof"] = tex
	return tex

# --- Helpers de desenho em Image ---------------------------------------------

static func _draw_ring(img: Image, cx: int, cy: int, r: int, thick: int, col: Color) -> void:
	var W := img.get_width()
	var H := img.get_height()
	for y in range(maxi(0, cy - r), mini(H, cy + 1)):
		for x in range(maxi(0, cx - r), mini(W, cx + r + 1)):
			var d := sqrt(float((x - cx) * (x - cx) + (y - cy) * (y - cy)))
			if d >= r - thick and d <= r:
				img.set_pixel(x, y, col)

static func _draw_sakura(img: Image, cx: int, cy: int, r: int, petal: Color, center: Color) -> void:
	var W := img.get_width()
	var H := img.get_height()
	for k in 5:
		var ang := k * TAU / 5.0 - PI * 0.5
		var px := cx + int(cos(ang) * r * 0.58)
		var py := cy + int(sin(ang) * r * 0.58)
		var pr := maxi(3, int(r * 0.44))
		for y in range(maxi(0, py - pr), mini(H, py + pr + 1)):
			for x in range(maxi(0, px - pr), mini(W, px + pr + 1)):
				if (x - px) * (x - px) + (y - py) * (y - py) <= pr * pr:
					img.set_pixel(x, y, petal)
	var cr := maxi(2, int(r * 0.24))
	for y in range(maxi(0, cy - cr), mini(H, cy + cr + 1)):
		for x in range(maxi(0, cx - cr), mini(W, cx + cr + 1)):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= cr * cr:
				img.set_pixel(x, y, center)

static func _draw_bamboo_leaf(img: Image, x0: int, y0: int, dir: int, col: Color) -> void:
	var W := img.get_width()
	var H := img.get_height()
	for i in 30:
		var px := x0 + dir * i
		var py := y0 - int(i * 0.65)
		var w := int(sin(float(i) / 30.0 * PI) * 6.0)
		for dy in range(-w, w + 1):
			var yy := py + dy
			if px >= 0 and px < W and yy >= 0 and yy < H:
				img.set_pixel(px, yy, col)

static func _draw_jp_motif(img: Image, key: String, x0: int, y0: int, col: Color) -> void:
	# Traços caligráficos estilizados representando os caracteres de cada barraca
	var patterns := {
		"yakisoba": [
			"10101001110110010111",
			"11111000100101010101",
			"01010001110110010111",
			"01110010010101100010",
			"10101001110100010111",
		],
		"takoyaki": [
			"11110011100111011110",
			"01001010100101010010",
			"01110011100111011110",
			"01000010010101001010",
			"01111010010111010010",
		],
		"ramen": [
			"11110000000111010010",
			"00000011110101010100",
			"11111000000111011000",
			"00010000100010010100",
			"01100011000101010010",
		],
		"gyoza": [
			"11110001110111011110",
			"01010001010000001010",
			"11111001110111011110",
			"01001001010000001001",
			"01010001110101001100",
		],
		"taiyaki": [
			"11110010100111011110",
			"01000010100101010010",
			"01110010100111011110",
			"01001001100101001010",
			"10011000100111010010",
		],
		"matcha": [
			"10101011110011101010",
			"11111001010010101110",
			"01010011110111110100",
			"11111001010001000110",
			"01010001010101010100",
		],
		"tempura": [
			"11110001110111011110",
			"00100001010101010010",
			"01111001110111011100",
			"01001000100101001010",
			"00110001110111010010",
		],
		"kakigori": [
			"11110010100111010110",
			"01010010100010011010",
			"11110011100111010110",
			"01010010000101001010",
			"10010011100111010010",
		],
	}
	var rows: Array = patterns.get(key, patterns["yakisoba"])
	var sc_x := 14
	var sc_y := 10
	for ry in rows.size():
		var row: String = rows[ry]
		for rx in row.length():
			if row.substr(rx, 1) == "1":
				img.fill_rect(Rect2i(x0 + rx * sc_x, y0 + ry * sc_y, sc_x - 2, sc_y - 2), col)

static func _draw_food_icon(img: Image, key: String, x0: int, y0: int, col: Color) -> void:
	# Tigela de ramen/yakisoba estilizada com hashis e vapor
	var cx := x0 + 42
	var cy := y0 + 58
	var r := 38
	for y in range(cy, cy + r):
		var dy := y - cy
		var hw := int(sqrt(maxf(0.0, float(r * r - dy * dy))))
		img.fill_rect(Rect2i(cx - hw, y, hw * 2, 1), col)
	img.fill_rect(Rect2i(cx - r - 2, cy - 5, r * 2 + 4, 8), Color("f7f2e6"))
	# Base da tigela
	img.fill_rect(Rect2i(cx - 18, cy + r - 3, 36, 9), col.darkened(0.2))
	# Hashis em diagonal
	for i in 60:
		img.fill_rect(Rect2i(cx - 28 + i, cy - 12 - int(i * 0.45), 5, 4), Color("fff6df"))
		img.fill_rect(Rect2i(cx - 14 + i, cy - 16 - int(i * 0.45), 5, 4), Color("fff6df"))
	# Vapor ou folha de matcha dependendo da barraca
	var wave_col := Color("6ed672") if key == "matcha" else Color("ff9eb5") if key == "kakigori" else Color("f7f2e6")
	for wx: int in [cx - 20, cx, cx + 18]:
		for i in 18:
			var px: int = wx + int(sin(float(i) * 0.45) * 4.0)
			img.fill_rect(Rect2i(px, cy - 16 - i * 2, 4, 3), wave_col)

static func _stamp_text(img: Image, txt: String, x0: int, y0: int, sc: int, col: Color) -> void:
	const G := {
		"A": ["0110", "1001", "1111", "1001", "1001"],
		"B": ["1110", "1001", "1110", "1001", "1110"],
		"C": ["0111", "1000", "1000", "1000", "0111"],
		"D": ["1110", "1001", "1001", "1001", "1110"],
		"E": ["1111", "1000", "1110", "1000", "1111"],
		"G": ["0111", "1000", "1011", "1001", "0111"],
		"H": ["1001", "1001", "1111", "1001", "1001"],
		"I": ["111", "010", "010", "010", "111"],
		"K": ["1001", "1010", "1100", "1010", "1001"],
		"L": ["1000", "1000", "1000", "1000", "1111"],
		"M": ["1001", "1111", "1001", "1001", "1001"],
		"N": ["1001", "1101", "1011", "1001", "1001"],
		"O": ["0110", "1001", "1001", "1001", "0110"],
		"P": ["1110", "1001", "1110", "1000", "1000"],
		"R": ["1110", "1001", "1110", "1010", "1001"],
		"S": ["0111", "1000", "0110", "0001", "1110"],
		"T": ["1111", "0100", "0100", "0100", "0100"],
		"U": ["1001", "1001", "1001", "1001", "0110"],
		"Y": ["1001", "1001", "0110", "0100", "0100"],
		"Z": ["1111", "0010", "0100", "1000", "1111"],
	}
	var cx := x0
	for i in txt.length():
		var ch := txt.substr(i, 1)
		var rows: Array = G.get(ch, [])
		if rows.is_empty():
			cx += sc * 3
			continue
		for ry in rows.size():
			var row: String = rows[ry]
			for rx in row.length():
				if row.substr(rx, 1) == "1":
					img.fill_rect(Rect2i(cx + rx * sc, y0 + ry * sc, sc, sc), col)
		cx += (rows[0].length() + 1) * sc
