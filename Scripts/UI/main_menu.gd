extends Control
## Menú principal: jugar desde el primer nivel, elegir nivel o salir.
## La lista de niveles sale de Niveles/secuencia_niveles.tres.

const TITLE := "SHIFTBOUND"
const TAGLINE := "Hackea, posee y sobrevive a cada SHIFT del sistema"

var _level_list: VBoxContainer
var _play_button: Button
var _starting: bool = false


func _ready() -> void:
	# Por si se llega aquí desde una partida en pausa o a cámara lenta
	get_tree().paused = false
	Engine.time_scale = 1.0

	theme = UITheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_play_button.grab_focus()


func _build() -> void:
	var background := ColorRect.new()
	background.color = Color(0.03, 0.035, 0.08)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	# Las mismas motas de ambiente que en los niveles, cubriendo la pantalla
	var screen := get_viewport_rect().size
	var motes := EnvironmentParticles.new()
	motes.position = screen * 0.5
	add_child(motes)
	motes.emission_rect_extents = screen * 0.55
	motes.amount = 90
	motes.scale_amount_min = 2.0
	motes.scale_amount_max = 4.0
	motes.restart()

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(column)

	var title := UITheme.label(TITLE, UITheme.SIZE_TITLE, UITheme.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	var tagline := UITheme.label(TAGLINE, UITheme.SIZE_NORMAL, UITheme.TEXT_DIM)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(tagline)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 24.0)
	column.add_child(spacer)

	var sequence := LevelSequence.load_default()
	var levels: Array[String] = sequence.levels if sequence else []

	_play_button = _add_button(column, "Jugar", func() -> void: _start(levels[0] if not levels.is_empty() else ""))
	_play_button.disabled = levels.is_empty()
	var choose := _add_button(column, "Elegir nivel", _toggle_level_list)
	choose.disabled = levels.is_empty()

	_level_list = VBoxContainer.new()
	_level_list.add_theme_constant_override("separation", 6)
	_level_list.visible = false
	column.add_child(_level_list)
	for i in levels.size():
		var path := LevelSequence.normalize(levels[i])
		var entry := UITheme.button("%d · %s" % [i + 1, LevelSequence.title_of(path)])
		entry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		entry.pressed.connect(_start.bind(path))
		_level_list.add_child(entry)

	_add_button(column, "Salir", get_tree().quit)


func _add_button(parent: Node, text: String, action: Callable) -> Button:
	var button := UITheme.button(text)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _toggle_level_list() -> void:
	_level_list.visible = not _level_list.visible


func _start(scene_path: String) -> void:
	if _starting or scene_path.is_empty():
		return
	_starting = true
	# Misma animación de transferencia que entre niveles, desde el centro de la pantalla
	LevelTransition.go(self, LevelSequence.normalize(scene_path), get_viewport_rect().size * 0.5, UITheme.ACCENT)
