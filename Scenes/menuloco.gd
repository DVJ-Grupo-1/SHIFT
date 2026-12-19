extends Control
## Menú principal: JUGAR abre el selector (lobby o seguir por el último nivel
## desbloqueado) y SALIR cierra el juego.
##
## Arriba se enseña un solo control: mantener la tecla de infectar. Mientras se
## mantiene, el rótulo del juego se va hackeando de izquierda a derecha; si se
## suelta, se recupera. Al completarse, el menú se abre en plataformas, el
## virus sale del rótulo y el tutorial se amplía con el resto de controles. A
## partir de ahí se maneja como en el juego, salto de infección incluido, y
## los botones se siguen pulsando con el ratón (ver [MenuIntruder]).

enum Phase { WAITING, HACKING, BREACHED }

const CALM := Color(0.3, 0.93, 0.92)
const ALERT := Color(1.0, 0.23, 0.23)
const GLYPHS := "#$%&01<>/\\|=+*?"
## Píxeles de pantalla por cada píxel del menú (como el zoom del juego): todo el
## menú se dibuja en un lienzo pequeño y se amplía sin suavizar.
const VIEW_SHRINK := 3
## Ancho de los paneles y separación entre sus elementos, en píxeles del lienzo.
const PANEL_WIDTH := 184.0
const GAP := 3
## Separación entre botones una vez hackeado: el hueco en el que cabe el virus.
const GAP_HACKED := 22.0
const CONSOLE_LINES := 2
## Aire del tutorial: del borde de arriba a él, y de él al rótulo del menú.
const HINT_TOP := 6.0
const HINT_GAP := 6.0
## Líneas del tutorial ampliado.
const HINT_LINES := 2
## Mitad del alto de los paneles del menú (van centrados en el lienzo).
const PANEL_HALF := 120.0
## Segundos entre dos comentarios sueltos de la terminal.
const CHATTER_MIN := 9.0
const CHATTER_MAX := 16.0
## Lo que dice la consola en cada momento. Todas las frases de un grupo significan
## lo mismo; se elige una al azar (ver [method _line]). Cortas: caben en una línea.
const CONSOLE_TEXT := {
	# Al arrancar el menú
	&"online": [
		"sistema en línea", "sistema operativo", "núcleo estable", "todos los servicios activos",
		"arranque completado", "sin incidencias", "red segura", "vigilancia activa",
		"cortafuegos activo", "esperando órdenes",
	],
	# Empieza el hackeo
	&"incoming": [
		"conexión entrante desconocida", "paquete sin firma detectado", "origen no identificado",
		"tráfico anómalo en el puerto 22", "petición externa sin registrar", "señal extraña en la red",
		"alguien llama a la puerta", "handshake no reconocido", "escaneo de puertos detectado",
	],
	# El hackeo avanza
	&"denied": [
		"ACCESO NO AUTORIZADO", "INTRUSIÓN EN CURSO", "CORTAFUEGOS COMPROMETIDO", "CREDENCIALES FALSIFICADAS",
		"ALERTA DE SEGURIDAD", "PERMISOS ESCALADOS", "DEFENSAS SUPERADAS", "BRECHA EN EL PERÍMETRO",
	],
	# A punto de entrar
	&"infecting": [
		"infectando con virus.exe", "ejecutando virus.exe", "cargando virus.exe en memoria",
		"inyectando código hostil", "sobrescribiendo el rótulo", "virus.exe · 99 %",
		"copiando virus.exe al núcleo", "desempaquetando virus.exe",
	],
	# Se suelta la tecla antes de tiempo
	&"rejected": [
		"conexión rechazada", "intento bloqueado", "amenaza contenida", "conexión cerrada",
		"intruso expulsado", "puerto sellado", "falsa alarma", "cortafuegos restablecido",
	],
	# El virus ya anda suelto
	&"breached": [
		"control concedido · intruso detectado", "intruso dentro · alarma activada", "virus suelto · drones en camino",
		"sistema comprometido · alerta roja", "brecha confirmada · enviando drones", "virus.exe en ejecución · alarma",
		"perímetro roto · seguridad avisada",
	],
	# Lo matan
	&"killed": [
		"amenaza eliminada", "virus neutralizado", "intruso purgado", "virus.exe terminado",
		"proceso hostil detenido", "infección contenida", "objetivo abatido", "limpieza completada",
	],
	# De vez en cuando, con todo en calma
	&"idle_ok": [
		"sistema en orden", "0 amenazas detectadas", "temperatura del núcleo normal", "latido del servidor estable",
		"registro sin novedades", "copia de seguridad al día", "integridad 100 %", "ronda de vigilancia completada",
		"memoria libre suficiente", "todos los puertos cerrados", "nada que reportar", "uptime · 99,9 %",
	],
	# De vez en cuando, con el virus suelto
	&"idle_bad": [
		"KERNEL PANIC", "FALLO DE SEGMENTACIÓN", "memoria corrupta en 0x00FF", "integridad 12 %",
		"procesos zombi detectados", "el núcleo no responde", "DESBORDAMIENTO DE PILA", "registro ilegible",
		"temperatura crítica", "antivirus sin respuesta", "error fatal · reintentando", "sectores dañados en aumento",
	],
	# El virus infecta un dron
	&"possessed": [
		"dron comprometido", "unidad de seguridad infectada", "control del dron perdido", "dron fuera de la red",
		"firmware del dron sobrescrito", "DRON HOSTIL DETECTADO", "un dron ya no obedece", "telemetría del dron falsificada",
	],
	# El virus sale del dron
	&"ejected": [
		"dron recuperado", "infección expulsada del dron", "dron de vuelta en la red", "el virus cambia de cuerpo",
		"unidad liberada · virus a la vista", "enlace con el dron cortado",
	],
	# El menú se recompone
	&"restored": [
		"sistema restaurado", "volviendo a la normalidad", "servicios reiniciados", "integridad verificada",
		"copia de seguridad cargada", "alarma desactivada", "todo en orden", "menú recompuesto",
	],
}
## Alto de una línea de la consola y lo que tarda en subir al entrar otra.
const CONSOLE_LINE := 10.0
const CONSOLE_SCROLL := 0.12
## Margen izquierdo de la consola y de los iconos, en píxeles del lienzo.
const CONSOLE_MARGIN := 6.0
## Botón pisado por el virus: aclarado tenue, cada cuánto cambian sus letras y
## qué parte de ellas cambia cada vez.
const STOOD_TINT := Color(1.12, 1.28, 1.5)
const STOOD_STEP := 0.09
const STOOD_SCRAMBLE := 0.3

