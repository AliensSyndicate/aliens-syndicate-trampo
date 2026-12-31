extends RefCounted
## Cached procedural Fortnite-style textures and materials for the fruit stalls.
## Bold saturated colors, crisp stripes, clean stylized wood/wicker/peel patterns,
## toon diffuse with subtle sky rim light so fruits and stalls pop against São Paulo.

static var _mats := {}
static var _texs := {}

static func reset_cache() -> void:
	_mats.clear()
	_texs.clear()

static func mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.rim_enabled = true
	m.rim = 0.20
	m.rim_tint = 0.30
	match key:
		"wood":
			m.albedo_texture = _wood_tex(Color("9d6030"), Color("74421d"), Color("ba773d"))
			m.roughness = 0.80
			m.uv1_scale = Vector3(1.5, 1.5, 1.5)
		"wood_dark":
			m.albedo_texture = _wood_tex(Color("6d3f22"), Color("4d2a15"), Color("86522e"))
			m.roughness = 0.84
		"wood_warm":
			m.albedo_texture = _wood_tex(Color("c97b32"), Color("9e5a20"), Color("e09648"))
			m.roughness = 0.72
		"wood_teal":
			m.albedo_texture = _wood_tex(Color("1f9c9a"), Color("126e70"), Color("38b8b3"))
			m.roughness = 0.65
		"crate":
			m.albedo_texture = _wood_tex(Color("d99d56"), Color("b27838"), Color("ecc07a"))
			m.roughness = 0.78
		"wicker":
			m.albedo_texture = _wicker_tex()
			m.roughness = 0.88
		"metal":
			m.albedo_color = Color("adb8c9")
			m.metallic = 0.62
			m.roughness = 0.34
			m.rim = 0.35
		"metal_dark":
			m.albedo_color = Color("5e6775")
			m.metallic = 0.55
			m.roughness = 0.44
		"yellow_pole":
			m.albedo_color = Color("f8c422")
			m.metallic = 0.25
			m.roughness = 0.36
		"awning_green":
			m.albedo_texture = _stripes_tex(Color("167a3e"), Color("eae6dc"), 8, true)
			m.roughness = 0.78
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"awning_red":
			m.albedo_texture = _stripes_tex(Color("c92018"), Color("ece6dc"), 8, true)
			m.roughness = 0.78
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"awning_yellow":
			m.albedo_texture = _stripes_tex(Color("e6ac0e"), Color("ede9df"), 8, true)
			m.roughness = 0.76
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"awning_orange":
			m.albedo_texture = _orange_valance_tex()
			m.roughness = 0.76
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"skirt_green_stripe":
			m.albedo_texture = _stripes_tex(Color("187d3e"), Color("ece9e0"), 6, false)
			m.roughness = 0.80
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fabric_blue":
			m.albedo_color = Color("134dc2")
			m.roughness = 0.74
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fabric_royal":
			m.albedo_color = Color("203fa6")
			m.roughness = 0.76
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fabric_yellow":
			m.albedo_color = Color("e8b010")
			m.roughness = 0.72
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fabric_red":
			m.albedo_color = Color("cc3824")
			m.roughness = 0.74
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fabric_cream":
			m.albedo_color = Color("ebe0c6")
			m.roughness = 0.76
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fabric_orange":
			m.albedo_color = Color("e05d0e")
			m.roughness = 0.74
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"fabric_white":
			m.albedo_color = Color("e8e5dc")
			m.roughness = 0.78
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"roof_teal":
			m.albedo_texture = _corrugated_tex(Color("12736c"), Color("094a46"), Color("289c92"))
			m.metallic = 0.30
			m.roughness = 0.46
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"plaza_pad":
			m.albedo_texture = _plaza_pad_tex()
			m.roughness = 0.90
			m.uv1_scale = Vector3(11.0, 7.5, 1.0)
			m.rim_enabled = false
		"fruit_vertex":
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.28
			m.metallic_specular = 0.65
			m.rim = 0.28
			m.rim_tint = 0.22
		"watermelon_rind":
			m.albedo_texture = _watermelon_tex()
			m.roughness = 0.28
			m.metallic_specular = 0.65
			m.rim = 0.26
		"pineapple_body":
			m.albedo_texture = _pineapple_tex()
			m.roughness = 0.46
			m.metallic_specular = 0.42
		"strawberry_body":
			m.albedo_texture = _strawberry_tex()
			m.roughness = 0.26
			m.metallic_specular = 0.68
			m.rim = 0.28
		"papaya_face":
			m.albedo_texture = _papaya_face_tex()
			m.roughness = 0.30
			m.metallic_specular = 0.58
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"bunting":
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.70
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"rope":
			m.albedo_color = Color("3a3028")
			m.roughness = 0.90
		"leaf":
			m.albedo_color = Color("2e9e3c")
			m.roughness = 0.56
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_:
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = 0.70
	_mats[key] = m
	return m

