class_name KeyBindings
extends RefCounted
## Controles reasignables. Cada acción del juego lleva una sola tecla o botón
## de ratón; lo que el jugador cambie se guarda en el fichero de ajustes
## ([member GameSettings.path], sección [constant SECTION]) y se aplica al
## InputMap al arrancar. Los valores de fábrica son los de project.godot.
##
## Quien pinte nombres de teclas usa [method label] y vuelve a pintar cuando
## cambie [member revision]. El menú es [ControlsMenu].

const SECTION := "controles"

## Acciones que se pueden reasignar, en el orden en que se muestran.
const ACTIONS: Array[StringName] = [&"izquierda", &"derecha", &"saltar", &"abajo", &"arriba", &"poseer", &"atacar", &"habilidad"]
const NAMES := {
	&"izquierda": "Izquierda",
	&"derecha": "Derecha",
	&"saltar": "Saltar",
	&"abajo": "Bajar de plataforma",
	&"arriba": "Arriba",
	&"poseer": "Infectar (salto)",
	&"atacar": "Atacar / entrar",
	&"habilidad": "Habilidad del cuerpo",
}
const MOUSE_NAMES := {
	MOUSE_BUTTON_LEFT: "CLIC IZQ",
	MOUSE_BUTTON_RIGHT: "CLIC DER",
	MOUSE_BUTTON_MIDDLE: "RUEDA",
	MOUSE_BUTTON_XBUTTON1: "RATÓN 4",
	MOUSE_BUTTON_XBUTTON2: "RATÓN 5",
}

## Sube cada vez que cambia una asignación: sirve para saber si hay que repintar.
static var revision: int = 0

static var _loaded: bool = false


## Aplica al InputMap lo guardado por el jugador. Solo actúa la primera vez.
static func load_saved() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(GameSettings.path) != OK:
		return
	for action in ACTIONS:
		var stored: Variant = file.get_value(SECTION, String(action)) if file.has_section_key(SECTION, String(action)) else null
		var event := _decode(stored)
		if event and InputMap.has_action(action):
			_bind(action, event)
	revision += 1


## Nombre corto de lo asignado a [param action]: «SHIFT», «A», «CLIC DER»...
static func label(action: StringName) -> String:
	return event_label(event_of(action))


## Primer evento de teclado o ratón de [param action] (null si no tiene).
static func event_of(action: StringName) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for event in InputMap.action_get_events(action):
		if event is InputEventKey or event is InputEventMouseButton:
			return event
	return null


## ¿Está [param action] en el botón izquierdo del ratón? (Para dibujar el ratón.)
static func is_left_click(action: StringName) -> bool:
	var button := event_of(action) as InputEventMouseButton
	return button != null and button.button_index == MOUSE_BUTTON_LEFT


static func event_label(event: InputEvent) -> String:
	var button := event as InputEventMouseButton
	if button:
		return MOUSE_NAMES.get(button.button_index, "RATÓN %d" % button.button_index)
	var key := event as InputEventKey
	if key == null:
		return "?"
	var code := key.keycode
	if code == KEY_NONE:
		code = key.physical_keycode
		# La tecla física, con el nombre que tiene en la distribución del jugador
		if DisplayServer.get_name() != "headless":
			code = DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
	return OS.get_keycode_string(code).to_upper()


## ¿Sirve [param event] como asignación? Teclas y botones de ratón, sin la rueda.
static func is_bindable(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key:
		return key.pressed and not key.echo and key.keycode != KEY_ESCAPE and key.physical_keycode != KEY_ESCAPE
	var button := event as InputEventMouseButton
	return button != null and button.pressed and button.button_index in MOUSE_NAMES


## Asigna [param event] a [param action] y lo guarda. Si ya lo usaba otra
## acción, se intercambian: esa se queda con lo que tenía esta. Devuelve la
## acción con la que se ha intercambiado (o &"" si no había choque).
static func rebind(action: StringName, event: InputEvent) -> StringName:
	load_saved()
	var clean := _clean(event)
	if clean == null or not InputMap.has_action(action):
		return &""
	var previous := event_of(action)
	var swapped := &""
	for other in ACTIONS:
		if other != action and _same(event_of(other), clean):
			swapped = other
			if previous:
				_bind(other, previous)
	_bind(action, clean)
	revision += 1
	_save()
	return swapped


## Vuelve a los controles de project.godot y olvida lo guardado.
static func reset() -> void:
	_loaded = true
	for action in ACTIONS:
		var setting: Variant = ProjectSettings.get_setting("input/" + String(action))
		if not (setting is Dictionary) or not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		for event: InputEvent in setting.get("events", []):
			InputMap.action_add_event(action, event)
	revision += 1
	var file := ConfigFile.new()
	if file.load(GameSettings.path) == OK and file.has_section(SECTION):
		file.erase_section(SECTION)
		file.save(GameSettings.path)


static func _bind(action: StringName, event: InputEvent) -> void:
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, event)


## Copia mínima del evento: solo la tecla física o el botón, sin modificadores.
static func _clean(event: InputEvent) -> InputEvent:
	var key := event as InputEventKey
	if key:
		var copy := InputEventKey.new()
		copy.physical_keycode = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return copy if copy.physical_keycode != KEY_NONE else null
	var button := event as InputEventMouseButton
	if button:
		var copy := InputEventMouseButton.new()
		copy.button_index = button.button_index
		return copy
	return null


static func _same(a: InputEvent, b: InputEvent) -> bool:
	if a == null or b == null:
		return false
	if a is InputEventKey and b is InputEventKey:
		return _physical(a) == _physical(b)
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return (a as InputEventMouseButton).button_index == (b as InputEventMouseButton).button_index
	return false


static func _physical(key: InputEventKey) -> Key:
	return key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode


static func _encode(event: InputEvent) -> Dictionary:
	if event is InputEventMouseButton:
		return {"raton": int((event as InputEventMouseButton).button_index)}
	if event is InputEventKey:
		return {"tecla": int(_physical(event))}
	return {}


static func _decode(stored: Variant) -> InputEvent:
	if not (stored is Dictionary):
		return null
	if stored.has("raton") and int(stored["raton"]) in MOUSE_NAMES:
		var button := InputEventMouseButton.new()
		button.button_index = int(stored["raton"]) as MouseButton
		return button
	if stored.has("tecla") and int(stored["tecla"]) > 0:
		var key := InputEventKey.new()
		key.physical_keycode = int(stored["tecla"]) as Key
		return key
	return null


static func _save() -> void:
	var file := ConfigFile.new()
	file.load(GameSettings.path) # conserva el resto de ajustes
	for action in ACTIONS:
		var event := event_of(action)
		if event:
			file.set_value(SECTION, String(action), _encode(event))
	file.save(GameSettings.path)