## Segundos manteniendo la tecla de infectar para hackear el rótulo entero.
@export var hack_time: float = 1.6
## Lo que tarda en recuperarse entero si se suelta la tecla.
@export var hack_recover: float = 0.8

@onready var menu_principal: VBoxContainer = $MenuPrincipal
@onready var selector_niveles: VBoxContainer = $SelectorNiveles

var _phase: Phase = Phase.WAITING
## Cuánto del rótulo está hackeado (0-1) y hasta qué aviso de la consola ha llegado.
var _hack: float = 0.0
var _hack_sound: Node = null   # zumbido sostenido mientras se hackea
var _hack_stage: int = 0
var _hack_fx_in: float = 0.0
var _title_fills: Array[ColorRect] = []
var _time: float = 0.0
var _starting: bool = false
var _continue_path: String = ""

var _backdrop: MenuBackdrop
var _intruder: MenuIntruder
## El lienzo de baja resolución y el control que lo amplía a la pantalla.
var _screen: SubViewportContainer
var _view: SubViewport
var _title_box: StyleBoxFlat
var _titles: Array[Label] = []
## Ventana de la consola (recorta lo que sale por arriba) y sus líneas a la vista.
var _console: Control
var _console_lines: Array[Label] = []
## Última frase usada de cada grupo de [constant CONSOLE_TEXT], para no repetirla.
var _last_line: Dictionary = {}
var _hint: RichTextLabel
var _hint_full: bool = false
var _keys_revision: int = -1
var _dash_key: Label
var _flash: ColorRect
var _chatter_in: float = 12.0
var _was_hosted: bool = false
## Iconos de habilidad como los del HUD, abajo a la izquierda: recarga del
## salto de infección y habilidad del cuerpo poseído.
var _abilities: HBoxContainer
var _dash_icon: AbilityIcon
var _host_box: VBoxContainer
var _host_icon: AbilityIcon
var _host_label: Label
var _host_id: int = 0
## La alarma salta cuando el jugador ya tiene el control, no en plena brecha.
var _alarm_on: bool = false
## Botón sobre el que está el virus, y el texto que tenía antes de hackearlo.
var _stood: Button
var _stood_text: String = ""
var _stood_in: float = 0.0
## Cuánto está corrompido el título (0-1).
var _scramble: float = 0.0
var _scramble_in: float = 0.0


func _ready() -> void:
	# Por si se llega aquí desde una partida en pausa o a cámara lenta
	get_tree().paused = false
	Engine.time_scale = 1.0
	# Para la música: aquí acaba habiendo un jugador, pero sigue siendo el menú
	add_to_group(&"main_menu")

	_add_settings_button()
	_build_effects()
	_build_abilities()
	_pixelate()
	_setup_titles()
	_setup_buttons()
	_setup_selector()

	# Al arrancar solo se ve el menú principal
	selector_niveles.visible = false
	_show_panel(menu_principal, false)
	_say(_line(&"online"), CALM)
	_write_hint()
	_hint.modulate.a = 1.0


# --- BOTONES DEL MENÚ PRINCIPAL ---
func _on_play_pressed() -> void:
	_show_panel(selector_niveles)

