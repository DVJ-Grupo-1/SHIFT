extends Control
## Menú principal: jugar o salir. "Jugar" lleva al lobby, el nivel desde el que
## se entra a cada nivel desbloqueado poseyendo su terminal.

const TITLE := "SHIFTBOUND"
const TAGLINE := "Hackea, posee y sobrevive a cada SHIFT del sistema"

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

	_play_button = _add_button(column, "Jugar", func() -> void: _start(LevelFlow.LOBBY))
	_play_button.disabled = not ResourceLoader.exists(LevelFlow.LOBBY)
	_add_button(column, "Salir", get_tree().quit)


func _add_button(parent: Node, text: String, action: Callable) -> Button:
	var button := UITheme.button(text)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _start(scene_path: String) -> void:
	if _starting or scene_path.is_empty():
		return
	_starting = true
	# Misma animación de transferencia que entre niveles, desde el centro de la pantalla
	LevelTransition.go(self, LevelSequence.normalize(scene_path), get_viewport_rect().size * 0.5, UITheme.ACCENT)
