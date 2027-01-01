extends RefCounted

const BUCKET := ""
# Address of the match server, "name:port". When empty, the network button
# accepts a server address, and Play remains available offline.
const MATCHES := ""
const BUILD := 1

static func development() -> bool:
	var local := OS.has_feature("editor") or (OS.has_feature("android") and OS.has_feature("trampo_local"))
	return local and OS.is_debug_build() and not "--production" in OS.get_cmdline_user_args()

static func platform() -> String:
	if development():
		return "android"
	return OS.get_name().to_lower()

static func prefix() -> String:
	return "user://demo_" if development() else "user://live_"
