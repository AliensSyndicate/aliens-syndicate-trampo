extends RefCounted

func current_uid() -> String:
	return "local-test" if preload("environment.gd").development() else ""