func _on_quit_button_pressed() -> void:
	get_tree().quit()

## Botón AJUSTES, copia del de SALIR y colocado justo encima.
func _add_settings_button() -> void:
	var quit := menu_principal.get_node_or_null("Button2") as Button
	if quit == null:
		return
	# Sin las señales del original: este no cierra el juego
	var settings := quit.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS) as Button
	settings.name = "Ajustes"
	settings.text = "AJUSTES"
	menu_principal.add_child(settings)
	menu_principal.move_child(settings, quit.get_index())
	settings.pressed.connect(func() -> void: SettingsMenu.open(self))

# --- BOTONES DEL SELECTOR DE NIVELES ---
func _on_lobby_pressed() -> void:
	_start(LevelFlow.LOBBY, selector_niveles.get_node("Button"))

func _on_continue_pressed() -> void:
	_start(_continue_path, selector_niveles.get_node("Button2"))

func _on_volver_pressed() -> void:
	_show_panel(menu_principal)


## Cambia de escena con la misma animación de transferencia que entre niveles.
func _start(scene_path: String, from: Control) -> void:
	if _starting or scene_path.is_empty():
		return
	_starting = true
	_stop_hack_sound(0.1)
	LevelTransition.go(self, LevelSequence.normalize(scene_path), from.get_global_rect().get_center() * VIEW_SHRINK, CALM)


# --- MONTAJE ---

## Pasa el menú entero a un lienzo de baja resolución y le añade el fondo
## animado, el virus, la consola y los avisos.
func _build_effects() -> void:
	_screen = SubViewportContainer.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.stretch = true
	_screen.stretch_shrink = VIEW_SHRINK
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view = SubViewport.new()
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_view.snap_2d_transforms_to_pixel = true
	_screen.add_child(_view)
	var content := get_children()
	add_child(_screen)
	for child in content:
		child.reparent(_view, false)

	_backdrop = MenuBackdrop.new()
	_view.add_child(_backdrop)
	_view.move_child(_backdrop, 1) # justo encima del degradado de fondo

	_intruder = MenuIntruder.new()
	_intruder.ui_scale = 1.0
	_intruder.stood_on.connect(_on_intruder_stood_on)
	_intruder.died.connect(_on_intruder_died)
	_intruder.gone.connect(_restore)

	# Abajo a la izquierda, como una terminal; los iconos de habilidad van encima
	_console = Control.new()
	_console.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_console.offset_left = CONSOLE_MARGIN
	_console.offset_right = CONSOLE_MARGIN + 320.0
	_console.offset_top = -8.0 - CONSOLE_LINES * CONSOLE_LINE
	_console.offset_bottom = -8.0
	_console.clip_contents = true
	_console.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_console.modulate.a = 0.75
	_view.add_child(_console)
	# Arriba: abajo lo taparía el virus al andar por el suelo
	# Texto con las teclas dibujadas (KeyGlyphs), por eso no es una etiqueta simple
	_hint = RichTextLabel.new()
	_hint.bbcode_enabled = false
	_hint.fit_content = true
	_hint.scroll_active = false
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint.clip_contents = false
	_hint.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_hint.add_theme_font_override("normal_font", PixelFont.get_font())
	_hint.add_theme_font_size_override("normal_font_size", PixelFont.SIZE)
	_hint.add_theme_color_override("default_color", Color(0.8, 0.9, 1.0))
	_hint.add_theme_constant_override("line_separation", 0)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hint.offset_top = HINT_TOP
	_view.add_child(_hint)

	# Después de los textos: el prota, los drones y sus efectos pasan por delante
	# del tutorial y de la consola
	_view.add_child(_intruder)

	_flash = ColorRect.new()
	_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_flash)


