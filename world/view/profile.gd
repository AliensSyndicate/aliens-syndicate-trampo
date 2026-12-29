extends Resource
# A graphics profile. The four of them are files in profiles/, to be edited in the
# inspector. Every line stands on its own. Nothing here may reach the match: vehicles,
# people, animals, obstacles, physics and rules are the same in all of them, and are
# seen from just as far. tests/view.gd plays the same match in two profiles to check.
const NAMES := ["low","medium","high","ultra"]
const FILE := "user://graphics.cfg"
# Share of the pixels of each side of the screen in which the city is drawn.
@export_range(0.4,1,0.05) var resolution := 1.0
# Metres up to where anything of the city is drawn.
@export var reach := 1600.0
# Metres up to where the streets and buildings are the complete ones.
@export var detail := 400.0
# Multiplies the distances at which models get simpler. See ranges.gd.
@export_range(0.5,2,0.05) var lod := 1.0
# Largest side of a texture, in pixels.
@export_enum("256:256","512:512","1024:1024","2048:2048") var textures := 2048
# Sharpness of textures seen at an angle: 0 none, 1 to 4 for 2x to 16x.
@export_range(0,4) var slant := 1
# Metres up to where things cast real shadows. 0: only the simple ones under vehicles.
@export var shadows := 80.0
@export_enum("1024:1024","2048:2048","4096:4096") var shadow_size := 2048
@export_enum("One:0","Two:1","Four:2") var shadow_parts := 1
@export_enum("Hard:0","Softest cheap:1","Low:2","Medium:3") var shadow_soft := 0
# 0 none, 1 a blurred sky, 2 a sharper one.
@export_range(0,2) var reflections := 1
# Share of the particles of each effect.
@export_range(0,1,0.05) var particles := 1.0
# Decoration that nobody can reach yet, such as distant trees and lamps: the share of
# it that is drawn and up to how many metres.
@export_range(0,1,0.05) var clutter := 1.0
@export var clutter_reach := 340.0
# 0 plain fog, 1 fog with the colour of the sky, 2 with the glow of the sun too.
@export_range(0,2) var haze := 1
# Leaves out what buildings hide. It costs some CPU.
@export var occlusion := true
static var current := ""
static var shared: Resource

# The one in use: what the player chose, or the middle one.
static func open() -> Resource:
	if not shared:
		var file := ConfigFile.new()
		file.load(FILE)
		take(file.get_value("graphics","profile","medium"))
	return shared

static func take(name: String) -> void:
	current = name if name in NAMES else "medium"
	shared = load("res://world/view/profiles/%s.tres" % current)

# Remembered from now on.
static func choose(name: String) -> void:
	take(name)
	var file := ConfigFile.new()
	file.set_value("graphics","profile",current)
	file.save(FILE)

static func next() -> void:
	open()
	choose(NAMES[(NAMES.find(current)+1)%NAMES.size()])

# Leaves out the largest sizes of a picture that comes with all of them.
func fit(image: Image) -> Image:
	while maxi(image.get_width(),image.get_height())>textures and image.has_mipmaps():
		image = Image.create_from_data(image.get_width()/2,image.get_height()/2,true,image.get_format(),image.get_data().slice(image.get_mipmap_offset(1)))
	return image

func fit_texture(texture: Texture2D) -> Texture2D:
	if maxi(texture.get_width(),texture.get_height())<=textures:
		return texture
	# There is none without a screen, as on a server.
	var image := texture.get_image()
	return ImageTexture.create_from_image(fit(image)) if image else texture

func fit_pages(pages: TextureLayered) -> TextureLayered:
	if maxi(pages.get_width(),pages.get_height())<=textures:
		return pages
	var list: Array[Image] = []
	for i in pages.get_layers():
		var page := pages.get_layer_data(i)
		if not page:
			return pages
		list.append(fit(page))
	var small := Texture2DArray.new()
	small.create_from_images(list)
	return small
