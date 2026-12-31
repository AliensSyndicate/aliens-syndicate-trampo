@tool
extends EditorPlugin

var _exporter: AndroidExportPlugin

func _enter_tree() -> void:
	_exporter = AndroidExportPlugin.new()
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	if _exporter:
		remove_export_plugin(_exporter)
		_exporter = null

class AndroidExportPlugin extends EditorExportPlugin:
	const PLUGIN_NAME := "TrampoThermal"
	const AAR_PATH := "res://addons/trampo_thermal/bin/trampo_thermal.aar"

	func _get_name() -> String:
		return PLUGIN_NAME

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		if FileAccess.file_exists(AAR_PATH):
			return PackedStringArray([AAR_PATH])
		return PackedStringArray()
