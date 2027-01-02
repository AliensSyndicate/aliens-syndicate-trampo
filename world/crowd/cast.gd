extends Node3D
# Draws every person and animal: one MultiMesh per model and level of detail,
# all with the same material, plus one for the soft shadows.
const Agent = preload("agent.gd")
const Soil = preload("../soil.gd")
const Ranges = preload("../view/ranges.gd")
const Profile = preload("../view/profile.gd")
# People are drawn up to here in every graphics profile: who appears where, and who
# can be seen, is part of the match.
const RANGE := 115.0
const SHADES := 45.0
# The other drawings of an animal: whoever is created as a dog is one of these, by
# their number, and behaves the same.
const KIN := {"dog":["dog","dog_shiba"],"pup":["pup","pup_jack","pup_sausage"],
	"cat":["cat","cat_orange","cat_siamese","cat_calico","cat_grey","cat_sleep"]}
const ANIMALS := [&"dog",&"pup",&"cat",&"pigeon",&"dog_shiba",&"pup_jack",&"pup_sausage",
	&"cat_orange",&"cat_siamese",&"cat_calico",&"cat_grey",&"cat_sleep"]
# Supporters: the shirt goes in the thousands of the look number, and living.gdshader
# paints it over whatever that person wears on top. 1 to 5: Corinthians, Palmeiras,
# Sao Paulo, Santos and Brazil. Uniforms, jackets and dresses are left alone.
const SHIRT := 1000
const SUPPORTERS := 0.25
const NO_SHIRT := [&"police",&"policewoman",&"clerk",&"sweeper",&"courier",&"musician",&"grandma",&"boy",&"girl"]
# The fan's cap follows the club: which of their looks has the matching one.
const CAPS := [0,3,2,1,3]
static var pack: Resource
static var material: ShaderMaterial
static var shade: ShaderMaterial
var types: Array
# Where the first and the second level of detail end, for each model.
var firsts := PackedFloat32Array()
var seconds := PackedFloat32Array()
var pools: Array[MultiMesh] = []
var nodes: Array[MultiMeshInstance3D] = []
var counts := PackedInt32Array()
var box_has: Array[bool] = []
var box_lo: Array[Vector3] = []
var box_hi: Array[Vector3] = []
# Agents of each type, and those of them close to the camera.
var groups: Array = []
var near: Array = []
var turn := 0
var last_eye := Vector3.INF
var last_ahead := Vector3.ZERO
var high := false
# Everything to be drawn, in the layout of the MultiMesh buffers, one stretch
# per pool. Sending each pool at once is far cheaper than person by person.
var sheet := PackedFloat32Array()
var starts := PackedInt32Array()
var shown := 0
var sun := Vector2(0.37,-0.6)

# The look of somebody, maybe in a supporter's shirt. Who wears one comes out of
# their number alone, so that every player of a match sees the same.
static func dressed(title: String,first: int,look: int,id: int) -> int:
	if StringName(title) in ANIMALS or StringName(title) in NO_SHIRT:
		return look
	var draw := RandomNumberGenerator.new()
	draw.seed = hash([title,id])
	var fan := title=="fan" or title=="fanwoman"
	if not fan and draw.randf()>=SUPPORTERS:
		return look
	var shirt := draw.randi_range(1,5)
	if fan:
		look = first+CAPS[shirt-1]
	return look+shirt*SHIRT

static func library() -> Array:
	if not pack:
		pack = load("res://world/crowd/cast.res")
		material = ShaderMaterial.new()
		material.shader = preload("living.gdshader")
		material.set_shader_parameter("bones",pack.get_meta("bones"))
		material.set_shader_parameter("looks",pack.get_meta("looks"))
		shade = ShaderMaterial.new()
		shade.shader = preload("shade.gdshader")
	return pack.get_meta("types")