## Iconos de habilidad, a resolución de pantalla (como el HUD), sobre el lienzo.
func _build_abilities() -> void:
	_abilities = HBoxContainer.new()
	_abilities.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_abilities.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# Mismo margen izquierdo que la consola y justo por encima de sus líneas
	var above := (8.0 + CONSOLE_LINES * (PixelFont.SIZE + 2.0) + 4.0) * VIEW_SHRINK
	_abilities.offset_left = CONSOLE_MARGIN * VIEW_SHRINK
	_abilities.offset_top = -above
	_abilities.offset_bottom = -above
	_abilities.add_theme_constant_override("separation", 14)
	_abilities.alignment = BoxContainer.ALIGNMENT_BEGIN
	_abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_abilities.visible = false
	add_child(_abilities)

	var dash := VBoxContainer.new()
	dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash.add_theme_constant_override("separation", 2)
	_abilities.add_child(dash)
	_dash_icon = AbilityIcon.new()
	dash.add_child(_dash_icon)
	_dash_key = UITheme.label(KeyBindings.label(&"poseer"), UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	_dash_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dash.add_child(_dash_key)

	_host_box = VBoxContainer.new()
	_host_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host_box.add_theme_constant_override("separation", 2)
	_host_box.visible = false
	_abilities.add_child(_host_box)
	_host_icon = AbilityIcon.new()
	_host_icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_host_box.add_child(_host_icon)
	_host_label = UITheme.label("", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	_host_box.add_child(_host_label)


## Mismos estados que en el HUD de partida (ver [GameHUD]).
func _update_abilities() -> void:
	var prota := _intruder.prota() if _intruder.is_alive() else null
	var possession := PossessionComponent.of(prota)
	_abilities.visible = possession != null
	if possession == null:
		return
	if not _dash_icon.has_silhouette():
		_dash_icon.set_source(_frame_of(prota))
	if possession.dash_locked:
		_dash_icon.set_state(AbilityIcon.Mode.LOCKED, 0.0)
	elif possession.is_aiming or possession.is_dashing:
		_dash_icon.set_state(AbilityIcon.Mode.ACTIVE, 1.0)
	elif possession.can_dash():
		_dash_icon.set_state(AbilityIcon.Mode.READY, 1.0)
	else:
		_dash_icon.set_state(AbilityIcon.Mode.COOLDOWN, possession.dash_ready_ratio())

	var host: Node = possession.current_host
	var ability := HostAbility.of(host)
	_host_box.visible = ability != null
	if ability == null:
		return
	if host.get_instance_id() != _host_id:
		_host_id = host.get_instance_id()
		_host_icon.set_source(_frame_of(host))
		_host_label.text = "%s · %s" % [KeyBindings.label(&"habilidad"), ability.ability_name]
	if ability.is_active():
		_host_icon.set_state(AbilityIcon.Mode.ACTIVE, 1.0)
	elif ability.can_use():
		_host_icon.set_state(AbilityIcon.Mode.READY, 1.0)
	else:
		_host_icon.set_state(AbilityIcon.Mode.COOLDOWN, ability.ready_ratio())


func _frame_of(character: Node) -> Texture2D:
	if not is_instance_valid(character):
		return null
	for child in character.get_children():
		var sprite := child as AnimatedSprite2D
		if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation(sprite.animation):
			return sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
	return null


## Adapta los paneles de la escena al lienzo pequeño: fuente de píxeles, bordes
## de 1-2 px sin redondear ni suavizar, y tamaños a un tercio.
func _pixelate() -> void:
	var font := PixelFont.get_font()
	var done := {}
	var pills := UITheme.button_boxes(1.0)
	for panel: VBoxContainer in [menu_principal, selector_niveles]:
		panel.offset_left = -PANEL_WIDTH * 0.5
		panel.offset_right = PANEL_WIDTH * 0.5
		panel.offset_top = -PANEL_HALF
		panel.offset_bottom = PANEL_HALF
		panel.add_theme_constant_override("separation", GAP)
		for child: Control in panel.get_children():
			var is_title := child is Label
			child.add_theme_font_override("font", font)
			child.add_theme_font_size_override("font_size", PixelFont.SIZE * (2 if is_title else 1))
			child.add_theme_constant_override("outline_size", 0)
			if child is Button and not pills.is_empty():
				# Misma píldora de la hoja de sprites que el resto de menús
				for state: String in pills:
					child.add_theme_stylebox_override(state, pills[state])
				child.add_theme_color_override("font_hover_color", Color.WHITE)
				child.add_theme_color_override("font_focus_color", Color.WHITE)
				continue
			for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
				if not child.has_theme_stylebox_override(state):
					continue
				var style := child.get_theme_stylebox(state) as StyleBoxFlat
				if style == null:
					continue
				if not done.has(style):
					done[style] = _pixel_box(style, is_title)
				child.add_theme_stylebox_override(state, done[style])


## Copia de [param style] a escala del lienzo: mismos colores, líneas de píxel.
func _pixel_box(style: StyleBoxFlat, is_title: bool) -> StyleBoxFlat:
	var box := style.duplicate() as StyleBoxFlat
	box.anti_aliasing = false
	box.set_corner_radius_all(0)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_border_width(side, ceili(style.get_border_width(side) / 2.5))
	box.set_content_margin_all(4.0 if is_title else 3.0)
	return box


## Etiqueta suelta del lienzo, con la fuente de píxeles.
func _corner_label(preset: Control.LayoutPreset, color: Color) -> Label:
	var label := Label.new()
	label.set_anchors_preset(preset)
	label.add_theme_font_override("font", PixelFont.get_font())
	label.add_theme_font_size_override("font_size", PixelFont.SIZE)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(label)
	return label


## Los rótulos de los dos paneles comparten una caja propia para poder animar su borde.
func _setup_titles() -> void:
	for panel: Control in [menu_principal, selector_niveles]:
		var label := panel.get_node("Label") as Label
		if _title_box == null:
			_title_box = label.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		label.add_theme_stylebox_override("normal", _title_box)
		label.set_meta(&"text", label.text)
		_titles.append(label)
		# Franja que avanza por el rótulo mientras se hackea
		var fill := ColorRect.new()
		fill.color = Color(ALERT, 0.4)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fill.visible = false
		label.add_child(fill)
		_title_fills.append(fill)


func _setup_buttons() -> void:
	for button: Button in find_children("*", "Button", true, false):
		button.mouse_entered.connect(_on_button_hovered.bind(button))
		button.pressed.connect(_on_button_feedback.bind(button))


## El selector lleva al lobby (desde donde se entra a cada nivel) o directo al
## último nivel desbloqueado.
func _setup_selector() -> void:
	var lobby := selector_niveles.get_node("Button") as Button
	lobby.disabled = not ResourceLoader.exists(LevelFlow.LOBBY)
	var resume := selector_niveles.get_node("Button2") as Button
	var sequence := LevelSequence.load_default()
	if sequence == null or sequence.levels.is_empty():
		resume.visible = false
		return
	var index := mini(GameProgress.unlocked_count(), sequence.levels.size()) - 1
	_continue_path = LevelSequence.normalize(sequence.levels[index])
	resume.text = "CONTINUAR · NIVEL %d" % (index + 1)
	resume.disabled = not ResourceLoader.exists(_continue_path)


# --- PANELES ---

func _show_panel(panel: Control, animate: bool = true) -> void:
	for other: Control in [menu_principal, selector_niveles]:
		other.visible = other == panel
	_intruder.track(_platform_controls())
	# Nada preseleccionado: el foco llega con la primera tecla de navegación
	if not animate:
		return
	# Los elementos entran uno detrás de otro, con un chispazo en el rótulo
	var delay := 0.0
	for child: Control in panel.get_children():
		if not child.visible:
			continue
		child.modulate.a = 0.0
		var tween := child.create_tween()
		tween.tween_interval(delay)
		tween.tween_property(child, "modulate:a", 1.0, 0.16)
		delay += 0.05
	_scramble = 0.7
	create_tween().tween_property(self, "_scramble", 0.0, 0.3)


## El menú arranca sin ningún botón seleccionado (así la tecla de infectar va
## directa al hackeo). Con teclado o mando, la primera pulsación de navegación
## selecciona el primer botón, y a partir de ahí todo funciona como siempre.
func _input(event: InputEvent) -> void:
	if _phase == Phase.BREACHED:
		return
	for action: StringName in [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_accept", &"ui_focus_next", &"ui_focus_prev"]:
		if event.is_action_pressed(action):
			var first := _first_button(menu_principal if menu_principal.visible else selector_niveles)
			# Los botones viven en el lienzo del menú: el foco se mira allí
			if first and first.focus_mode != Control.FOCUS_NONE and first.get_viewport().gui_get_focus_owner() == null:
				first.grab_focus()
				get_viewport().set_input_as_handled()
			return


func _first_button(panel: Control) -> Button:
	for child in panel.get_children():
		if child is Button and child.visible and not child.disabled:
			return child
	return null


## Rótulos y botones de los dos paneles: lo que el virus puede pisar.
func _platform_controls() -> Array[Control]:
	var controls: Array[Control] = []
	for panel: Control in [menu_principal, selector_niveles]:
		for child in panel.get_children():
			if child is Label or child is Button:
				controls.append(child)
	return controls


# --- VIDA DEL MENÚ ---

func _process(delta: float) -> void:
	_time += delta
	_update_titles(delta)
	_update_chatter(delta)
	_update_keys()
	_update_alarm(delta)
	_update_abilities()
	_update_stood(delta)
	if _phase != Phase.BREACHED and not _starting:
		_update_hack(delta)


## Mantener la tecla de infectar hackea el rótulo poco a poco; soltarla lo deja
## recuperarse. Todo lo demás (fondo, consola, temblor) sigue ese avance.
func _update_hack(delta: float) -> void:
	var holding := Input.is_action_pressed("poseer")
	if holding:
		_hack = minf(_hack + delta / hack_time, 1.0)
	else:
		_hack = maxf(_hack - delta / hack_recover, 0.0)
	_phase = Phase.HACKING if _hack > 0.0 else Phase.WAITING
	_backdrop.glitch = _hack
	_title_box.border_color = CALM.lerp(ALERT, minf(_hack * 2.0, 1.0))
	for i in _titles.size():
		var fill := _title_fills[i]
		fill.visible = _hack > 0.0
		fill.position = Vector2.ZERO
		fill.size = Vector2(roundf(_titles[i].size.x * _hack), _titles[i].size.y)
	_hint.modulate.a = 1.0 if holding else 0.65 + 0.35 * sin(_time * 4.0)

	var stage := 0 if _hack <= 0.0 else (1 if _hack < 0.4 else (2 if _hack < 0.8 else 3))
	if stage > _hack_stage:
		Sfx.play(self, Sfx.Id.GLITCH, null, 0.9 + 0.15 * stage, -4.0)
		_say(_line([&"incoming", &"denied", &"infecting"][stage - 1]), ALERT)
	elif stage == 0 and _hack_stage > 0:
		_say(_line(&"rejected"), CALM)
	_hack_stage = stage

	# Zumbido sostenido mientras se mantiene la tecla: sube de tono con el avance
	if holding and not is_instance_valid(_hack_sound):
		_hack_sound = Sfx.loop(self, Sfx.Id.HACK_LOOP)
	elif not holding and _hack_sound != null:
		_stop_hack_sound(0.2)
	Sfx.set_pitch(_hack_sound, Sfx.Id.HACK_LOOP, 0.8 + 0.6 * _hack)

	if holding:
		# Chispas en el frente de avance y un temblor que crece
		_hack_fx_in -= delta
		if _hack_fx_in <= 0.0:
			_hack_fx_in = 0.12
			var rect := _visible_title().get_global_rect()
			_intruder.sparks(rect.position + Vector2(rect.size.x * _hack, randf() * rect.size.y), ParticleFX.Kind.SPARKS, ALERT)
			_shake(0.12, 0.5 + 1.5 * _hack)
		if _hack >= 1.0:
			_breach()


## La alarma del juego dura lo que el virus siga vivo en el menú: mientras
## tanto se le dice al director que lo siguen viendo, y de ahí salen la viñeta,
## la sirena y la subida de la música, como en un nivel.
func _update_alarm(_delta: float) -> void:
	if _phase != Phase.BREACHED or _starting:
		return
	var director := AlertDirector.get_instance(self)
	if director == null:
		return
	if _intruder.is_alive():
		if director.mode != AlertDirector.Mode.COMBAT and _alarm_on:
			director.report_alert(null)
		director.report_sighting()
	_backdrop.glitch = 0.3 * director.intensity
	_title_box.border_color = CALM.lerp(ALERT, director.intensity)


func _on_intruder_died() -> void:
	_alarm_on = false
	var director := AlertDirector.get_instance(self)
	if director and director.mode == AlertDirector.Mode.COMBAT:
		director._calm_down()
	_say(_line(&"killed"), ALERT)
	_shake(0.3, 2.0)


## El menú vuelve a estar como al arrancar: junto, con foco y la pista inicial.
func _restore() -> void:
	_stop_hack_sound(0.1)
	_phase = Phase.WAITING
	_hack = 0.0
	_hack_stage = 0
	for panel: VBoxContainer in [menu_principal, selector_niveles]:
		var from := float(panel.get_theme_constant("separation"))
		var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_method(func(value: float) -> void: panel.add_theme_constant_override("separation", roundi(value)), from, float(GAP), 0.4)
		tween.parallel().tween_property(panel, "offset_top", -PANEL_HALF, 0.4)
		tween.parallel().tween_property(panel, "offset_bottom", PANEL_HALF, 0.4)
	for button: Button in find_children("*", "Button", true, false):
		button.focus_mode = Control.FOCUS_ALL
	_hint_full = false
	_write_hint()
	_hint.visible_characters = -1
	_say(_line(&"restored"), CALM)


func _visible_title() -> Label:
	return _titles[0] if menu_principal.visible else _titles[1]


## El borde del rótulo late despacio, y el texto se corrompe según [member _scramble].
func _update_titles(delta: float) -> void:
	if _phase != Phase.HACKING:
		var pulse := 0.5 + 0.5 * sin(_time * 2.2)
		_title_box.border_color = CALM.darkened(0.25 * pulse)
		# De vez en cuando, un parpadeo suelto: algo no va del todo bien ahí dentro
		if _phase == Phase.WAITING and _scramble <= 0.0 and randf() < delta * 0.25:
			_scramble = 0.35
			create_tween().tween_property(self, "_scramble", 0.0, 0.18)
	_scramble_in -= delta
	if _scramble_in > 0.0:
		return
	_scramble_in = 0.05
	for label in _titles:
		var text: String = label.get_meta(&"text")
		if _scramble > 0.0 or _hack > 0.0:
			# Lo ya hackeado, a la izquierda del frente, sale corrupto del todo
			var hacked := int(ceil(text.length() * _hack)) if _phase == Phase.HACKING else 0
			var out := ""
			for i in text.length():
				out += GLYPHS[randi() % GLYPHS.length()] if i < hacked or randf() < _scramble else text[i]
			text = out
		label.text = text


func _on_button_hovered(button: Button) -> void:
	if button.disabled or _starting:
		return
	var rect := button.get_global_rect()
	_intruder.sparks(rect.position + Vector2(2.0, rect.size.y * 0.5), ParticleFX.Kind.HIT, CALM, Vector2.RIGHT)


func _on_button_feedback(button: Button) -> void:
	var rect := button.get_global_rect()
	_intruder.sparks(rect.get_center(), ParticleFX.Kind.IMPACT, CALM)


# --- CONSOLA ---

## Escribe una línea en la consola de la esquina, letra a letra.
## Una de las frases de [constant CONSOLE_TEXT] para ese momento, al azar y sin
## repetir la última que salió de ese mismo grupo.
## Comentarios sueltos de la terminal: pocos y espaciados, según cómo va la cosa,
## y un aviso cada vez que el virus infecta un dron o sale de él.
func _update_chatter(delta: float) -> void:
	if _starting:
		return
	var prota := _intruder.prota() if _intruder.is_alive() else null
	var possession := PossessionComponent.of(prota) if prota else null
	var hosted := possession != null and is_instance_valid(possession.current_host)
	if hosted != _was_hosted:
		_was_hosted = hosted
		if prota:
			_say(_line(&"possessed" if hosted else &"ejected"), ALERT)
			_chatter_in = randf_range(CHATTER_MIN, CHATTER_MAX)
	# En pleno hackeo o muriendo ya habla la consola por su cuenta
	if _phase == Phase.HACKING or (_phase == Phase.BREACHED and prota == null):
		return
	_chatter_in -= delta
	if _chatter_in > 0.0:
		return
	_chatter_in = randf_range(CHATTER_MIN, CHATTER_MAX)
	if _phase == Phase.BREACHED:
		_say(_line(&"idle_bad"), ALERT)
	else:
		_say(_line(&"idle_ok"), CALM)


func _line(key: StringName) -> String:
	var options: Array = CONSOLE_TEXT[key]
	var pick := randi() % options.size()
	if options.size() > 1 and pick == int(_last_line.get(key, -1)):
		pick = (pick + 1 + randi() % (options.size() - 1)) % options.size()
	_last_line[key] = pick
	return options[pick]


func _say(text: String, color: Color) -> void:
	# Como una terminal: lo que había sube una línea (y lo que no cabe se va por
	# arriba) y la nueva se escribe abajo, cada una con su color
	for line: Label in _console_lines.duplicate():
		var to: float = line.get_meta(&"y") - CONSOLE_LINE
		line.set_meta(&"y", to)
		var scroll := line.create_tween()
		scroll.tween_property(line, "position:y", to, CONSOLE_SCROLL)
		if to < 0.0:
			_console_lines.erase(line)
			scroll.tween_callback(line.queue_free)

	var bottom := (CONSOLE_LINES - 1) * CONSOLE_LINE
	var label := Label.new()
	label.add_theme_font_override("font", PixelFont.get_font())
	label.add_theme_font_size_override("font_size", PixelFont.SIZE)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = "> " + text
	label.position = Vector2(0.0, bottom)
	label.set_meta(&"y", bottom)
	label.visible_characters = 0
	_console.add_child(label)
	_console_lines.append(label)
	# Empieza a escribirse cuando la anterior ya ha dejado el sitio
	var typing := label.create_tween()
	typing.tween_interval(CONSOLE_SCROLL)
	typing.tween_property(label, "visible_characters", label.text.length(), minf(text.length() * 0.018, 0.5))


func _wait(seconds: float) -> Signal:
	var tween := create_tween()
	tween.tween_interval(seconds)
	return tween.finished


# --- EL HACKEO ---

## Píxeles que debe bajar [param panel] al abrirse para que su rótulo quede a
## [constant HINT_GAP] del tutorial ampliado (dos líneas de teclas dibujadas).
func _drop_for(panel: VBoxContainer) -> float:
	var height := 0.0
	var count := 0
	for child: Control in panel.get_children():
		if child.visible:
			height += child.size.y
			count += 1
	height += GAP_HACKED * maxi(count - 1, 0)
	var title_top := _view.size.y * 0.5 - height * 0.5
	var hint_bottom := HINT_TOP + HINT_LINES * (KeyGlyphs.CELL + 1.0)
	return maxf(roundf(hint_bottom + HINT_GAP - title_top), 0.0)


func _exit_tree() -> void:
	_stop_hack_sound(0.0)


func _stop_hack_sound(fade: float) -> void:
	Sfx.stop(_hack_sound, fade)
	_hack_sound = null


## Brecha: el virus sale del rótulo y el menú se abre en plataformas.
func _breach() -> void:
	var title := _visible_title()
	_stop_hack_sound(0.08)
	Sfx.play(self, Sfx.Id.GLITCH, null, 0.75)
	_phase = Phase.BREACHED
	_hack = 0.0
	for fill in _title_fills:
		fill.visible = false
	_scramble = 1.0
	_flash.color.a = 0.1 if GameSettings.reduce_flashes() else 0.35
	create_tween().tween_property(_flash, "color:a", 0.0, 0.25)
	_shake(0.25, 2.5)
	for panel: VBoxContainer in [menu_principal, selector_niveles]:
		var from := float(panel.get_theme_constant("separation"))
		var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_method(func(value: float) -> void: panel.add_theme_constant_override("separation", roundi(value)), from, GAP_HACKED, 0.55)
		# Y baja lo justo para dejar aire entre el tutorial ampliado y el rótulo
		var drop := _drop_for(panel)
		tween.parallel().tween_property(panel, "offset_top", -PANEL_HALF + drop, 0.55)
		tween.parallel().tween_property(panel, "offset_bottom", PANEL_HALF + drop, 0.55)
	_intruder.breach(title.get_global_rect().get_center())
	create_tween().tween_property(self, "_scramble", 0.0, 0.5)

	# El virus manda ahora: el teclado ya no mueve el foco de los botones
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	for button: Button in find_children("*", "Button", true, false):
		button.focus_mode = Control.FOCUS_NONE

	await _wait(0.6)
	if not _intruder.is_alive():
		return
	_say(_line(&"breached"), ALERT)
	_alarm_on = true
	# El tutorial se amplía: de la única tecla del principio a todos los controles
	_hint.modulate.a = 1.0
	_hint_full = true
	_write_hint()
	_hint.visible_characters = 0
	create_tween().tween_property(_hint, "visible_characters", _hint.get_total_character_count(), 0.9)


## Sacude el menú entero durante [param seconds].
func _shake(seconds: float, strength: float) -> void:
	var tween := create_tween()
	var steps := maxi(int(seconds / 0.04), 1)
	for i in steps:
		var fade := 1.0 - float(i) / steps
		# A saltos de píxel del lienzo
		var jolt := (Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength * fade * GameSettings.shake_scale()).round() * VIEW_SHRINK
		tween.tween_property(_screen, "position", jolt, 0.04)
	tween.tween_property(_screen, "position", Vector2.ZERO, 0.04)


## Nombre de la primera tecla de una acción, entre corchetes.
func _key(action: StringName) -> String:
	return "[%s]" % KeyBindings.label(action)


## El tutorial de arriba: una sola tecla al principio y todos los controles
## cuando el virus ya está suelto. Siempre con las teclas asignadas ahora.
## Las acciones van entre llaves y se pintan con el dibujo de su tecla.
func _hint_text() -> String:
	if not _hint_full:
		return "MANTÉN {poseer} PARA INFECTAR"
	return "{poseer} INFECTAR · MANTÉN, APUNTA Y SUELTA\n{izquierda} {derecha} MOVER · {saltar} SALTAR · {abajo} BAJAR · BOTONES: RATÓN"


## Escribe el tutorial en [member _hint], centrado, cambiando cada {acción}
## por el dibujo de su tecla (o su nombre si la hoja no la tiene).
func _write_hint() -> void:
	_hint.clear()
	_hint.push_paragraph(HORIZONTAL_ALIGNMENT_CENTER)
	var chunks := _hint_text().split("{")
	_hint.add_text(chunks[0])
	for i in range(1, chunks.size()):
		var parts := chunks[i].split("}", true, 1)
		KeyGlyphs.add(_hint, StringName(parts[0]))
		if parts.size() > 1:
			_hint.add_text(parts[1])
	_hint.pop()


## Si el jugador cambia los controles en ajustes, los textos se ponen al día.
func _update_keys() -> void:
	if _keys_revision == KeyBindings.revision:
		return
	_keys_revision = KeyBindings.revision
	_write_hint()
	_hint.visible_characters = -1
	if is_instance_valid(_dash_key):
		_dash_key.text = KeyBindings.label(&"poseer")
	_host_id = 0 # el rótulo de la habilidad del huésped se vuelve a escribir


# --- EL VIRUS Y LOS BOTONES ---

## El botón que pisa el virus se va hackeando: sus letras cambian cada poco y
## se aclara un poco, sin llegar al azul de cuando tiene el cursor encima.
func _on_intruder_stood_on(control: Control) -> void:
	if is_instance_valid(_stood):
		_stood.text = _stood_text
		_stood.self_modulate = Color.WHITE
	_stood = control as Button
	if _stood == null:
		return
	_stood_text = _stood.text
	_stood.self_modulate = STOOD_TINT
	_stood_in = 0.0


## Cambia unas pocas letras del botón pisado por símbolos, cada [constant STOOD_STEP].
func _update_stood(delta: float) -> void:
	if not is_instance_valid(_stood):
		return
	_stood_in -= delta
	if _stood_in > 0.0:
		return
	_stood_in = STOOD_STEP
	var out := ""
	for i in _stood_text.length():
		var keep := _stood_text[i] == " " or randf() > STOOD_SCRAMBLE
		out += _stood_text[i] if keep else GLYPHS[randi() % GLYPHS.length()]
	_stood.text = out