static func _tex(key: String, img: Image) -> ImageTexture:
	if _texs.has(key):
		return _texs[key]
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_texs[key] = t
	return t

static func _stripes_tex(a: Color, b: Color, count: int, vertical: bool) -> ImageTexture:
	var key := "str_%s_%s_%d_%d" % [a.to_html(false), b.to_html(false), count, int(vertical)]
	if _texs.has(key):
		return _texs[key]
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in h:
		for x in w:
			var t := float(x) / float(w) if vertical else float(y) / float(h)
			var band := int(floor(t * count))
			var col := a if band % 2 == 0 else b
			# Subtle fabric weave shade toward bottom/edges for Fortnite painted feel
			var u := fposmod(t * count, 1.0)
			var seam := 0.90 if (u < 0.04 or u > 0.96) else 1.0
			var grad := 0.92 + 0.08 * sin((float(y) / float(h)) * PI)
			img.set_pixel(x, y, col * (seam * grad))
	return _tex(key, img)

static func _orange_valance_tex() -> ImageTexture:
	var key := "orange_valance"
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		var v := float(y) / 255.0
		var col := Color("e6560c") if v > 0.72 else Color("ede7da").lerp(Color("d9d2c4"), v * 0.28)
		for x in 256:
			var fold := 0.94 + 0.06 * sin(float(x) / 255.0 * TAU * 5.0)
			img.set_pixel(x, y, col * fold)
	return _tex(key, img)

static func _wood_tex(base: Color, dark: Color, light: Color) -> ImageTexture:
	var key := "wood_%s" % base.to_html(false)
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		var plank := y / 64
		var py := y % 64
		for x in 256:
			var wave := sin(float(x) * 0.045 + float(plank) * 2.1 + sin(float(y) * 0.25) * 1.4)
			var col := base.lerp(light if wave > 0 else dark, absf(wave) * 0.22)
			if py < 3 or py > 61:
				col = dark * 0.65
			elif (x + plank * 97) % 256 < 2:
				col = dark * 0.72
			img.set_pixel(x, y, col)
	return _tex(key, img)

static func _wicker_tex() -> ImageTexture:
	var key := "wicker"
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var a := Color("c98b44")
	var b := Color("a86b2d")
	var c := Color("693f17")
	for y in 128:
		for x in 128:
			var row := y / 12
			var col_i := (x + (row % 2) * 8) / 16
			var ry := float(y % 12) / 12.0
			var rx := float((x + (row % 2) * 8) % 16) / 16.0
			var shade := sin(ry * PI) * 0.8 + sin(rx * PI) * 0.2
			var base := a if (row + col_i) % 2 == 0 else b
			img.set_pixel(x, y, c.lerp(base, clampf(shade * 1.25, 0.0, 1.0)))
	return _tex(key, img)

static func _corrugated_tex(base: Color, dark: Color, light: Color) -> ImageTexture:
	var key := "corrug_%s" % base.to_html(false)
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		for x in 256:
			var s := sin(float(x) / 256.0 * TAU * 14.0)
			var col := base.lerp(light if s > 0 else dark, absf(s) * 0.45)
			var wear := 0.94 + 0.06 * sin(float(y) * 0.08)
			img.set_pixel(x, y, col * wear)
	return _tex(key, img)