func setup(agents: Array[Agent]) -> void:
	types = library()
	for i in types.size():
		groups.append([])
		near.append([])
	for agent in agents:
		groups[agent.type].append(agent)
	adjust(Profile.open())
	for i in types.size():
		for level in 3:
			pool(types[i].meshes[level],groups[i].size(),material)
	var quad := PlaneMesh.new()
	quad.size = Vector2(2,2)
	pool(quad,agents.size(),shade)
	shade.set_shader_parameter("sun",sun)
	var total := 0
	for many in pools:
		starts.append(total)
		total += many.instance_count*16
	sheet.resize(total)

# The graphics profile. It changes how things look, never what they do.
func adjust(profile: Profile) -> void:
	firsts.clear()
	seconds.clear()
	for type: Dictionary in library():
		var ends: PackedFloat32Array = Ranges.open().animal if type.name in ANIMALS else Ranges.open().person
		firsts.append(ends[0]*profile.lod)
		seconds.append(ends[1]*profile.lod)
	material.set_shader_parameter("pages",profile.fit_pages(load("res://world/crowd/pages.png")))

func pool(mesh: Mesh,room: int,paint: Material) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	# Tight dynamic AABB updated per frame in draw() for true frustum culling.
	many.custom_aabb = AABB()
	many.instance_count = room
	many.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	pools.append(many)
	nodes.append(node)
	counts.append(0)
	box_has.append(false)
	box_lo.append(Vector3.ZERO)
	box_hi.append(Vector3.ZERO)

