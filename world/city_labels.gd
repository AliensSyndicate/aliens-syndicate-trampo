extends Node2D
# Where the car is, over the map seen from above. The known places have no pin and no
# name there or in the street: the name of the street is under the small map.
const INK := Color("111529")
const GOLD := Color("ffcc36")
var drawn := false
@onready var tour := get_parent()
@onready var car: CharacterBody3D = tour.car
@onready var cam: Camera3D = $"../Camera"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

# Once more after leaving the map, to wipe the mark.
func _process(_dt: float) -> void:
	if tour.aerial or drawn:
		queue_redraw()

func _draw() -> void:
	drawn = tour.aerial and cam.is_position_in_frustum(car.global_position)
	if not drawn:
		return
	var center := cam.unproject_position(car.global_position)
	var nose := cam.unproject_position(car.global_position-car.global_basis.z)
	var front := (nose-center).normalized()
	var rear := center-front*8
	var side := front.orthogonal()*9
	draw_circle(center,17,Color.WHITE)
	draw_circle(center,14.5,INK)
	draw_colored_polygon([center+front*12,rear+side,center-front*4,rear-side],GOLD)