static func _watermelon_tex() -> ImageTexture:
	var key := "watermelon"
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(256, 128, false, Image.FORMAT_RGB8)
	var dark_g := Color("1f6327")
	var light_g := Color("69b842")
	for y in 128:
		var v := float(y) / 127.0
		var end_dark := smoothstep(0.0, 0.14, v) * smoothstep(1.0, 0.86, v)
		for x in 256:
			var u := float(x) / 255.0
			var wiggle := 0.025 * sin(v * TAU * 4.5 + u * TAU * 3.0)
			var wave := sin((u + wiggle) * TAU * 7.0)
			var t := smoothstep(-0.25, 0.35, wave) * end_dark
			img.set_pixel(x, y, dark_g.lerp(light_g, t))
	return _tex(key, img)

static func _pineapple_tex() -> ImageTexture:
	var key := "pineapple"
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var gold := Color("f5a81c")
	var bright := Color("ffd448")
	var groove := Color("9e5814")
	for y in 128:
		for x in 128:
			var u := float(x) / 128.0 * 7.0
			var v := float(y) / 128.0 * 6.0
			var d1 := absf(fposmod(u + v, 1.0) - 0.5) * 2.0
			var d2 := absf(fposmod(u - v + 8.0, 1.0) - 0.5) * 2.0
			var edge := maxf(d1, d2)
			var col := groove.lerp(gold, smoothstep(0.96, 0.65, edge))
			col = col.lerp(bright, smoothstep(0.45, 0.0, edge) * 0.65)
			img.set_pixel(x, y, col)
	return _tex(key, img)

static func _strawberry_tex() -> ImageTexture:
	var key := "strawberry"
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var red := Color("e61e26")
	var tip := Color("ff503c")
	var seed_c := Color("ffd95e")
	for y in 128:
		var v := float(y) / 127.0
		var base := red.lerp(tip, clampf(v * 0.7, 0.0, 1.0))
		for x in 128:
			var gx := float(x) / 128.0 * 10.0
			var gy := v * 8.0
			var row := int(floor(gy))
			var fx := fposmod(gx + (0.5 if row % 2 == 1 else 0.0), 1.0) - 0.5
			var fy := fposmod(gy, 1.0) - 0.5
			var d := fx * fx * 1.4 + fy * fy
			var col := seed_c if (d < 0.028 and v > 0.12 and v < 0.92) else base
			img.set_pixel(x, y, col)
	return _tex(key, img)

static func _papaya_face_tex() -> ImageTexture:
	var key := "papaya_face"
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rind := Color("699e28")
	var flesh := Color("ff6c1e")
	var flesh_hi := Color("ff9338")
	var cavity := Color("b83c10")
	var seed_c := Color("1c1816")
	for y in 128:
		var dy := (float(y) / 127.0 - 0.5) * 2.0
		for x in 128:
			var dx := (float(x) / 127.0 - 0.5) * 2.0
			var r := sqrt(dx * dx * 1.1 + dy * dy * 0.85)
			if r > 0.88:
				img.set_pixel(x, y, rind)
			elif r > 0.42:
				img.set_pixel(x, y, flesh.lerp(flesh_hi, clampf((r - 0.42) / 0.45, 0.0, 1.0)))
			else:
				var sx := fposmod((dx + 1.0) * 6.5, 1.0) - 0.5
				var sy := fposmod((dy + 1.0) * 8.0, 1.0) - 0.5
				if sx * sx + sy * sy < 0.12 and r < 0.34:
					img.set_pixel(x, y, seed_c)
				else:
					img.set_pixel(x, y, cavity.lerp(flesh, r / 0.42))
	return _tex(key, img)

static func _plaza_pad_tex() -> ImageTexture:
	var key := "plaza_pad"
	if _texs.has(key):
		return _texs[key]
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var tile_a := Color("cbb392")
	var tile_b := Color("bba07d")
	var grout := Color("826e54")
	for y in 256:
		var row := y / 64
		var py := y % 64
		for x in 256:
			var ox := (x + (row % 2) * 32) % 256
			var col_i := ox / 64
			var px := ox % 64
			if px < 3 or py < 3 or px > 61 or py > 61:
				img.set_pixel(x, y, grout)
			else:
				var base := tile_a if (row + col_i) % 2 == 0 else tile_b
				var bump := 0.96 + 0.04 * sin(float(x) * 0.14 + float(y) * 0.11)
				img.set_pixel(x, y, base * bump)
	return _tex(key, img)
