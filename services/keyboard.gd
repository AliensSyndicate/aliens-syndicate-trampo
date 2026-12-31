extends RefCounted
# Reconhecimento unificado de teclado para PC (Windows/Linux) e Mac (macOS).
# Registra ações no InputMap usando physical_keycode (para layouts ABNT2, US, ISO Mac,
# AZERTY e Caps Lock) e keycode (fallback lógico para teclados virtuais/remotos).
# Ignora atalhos de sistema (Cmd no Mac / Ctrl no PC) para não interferir com Cmd+Q,
# Cmd+R, Cmd+M, Ctrl+R etc.

const BINDINGS := {
	"drive_left": [KEY_LEFT, KEY_A],
	"drive_right": [KEY_RIGHT, KEY_D],
	"drive_brake": [KEY_DOWN, KEY_S, KEY_SHIFT],
	"drive_nitro": [KEY_SPACE],
	"drive_pause": [KEY_P, KEY_ESCAPE],
	"drive_accept": [KEY_E],
	"drive_restart": [KEY_R],
	"drive_map": [KEY_M, KEY_TAB],
	"drive_fps": [KEY_F3],
}

static var _ready := false

static func ensure() -> void:
	if _ready and InputMap.has_action("drive_left"):
		return
	for action: String in BINDINGS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for code: Key in BINDINGS[action]:
			_add_key(action, code, true)
			_add_key(action, code, false)
	_ready = true

static func _add_key(action: String, code: Key, physical: bool) -> void:
	for existing: InputEvent in InputMap.action_get_events(action):
		if existing is InputEventKey:
			if physical and existing.physical_keycode == code:
				return
			if not physical and existing.keycode == code and existing.physical_keycode == KEY_NONE:
				return
	var ev := InputEventKey.new()
	if physical:
		ev.physical_keycode = code
	else:
		ev.keycode = code
	InputMap.action_add_event(action, ev)

static func system_mod_held() -> bool:
	# Meta (Command no macOS) ou Ctrl (PC) pressionados: trata como atalho do sistema.
	return Input.is_key_pressed(KEY_META) or Input.is_key_pressed(KEY_CTRL)

static func is_system_mod(event: InputEventKey) -> bool:
	return event.meta_pressed or event.ctrl_pressed

static func matches(event: InputEvent, action: String, allow_mod := false) -> bool:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	ensure()
	if not allow_mod and is_system_mod(event):
		return false
	return event.is_action_pressed(action, false, false)

static func left() -> bool:
	ensure()
	if system_mod_held():
		return false
	return Input.is_action_pressed("drive_left") or Input.is_action_pressed("ui_left")

static func right() -> bool:
	ensure()
	if system_mod_held():
		return false
	return Input.is_action_pressed("drive_right") or Input.is_action_pressed("ui_right")

static func steer() -> float:
	return float(right()) - float(left())

static func brake() -> bool:
	ensure()
	if system_mod_held():
		return false
	return Input.is_action_pressed("drive_brake") or Input.is_action_pressed("ui_down")
