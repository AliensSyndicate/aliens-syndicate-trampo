extends Node
# Runs a suite inside the app that is installed on the phone, the same one that is
# played. tests/phone.sh leaves user://tests.cfg there, which the engine reads on
# top of the project settings: it names the suite and adds this node.
const FILE := "user://tests.cfg"

# The parts of a suite to run, from the command line or from that file.
static func words() -> PackedStringArray:
	var list := OS.get_cmdline_user_args()
	list.append_array(str(ProjectSettings.get_setting("tests/parts","")).split(" ",false))
	return list

func _enter_tree() -> void:
	# Only this once: opened again, it is the game.
	DirAccess.remove_absolute(FILE)
	process_mode = PROCESS_MODE_ALWAYS
	# A finger on the screen must not play along: suites press things by themselves.
	get_tree().root.gui_disable_input = true
	if ProjectSettings.get_setting("tests/quick",false):
		# As many steps of 1/60 s as the phone can take, without drawing the city.
		Engine.physics_ticks_per_second = 240
		Engine.max_physics_steps_per_frame = 16
		Engine.time_scale = 4
		get_tree().root.disable_3d = true
	print("SUITE begins")

func _exit_tree() -> void:
	print("SUITE ends")
