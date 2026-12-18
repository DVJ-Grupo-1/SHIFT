class_name PauseMenu
extends CanvasLayer
## Menú de pausa. Se abre y se cierra con Esc (acción ui_cancel).

const GROUP := &"pause_menu"
const MAIN_MENU := "res://Scenes/UI/main_menu.tscn"

var _first_button: Button


## ¿Está abierto el menú de pausa de la escena?
static func is_open(context: Node) -> bool:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return false
	var menu := context.get_tree().get_first_node_in_group(GROUP) as PauseMenu
	return menu != null and menu.visible


func _ready() -> void:
	add_to_group(GROUP)
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not SettingsMenu.is_open(self):
		get_viewport().set_input_as_handled()
		toggle()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	# Las pantallas de derrota y victoria ya tienen sus propios botones
	if LevelFlow.is_showing_result(self):
		return
	# El apuntado a cámara lenta cambia Engine.time_scale: se cancela antes de pausar
	var possession := PossessionComponent.find(self)
	if possession:
		possession.end_aim()
	get_tree().paused = true
	visible = true
	_first_button.grab_focus()


func close() -> void:
	# Si el nivel aún no ha arrancado (o ya ha acabado), sigue congelado
	get_tree().paused = LevelFlow.is_frozen(self)
	visible = false


func _build() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)
	SpinBorder.attach(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var title := UITheme.label("PAUSA", UITheme.SIZE_LARGE, UITheme.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_first_button = _add_button(column, "Continuar", close)
	_add_button(column, "Reiniciar nivel", _restart)
	_add_button(column, "Ajustes", func() -> void: SettingsMenu.open(self))
	_add_button(column, "Volver al lobby", _go_to_lobby)
	_add_button(column, "Menú principal", _go_to_menu)
	_add_button(column, "Salir del juego", get_tree().quit)


func _add_button(parent: Node, text: String, action: Callable) -> Button:
	var button := UITheme.button(text)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _restart() -> void:
	_resume_clean()
	# Reiniciar es empezar la zona de cero, no volver al punto de guardado
	if get_tree().current_scene:
		ZoneState.clear(get_tree().current_scene.scene_file_path)
	get_tree().reload_current_scene()


func _go_to_lobby() -> void:
	_resume_clean()
	if ResourceLoader.exists(LevelFlow.LOBBY):
		if get_tree().current_scene:
			LevelTerminal.arriving_from = get_tree().current_scene.scene_file_path
		get_tree().change_scene_to_file(LevelFlow.LOBBY)


func _go_to_menu() -> void:
	_resume_clean()
	if ResourceLoader.exists(MAIN_MENU):
		get_tree().change_scene_to_file(MAIN_MENU)


func _resume_clean() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	visible = false
