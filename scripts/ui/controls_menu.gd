class_name ControlsMenu
extends CanvasLayer
## Panel de controles: una fila por acción con su tecla o botón. Al pulsar una
## fila espera la siguiente tecla o botón de ratón y se lo asigna (Esc cancela).
## Si ya lo usaba otra acción, se intercambian. Se abre desde [SettingsMenu],
## encima de él, y funciona con el juego en pausa.
##
## Las asignaciones viven en [KeyBindings]; aquí solo se muestran y se cambian.

const GROUP := &"controls_menu"
const ROW_WIDTH := 600.0
const KEY_WIDTH := 234.0
const WAITING := "PULSA UNA TECLA..."

var _buttons: Dictionary = {}   # acción -> Button
var _capturing: StringName = &""
var _note: Label
var _first: Button


static func open(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var tree := context.get_tree()
	if tree.get_first_node_in_group(GROUP):
		return
	var menu := ControlsMenu.new()
	menu.name = "ControlsMenu"
	tree.root.add_child(menu)


static func is_open(context: Node) -> bool:
	return is_instance_valid(context) and context.is_inside_tree() and context.get_tree().get_first_node_in_group(GROUP) != null


func _ready() -> void:
	add_to_group(GROUP)
	layer = 41 # justo encima de los ajustes
	process_mode = Node.PROCESS_MODE_ALWAYS
	KeyBindings.load_saved()
	_build()
	_first.grab_focus()


func _input(event: InputEvent) -> void:
	if _capturing != &"":
		# Mientras espera una tecla, nada llega a los botones ni al juego
		if event is InputEventKey or event is InputEventMouseButton:
			get_viewport().set_input_as_handled()
		if event.is_action_pressed("ui_cancel"):
			_stop_capture("Cancelado")
		elif KeyBindings.is_bindable(event):
			_assign(event)
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	queue_free()
	# El foco vuelve al panel de ajustes de debajo
	var settings := get_tree().get_first_node_in_group(SettingsMenu.GROUP) as SettingsMenu
	if settings:
		settings.focus_controls()


func _build() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)
	SpinBorder.attach(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)

	var title := UITheme.label("CONTROLES", UITheme.SIZE_LARGE, UITheme.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var line := ColorRect.new()
	line.color = UITheme.PANEL_BORDER
	line.custom_minimum_size.y = UITheme.PIXEL
	column.add_child(line)

	for action in KeyBindings.ACTIONS:
		if not InputMap.has_action(action):
			continue
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(ROW_WIDTH, 36.0)
		row.add_theme_constant_override("separation", 12)
		column.add_child(row)
		var label := UITheme.label(String(KeyBindings.NAMES.get(action, action)))
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var button := UITheme.button("", KEY_WIDTH)
		button.pressed.connect(_start_capture.bind(action))
		button.focus_entered.connect(func() -> void: label.add_theme_color_override("font_color", UITheme.ACCENT))
		button.focus_exited.connect(func() -> void: label.add_theme_color_override("font_color", UITheme.TEXT))
		button.mouse_entered.connect(button.grab_focus)
		row.add_child(button)
		_buttons[action] = button
		if _first == null:
			_first = button

	_note = UITheme.label("", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.custom_minimum_size.y = 30.0
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(_note)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 18)
	column.add_child(buttons)
	var reset := UITheme.button("Restablecer", 240.0)
	reset.pressed.connect(_on_reset)
	buttons.add_child(reset)
	var back := UITheme.button("Volver", 240.0)
	back.pressed.connect(close)
	buttons.add_child(back)
	_show_keys()
	_say("Pulsa una acción para cambiar su tecla")


func _show_keys() -> void:
	for action: StringName in _buttons:
		(_buttons[action] as Button).text = KeyBindings.label(action)


func _say(text: String, color: Color = UITheme.TEXT_DIM) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", color)


func _start_capture(action: StringName) -> void:
	if _capturing != &"":
		return
	_capturing = action
	var button := _buttons[action] as Button
	button.text = WAITING
	_say("Tecla o botón del ratón · ESC cancela", UITheme.ACCENT)


func _stop_capture(note: String) -> void:
	_capturing = &""
	_show_keys()
	_say(note)


func _assign(event: InputEvent) -> void:
	var action := _capturing
	var swapped := KeyBindings.rebind(action, event)
	Sfx.play(self, Sfx.Id.UI_CLICK)
	if swapped != &"":
		_stop_capture("Intercambiado con «%s»" % String(KeyBindings.NAMES.get(swapped, swapped)))
	else:
		_stop_capture("%s: %s" % [String(KeyBindings.NAMES.get(action, action)), KeyBindings.label(action)])
	(_buttons[action] as Button).grab_focus()


func _on_reset() -> void:
	KeyBindings.reset()
	_show_keys()
	_say("Controles de fábrica")