# People nearby are refreshed in every frame. The distant ones take turns, a
# third of the models at a time: nobody can tell from thirty metres away.
func draw(cam: Camera3D) -> void:
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	var right := cam.global_basis.x
	var above := cam.global_basis.y
	var view := cam.get_viewport().get_visible_rect().size
	var tall := tan(deg_to_rad(cam.fov)/2)
	var wide := tall*view.x/view.y
	# Seen from high above everyone is small, so distance alone must not hide them.
	var over := eye.y-Soil.plane(eye.x,eye.z).x
	var reach := RANGE+maxf(0,over-20)*2
	var now := Agent.now
	var flat_eye := Vector2(eye.x,eye.z)
	var flat_ahead := Vector2(ahead.x,ahead.z)
	var flat_right := Vector2(right.x,right.z)
	# Nobody stands more than this far above or below the camera's own plane.
	var tilt := absf(ahead.y)*(16+absf(over))+1
	var cut := eye.distance_squared_to(last_eye)>16 or ahead.dot(last_ahead)<0.97
	last_eye = eye
	last_ahead = ahead
	turn = (turn+1)%3
	for type in types.size():
		var whole := cut or (type+turn)%3==0
		var list: Array = groups[type] if whole else near[type]
		var base := type*3
		if whole:
			near[type] = []
			counts[base+2] = 0
			box_has[base+2] = false
		elif list.is_empty():
			continue
		var close: Array = near[type]
		var first := firsts[type]
		var second := seconds[type]
		counts[base] = 0
		counts[base+1] = 0
		box_has[base] = false
		box_has[base+1] = false
		for agent: Agent in list:
			agent.seen = false
			var spot := agent.place
			# Behind the camera or too far, wherever it is in its present step.
			var away := spot-flat_eye
			var rough := away.dot(flat_ahead)
			if rough<-tilt-3 or rough>reach+tilt+3:
				continue
			# Far to one side: out too.
			if rough>second+3+tilt and absf(away.dot(flat_right))>(rough+tilt)*(wide+0.12)+6:
				continue
			var lift := agent.lift
			var yaw := agent.yaw
			var lag := 1.0
			if now-agent.stamp<agent.gap:
				lag = (now-agent.stamp)/agent.gap
				spot = agent.prior.lerp(spot,lag)
				lift = lerpf(agent.prior_lift,lift,lag)
				yaw = lerp_angle(agent.prior_yaw,yaw,lag)
			spot += agent.nudge
			var z := spot.y
			var ground: Vector3
			var high: float
			if rough<first+tilt:
				ground = Soil.plane(spot.x,z)
				high = ground.x
			else:
				if agent.stood!=agent.place:
					agent.stood = agent.place
					agent.level = Soil.plane(agent.place.x,agent.place.y)
				ground = agent.level
				high = ground.x+ground.y*(spot.x-agent.stood.x)+ground.z*(z-agent.stood.y)
			var at := Vector3(spot.x,high+lift,z)
			var to := at-eye
			var depth := to.dot(ahead)
			if whole and depth<second+3 and depth>-6:
				close.append(agent)
			if depth<-1 or depth>reach:
				continue
			# The margin covers how much the view may turn before the next turn.
			var margin := 0.0 if depth<second else depth*0.12
			if absf(to.dot(right))>depth*wide+1.5+margin or absf(to.dot(above))>depth*tall+2.4+margin:
				continue
			var slot := base+(0 if depth<first else (1 if depth<second or not whole else 2))
			var s := sin(yaw)
			var c := cos(yaw)
			var i := starts[slot]+counts[slot]*16
			counts[slot] += 1
			if agent.size<1:
				s *= agent.size
				c *= agent.size
			sheet[i] = c
			sheet[i+2] = s
			sheet[i+3] = at.x
			sheet[i+4] = ground.y*c-ground.z*s
			sheet[i+5] = agent.size
			sheet[i+6] = ground.y*s+ground.z*c
			sheet[i+7] = at.y
			sheet[i+8] = -s
			sheet[i+10] = c
			sheet[i+11] = z
			sheet[i+12] = agent.pose(lag)
			sheet[i+13] = agent.old_frame
			sheet[i+14] = clampf(1-(now-agent.began)*7,0,0.999)+(floorf(lift*32) if lift>0 else 0.0)
			sheet[i+15] = agent.tag
			agent.seen = depth<40
			if not box_has[slot]:
				box_lo[slot] = at-Vector3(1.5,0.5,1.5)
				box_hi[slot] = at+Vector3(1.5,2.6,1.5)
				box_has[slot] = true
			else:
				box_lo[slot] = box_lo[slot].min(at-Vector3(1.5,0.5,1.5))
				box_hi[slot] = box_hi[slot].max(at+Vector3(1.5,2.6,1.5))
		for slot in range(base,base+(3 if whole else 2)):
			var start := starts[slot]
			if counts[slot]>0:
				pools[slot].buffer = sheet.slice(start,start+pools[slot].instance_count*16)
				pools[slot].visible_instance_count = counts[slot]
				pools[slot].custom_aabb = AABB(box_lo[slot],box_hi[slot]-box_lo[slot])
			else:
				pools[slot].custom_aabb = AABB()
			if nodes[slot].visible!=(counts[slot]>0):
				nodes[slot].visible = counts[slot]>0
	shadows(over>40)

# The shadows reuse what has just been sent for the people themselves.
func shadows(aerial: bool) -> void:
	var under := PackedFloat32Array()
	shown = 0
	var last := pools.size()-1
	var has_sh := false
	var sh_lo := Vector3.ZERO
	var sh_hi := Vector3.ZERO
	for slot in last:
		if counts[slot]>0:
			shown += counts[slot]
			under.append_array(sheet.slice(starts[slot],starts[slot]+counts[slot]*16))
			if box_has[slot]:
				if not has_sh:
					sh_lo = box_lo[slot]
					sh_hi = box_hi[slot]
					has_sh = true
				else:
					sh_lo = sh_lo.min(box_lo[slot])
					sh_hi = sh_hi.max(box_hi[slot])
	under.resize(pools[last].instance_count*16)
	pools[last].buffer = under
	pools[last].visible_instance_count = shown
	pools[last].custom_aabb = AABB(sh_lo,sh_hi-sh_lo) if has_sh else AABB()
	nodes[last].visible = shown>0
	if aerial!=high:
		high = aerial
		shade.set_shader_parameter("range",1000.0 if aerial else SHADES)
