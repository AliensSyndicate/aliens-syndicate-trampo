extends Camera3D
# Inspection only. All positions are Godot XYZ in metres.
const VIEWS := [
	[Vector3(2,3.3,39),Vector3(-0.5,10.25,-24),26.0],
	[Vector3(-6.9,6,6.8),Vector3(13,11.75,-16),24.0],
	[Vector3(-40,11,-78),Vector3(-40,16,-102),16.0],
	[Vector3(-33,80,82),Vector3(3,13,-33),35.0],
	[Vector3(-178,312,235),Vector3(0,12,-9),27.0],
	[Vector3(53,18,-191),Vector3(99,34,-223),23.0],
	[Vector3(-11,9,-124),Vector3(8,14,-161),29.0],
]
var index := 0

func _ready() -> void:
	set_view(0)

func set_view(i: int) -> void:
	index = posmod(i,VIEWS.size())
	position = VIEWS[index][0]
	look_at(VIEWS[index][1])
	fov = rad_to_deg(2*atan(10.8/VIEWS[index][2]))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_SPACE,KEY_RIGHT: set_view(index+1)
			KEY_LEFT: set_view(index-1)
			KEY_ESCAPE: get_tree().quit()
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		rotation.y -= event.relative.x*0.004
		rotation.x = clampf(rotation.x-event.relative.y*0.004,-1.54,1.54)

func _process(dt: float) -> void:
	var step := Vector3(
		int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_Q)),
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	translate(step.normalized()*dt*(38.0 if Input.is_key_pressed(KEY_SHIFT) else 9.0))
