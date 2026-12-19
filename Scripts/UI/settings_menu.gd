class_name SettingsMenu
extends CanvasLayer
## Menú de configuración y accesibilidad. Se abre con [method open] desde el
## menú de pausa o el principal, encima de lo que haya, y se cierra con Esc o
## con «Volver». Mientras está abierto el juego queda en pausa.
##
## Los ajustes viven en [GameSettings]; aquí solo se muestran y se cambian.
## Todo se maneja con teclado o mando (arriba/abajo para moverse,
## izquierda/derecha para cambiar el valor) además de con el ratón.

const GROUP := &"settings_menu"
const ROW_WIDTH := 600.0
## Ancho de la columna del valor («100%», «SI»), a la derecha del control
const VALUE_WIDTH := 78.0
const CONTROL_WIDTH := 144.0

var _was_paused: bool = false
var _first: Control
## clave -> función que vuelve a pintar su control (para «Restablecer»)
var _refresh: Array[Callable] = []


## Abre el menú de ajustes sobre la escena actual (si no lo está ya).
static func open(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var tree := context.get_tree()
	if tree.get_first_node_in_group(GROUP):
		return
	var menu := SettingsMenu.new()
	menu.name = "SettingsMenu"
	tree.root.add_child(menu)


static func is_open(context: Node) -> bool:
	return is_instance_valid(context) and context.is_inside_tree() and context.get_tree().get_first_node_in_group(GROUP) != null


func _ready() -> void:
	add_to_group(GROUP)
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	_was_paused = get_tree().paused
	get_tree().paused = true
	_build()
	_first.grab_focus()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		# Que el Esc no llegue al menú de pausa de debajo
		get_viewport().set_input_as_handled()
		close()


func close() -> void:
	get_tree().paused = _was_paused
	queue_free()


func _build() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.02, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	center.add_child(panel)
	SpinBorder.attach(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	panel.add_child(column)

	var title := UITheme.label("AJUSTES", UITheme.SIZE_LARGE, UITheme.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_section(column, "SONIDO")
	_first = _slider(column, "Volumen general", "master")
	_slider(column, "Música", "music")
	_slider(column, "Efectos", "sfx")

	_section(column, "PANTALLA")
	_toggle(column, "Pantalla completa", "fullscreen")

	_section(column, "JUEGO")
	_toggle(column, "Mostrar crono", "show_timer")

	_section(column, "ACCESIBILIDAD")
	_slider(column, "Temblor de cámara", "shake")
	_toggle(column, "Reducir destellos", "reduce_flashes")
	_choice(column, "Tiempo de apuntado", "aim_time", GameSettings.AIM_TIME_NAMES)

	var gap := Control.new()
	gap.custom_minimum_size.y = 9.0
	column.add_child(gap)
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


func _section(parent: Node, text: String) -> void:
	var label := UITheme.label(text, UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	label.custom_minimum_size.y = 30.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	parent.add_child(label)
	# Raya de un píxel de sprite bajo el rótulo
	var line := ColorRect.new()
	line.color = UITheme.PANEL_BORDER
	line.custom_minimum_size.y = UITheme.PIXEL
	parent.add_child(line)


## Fila con el nombre a la izquierda; el control y su valor van a la derecha.
func _row(parent: Node, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(ROW_WIDTH, 36.0)
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := UITheme.label(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


## El nombre de la fila se enciende mientras su control tiene el foco.
func _follow_focus(row: HBoxContainer, control: Control) -> void:
	var label := row.get_child(0) as Label
	control.focus_entered.connect(func() -> void: label.add_theme_color_override("font_color", UITheme.ACCENT))
	control.focus_exited.connect(func() -> void: label.add_theme_color_override("font_color", UITheme.TEXT))
	control.mouse_entered.connect(control.grab_focus)


func _value_label(row: HBoxContainer) -> Label:
	var label := UITheme.label("", UITheme.SIZE_NORMAL, UITheme.ACCENT)
	label.custom_minimum_size.x = VALUE_WIDTH
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(label)
	return label


## Ajuste de 0 a 100 %, de 5 en 5.
func _slider(parent: Node, text: String, key: String) -> Control:
	var row := _row(parent, text)
	var slider := SpriteSlider.new()
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	_follow_focus(row, slider)
	var number := _value_label(row)

	var show := func() -> void:
		slider.set_value_no_signal(roundf(float(GameSettings.value(key)) * 100.0))
		slider.queue_redraw()
		number.text = "%d%%" % int(slider.value)
	show.call()
	_refresh.append(show)
	slider.value_changed.connect(func(new_value: float) -> void:
		GameSettings.set_value(key, new_value / 100.0)
		number.text = "%d%%" % int(new_value)
		# Se oye el nivel nuevo al mover un volumen
		if key in ["master", "sfx"]:
			Sfx.play(self, Sfx.Id.UI_HOVER))
	return slider


func _toggle(parent: Node, text: String, key: String) -> Control:
	var row := _row(parent, text)
	var switch := SpriteSwitch.new()
	# Mismo ancho que un deslizador: los controles empiezan todos en la misma columna
	switch.custom_minimum_size.x = CONTROL_WIDTH
	row.add_child(switch)
	_follow_focus(row, switch)
	var state := _value_label(row)
	var show := func() -> void:
		switch.set_pressed_no_signal(bool(GameSettings.value(key)))
		switch.queue_redraw()
		state.text = "SI" if switch.button_pressed else "NO"
		state.add_theme_color_override("font_color", UITheme.ACCENT if switch.button_pressed else UITheme.TEXT_DIM)
	show.call()
	_refresh.append(show)
	switch.toggled.connect(func(on: bool) -> void:
		GameSettings.set_value(key, on)
		show.call())
	return switch


## Ajuste con unas pocas opciones con nombre, entre dos flechas.
func _choice(parent: Node, text: String, key: String, names: PackedStringArray) -> Control:
	var row := _row(parent, text)
	var choice := SpriteChoice.new()
	choice.options = names
	choice.custom_minimum_size.x = CONTROL_WIDTH + 12.0 + VALUE_WIDTH
	row.add_child(choice)
	_follow_focus(row, choice)
	var show := func() -> void: choice.selected = clampi(int(GameSettings.value(key)), 0, names.size() - 1)
	show.call()
	_refresh.append(show)
	choice.changed.connect(func(index: int) -> void:
		GameSettings.set_value(key, index)
		Sfx.play(self, Sfx.Id.UI_CLICK))
	return choice


func _on_reset() -> void:
	GameSettings.reset()
	for show in _refresh:
		show.call()
