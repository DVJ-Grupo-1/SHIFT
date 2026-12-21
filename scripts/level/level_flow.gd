class_name LevelFlow
extends CanvasLayer
## Ritmo de la partida dentro de un nivel:
##  - al empezar todo está quieto hasta la primera acción del jugador;
##  - al morir, tras la animación de muerte, el nivel se congela y sale la
##    pantalla de derrota;
##  - al poseer la terminal de salida sale la pantalla de victoria.
## Las dos pantallas ofrecen reiniciar el nivel o volver al lobby, el nivel desde
## el que se entra a los demás. Ganar desbloquea el siguiente nivel.
## En el lobby (escena del grupo "lobby") no hay espera ni resultado.
##
## Hay uno por escena y se crea solo al aparecer el jugador ([method ensure]).

const GROUP := &"level_flow"
const MAIN_MENU := "res://scenes/ui/main_menu.tscn"
const LOBBY := "res://levels/lobby.tscn"
const LOBBY_GROUP := &"lobby"
## Colores del crono en la victoria: marca nueva, y la diferencia según mejore o no.
const TIME_RECORD := Color(1.0, 0.82, 0.3)
const TIME_RECORD_DARK := Color(0.72, 0.55, 0.16)
const TIME_FASTER := UITheme.SUCCESS
const TIME_SLOWER := Color(1.0, 0.35, 0.35)
## Acciones que ponen el nivel en marcha.
const START_ACTIONS: Array[StringName] = [&"izquierda", &"derecha", &"arriba", &"abajo", &"saltar", &"poseer", &"atacar"]
## Segundos entre la muerte del jugador y la pantalla de derrota (deja ver la explosión).
const DEATH_DELAY := 1.2

enum Phase { WAITING, PLAYING, DEFEAT, VICTORY }

var phase: Phase = Phase.WAITING

## El nivel debe estar congelado por el flujo (aparte del menú de pausa).
var _frozen: bool = false
var _prompt: Label
var _tint: ColorRect
var _panel: Control
var _border: SpinBorder
var _title: Label
var _subtitle: Label
var _first_button: Button
var _next_button: Button
var _next_path: String = ""
## Terminal que dio la victoria: de ella sale la transición al siguiente nivel.
var _exit_terminal: ExitTerminal
var _watched_health: HealthComponent
var _time_label: Label
var _record_label: Label
var _gap_label: Label
var _best_label: Label
var _record_row: HBoxContainer
var _in_lobby: bool = false
var _lobby_button: Button

## Crono de cada nivel (ruta de escena -> segundos jugados). Es estático para
## que sobreviva a una recarga de la escena; se pone a cero al reiniciar el
## nivel, al entrar desde el lobby y al salir.
static var _run_times: Dictionary = {}


## Segundos jugados en el nivel actual (0 en el lobby).
static func elapsed(context: Node) -> float:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return 0.0
	var scene := context.get_tree().current_scene
	return float(_run_times.get(scene.scene_file_path, 0.0)) if scene else 0.0


static func clear_time(scene_path: String) -> void:
	_run_times.erase(scene_path)


## ¿Corre el crono en esta escena? (En el lobby no hay crono.)
static func is_timed(context: Node) -> bool:
	var flow := _find(context)
	return flow != null and not flow._in_lobby


## 83.456 -> "1:23.45"
static func format_time(seconds: float) -> String:
	var hundredths := int(floor(maxf(seconds, 0.0) * 100.0))
	@warning_ignore("integer_division")
	return "%d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]


## Garantiza que la escena actual tiene su control de flujo.
static func ensure(context: Node) -> LevelFlow:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	var tree := context.get_tree()
	var existing := tree.get_first_node_in_group(GROUP) as LevelFlow
	if existing:
		return existing
	var flow := LevelFlow.new()
	flow.name = "LevelFlow"
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(flow)
	return flow


## ¿Tiene el flujo congelado el nivel (esperando al jugador o en pantalla de resultado)?
static func is_frozen(context: Node) -> bool:
	var flow := _find(context)
	return flow != null and flow._frozen


## ¿Hay una pantalla de derrota o victoria a la vista?
static func is_showing_result(context: Node) -> bool:
	var flow := _find(context)
	return flow != null and flow._frozen and flow.phase in [Phase.DEFEAT, Phase.VICTORY]


## Muestra la pantalla de victoria (lo llama la terminal de salida).
static func show_victory(context: Node) -> void:
	var flow := ensure(context)
	if flow and flow.phase != Phase.DEFEAT:
		flow._exit_terminal = context as ExitTerminal
		flow._show_result(Phase.VICTORY)


static func _find(context: Node) -> LevelFlow:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	return context.get_tree().get_first_node_in_group(GROUP) as LevelFlow


func _ready() -> void:
	add_to_group(GROUP)
	layer = 20 # por encima del HUD, por debajo del menú de pausa
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_watch_player()
	var scene := get_tree().current_scene
	if scene and scene.is_in_group(LOBBY_GROUP):
		# El lobby no es una partida: se puede andar por él desde el principio
		_in_lobby = true
		phase = Phase.PLAYING
		_prompt.visible = false
		return
	_freeze()


func _exit_tree() -> void:
	# La pausa es global: que no sobreviva a la escena
	if _frozen and get_tree():
		get_tree().paused = false


func _input(event: InputEvent) -> void:
	if phase != Phase.WAITING or PauseMenu.is_open(self):
		return
	for action in START_ACTIONS:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			start()
			return


func _process(delta: float) -> void:
	if phase == Phase.PLAYING and not _in_lobby and not get_tree().paused:
		# Tiempo real: apuntar a cámara lenta no regala segundos
		var scene := get_tree().current_scene
		if scene:
			var path := scene.scene_file_path
			_run_times[path] = float(_run_times.get(path, 0.0)) + delta / maxf(Engine.time_scale, 0.01)
	if phase != Phase.WAITING or PauseMenu.is_open(self):
		return
	# Teclas que ya venían pulsadas al cargar el nivel
	for action in START_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			start()
			return


## Pone el nivel en marcha.
func start() -> void:
	if phase != Phase.WAITING:
		return
	phase = Phase.PLAYING
	_frozen = false
	get_tree().paused = false
	create_tween().tween_property(_prompt, "modulate:a", 0.0, 0.25)


func _freeze() -> void:
	_frozen = true
	Engine.time_scale = 1.0
	get_tree().paused = true


func _watch_player() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	_watched_health = player.get_node_or_null("HealthComponent") as HealthComponent
	if _watched_health and not _watched_health.died.is_connected(_on_player_died):
		_watched_health.died.connect(_on_player_died)


func _on_player_died() -> void:
	if phase == Phase.VICTORY or phase == Phase.DEFEAT:
		return
	if phase == Phase.WAITING:
		start()
	phase = Phase.DEFEAT
	# La pantalla se tiñe ya; los botones llegan cuando acaba la animación de muerte
	_tint.color = Color(0.25, 0.0, 0.02, 0.0)
	_tint.visible = true
	create_tween().tween_property(_tint, "color:a", 0.55, 0.5)
	await get_tree().create_timer(DEATH_DELAY, false).timeout
	if is_inside_tree():
		_show_result(Phase.DEFEAT)


func _show_result(result: Phase) -> void:
	if is_showing_result(self):
		return
	phase = result
	var possession := PossessionComponent.find(self)
	if possession:
		possession.end_aim()
	_freeze()

	var won := result == Phase.VICTORY
	_time_label.visible = false
	_record_row.visible = false
	if won and get_tree().current_scene:
		var path := get_tree().current_scene.scene_file_path
		GameProgress.complete(path)
		_show_time(path)
	var color := UITheme.SUCCESS if won else UITheme.DANGER
	_title.text = "VICTORIA" if won else "CONEXIÓN PERDIDA"
	# En el lobby también se muere (los pistones): se reaparece allí mismo
	_first_button.text = "Reaparecer" if _in_lobby else "Reiniciar nivel"
	_lobby_button.visible = not _in_lobby
	_title.add_theme_color_override("font_color", color)
	var scene := get_tree().current_scene
	_subtitle.text = LevelSequence.title_of(scene.scene_file_path).to_upper() if scene and not scene.scene_file_path.is_empty() else ""
	_subtitle.visible = not _subtitle.text.is_empty()

	if won:
		_tint.color = Color(0.0, 0.12, 0.08, 0.0)
		_tint.visible = true
		create_tween().tween_property(_tint, "color:a", 0.6, 0.4)
	_prompt.visible = false
	# En la derrota el marco va en rojo y gira al revés
	if _border:
		_border.danger = not won
	_panel.visible = true
	_panel.modulate.a = 0.0
	create_tween().tween_property(_panel, "modulate:a", 1.0, 0.3)
	_next_path = _next_level() if won else ""
	_next_button.visible = not _next_path.is_empty()
	if _next_button.visible:
		_next_button.grab_focus()
	else:
		_first_button.grab_focus()


## Tiempo de la partida ganada, comparado con la mejor marca guardada.
func _show_time(scene_path: String) -> void:
	var time := float(_run_times.get(scene_path, 0.0))
	if time <= 0.0:
		return
	var best := GameProgress.best_time(scene_path)
	GameProgress.record_time(scene_path, time)
	# Tu tiempo va en blanco, o en dorado si la marca es nueva. «RÉCORD» va en
	# dorado y su tiempo en dorado oscuro. Lo que cambia de color es la
	# diferencia entre paréntesis: verde si has tardado
	# menos, rojo si más, blanco si igual.
	var gap := time - best
	var beaten := best <= 0.0 or gap <= -0.005
	var color := TIME_RECORD if beaten else UITheme.TEXT
	_time_label.text = "TIEMPO " + format_time(time)
	_time_label.add_theme_color_override("font_color", color)
	_time_label.visible = true
	_best_label.text = ""
	if best <= 0.0:
		_record_label.text = "PRIMERA MARCA"
		_gap_label.text = ""
	else:
		# La palabra en dorado y, si no la has batido, su tiempo en dorado oscuro
		_record_label.text = "¡NUEVO RÉCORD!" if beaten else "RÉCORD"
		_best_label.text = "" if beaten else format_time(best)
		var gap_color := UITheme.TEXT
		if gap <= -0.005:
			gap_color = TIME_FASTER
		elif gap >= 0.005:
			gap_color = TIME_SLOWER
		_gap_label.text = "(%+.2f)" % (gap if absf(gap) >= 0.005 else 0.0)
		_gap_label.add_theme_color_override("font_color", gap_color)
	_best_label.visible = not _best_label.text.is_empty()
	_gap_label.visible = not _gap_label.text.is_empty()
	_record_row.visible = true


## Escena del nivel que va detrás del actual, o "" si este es el último.
func _next_level() -> String:
	var scene := get_tree().current_scene
	var sequence := LevelSequence.load_default()
	if scene == null or sequence == null:
		return ""
	var index := sequence.index_of(scene.scene_file_path)
	if index < 0 or index + 1 >= sequence.levels.size():
		return ""
	var path := LevelSequence.normalize(sequence.levels[index + 1])
	return path if ResourceLoader.exists(path) else ""


## Pasa directo al siguiente nivel con la transición de transferencia.
func _go_to_next() -> void:
	if _next_path.is_empty():
		return
	_next_button.disabled = true
	clear_time(get_tree().current_scene.scene_file_path)
	# Sigue congelado hasta que la transición cambia de escena (ver _exit_tree)
	LevelTransition.go(self, _next_path, _exit_point(), ParticleFX.PLAYER_COLOR)


## Punto del mundo del que sale la transición: la terminal de salida. El jugador
## ya está dentro de ella, pero su posición es donde lo pilló el salto, no la del quiosco.
func _exit_point() -> Vector2:
	if not is_instance_valid(_exit_terminal):
		for node in get_tree().current_scene.find_children("*", "Node2D", true, false):
			var terminal := node as ExitTerminal
			if terminal and terminal.is_completed:
				_exit_terminal = terminal
				break
	if is_instance_valid(_exit_terminal):
		return _exit_terminal.screen_center()
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		return player.global_position
	return get_viewport().get_canvas_transform().affine_inverse() * (get_viewport().get_visible_rect().size * 0.5)


func _restart() -> void:
	# Reiniciar es empezar de cero, no volver a un punto de guardado.
	# Sigue congelado hasta que la transición recarga la escena.
	LevelTransition.restart(self)


func _go_to_levels() -> void:
	_release()
	# Al llegar al lobby se aparece dentro de la terminal de este nivel
	if get_tree().current_scene:
		LevelTerminal.arriving_from = get_tree().current_scene.scene_file_path
		clear_time(get_tree().current_scene.scene_file_path)
	get_tree().change_scene_to_file(LOBBY if ResourceLoader.exists(LOBBY) else MAIN_MENU)


func _release() -> void:
	_frozen = false
	Engine.time_scale = 1.0
	get_tree().paused = false


func _build() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_tint = ColorRect.new()
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.visible = false
	root.add_child(_tint)

	# Aviso de arranque, parpadeando sobre el borde inferior
	_prompt = UITheme.label("MUÉVETE PARA EMPEZAR", UITheme.SIZE_NORMAL, UITheme.ACCENT)
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.position.y -= 70.0
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_prompt)
	var blink := _prompt.create_tween().set_loops()
	blink.tween_property(_prompt, "self_modulate:a", 0.35, 0.6)
	blink.tween_property(_prompt, "self_modulate:a", 1.0, 0.6)

	# Pantalla de resultado (derrota o victoria)
	_panel = CenterContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.visible = false
	root.add_child(_panel)

	var box := PanelContainer.new()
	_panel.add_child(box)
	_border = SpinBorder.attach(box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	box.add_child(column)

	_title = UITheme.label("", UITheme.SIZE_LARGE, UITheme.ACCENT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_subtitle = UITheme.label("", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_subtitle)

	_time_label = UITheme.label("", UITheme.SIZE_SMALL, UITheme.TEXT)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.visible = false
	column.add_child(_time_label)
	# La marca y, al lado, la diferencia con ella (cada una con su color)
	_record_row = HBoxContainer.new()
	_record_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_record_row.add_theme_constant_override("separation", 8)
	_record_row.visible = false
	column.add_child(_record_row)
	_record_label = UITheme.label("", UITheme.SIZE_SMALL, TIME_RECORD)
	_record_row.add_child(_record_label)
	_best_label = UITheme.label("", UITheme.SIZE_SMALL, TIME_RECORD_DARK)
	_record_row.add_child(_best_label)
	_gap_label = UITheme.label("", UITheme.SIZE_SMALL, UITheme.TEXT)
	_record_row.add_child(_gap_label)

	# Solo en la victoria, y si hay un nivel detrás en la secuencia
	_next_button = _add_button(column, "Siguiente nivel", _go_to_next)
	_next_button.visible = false
	_first_button = _add_button(column, "Reiniciar nivel", _restart)
	_lobby_button = _add_button(column, "Volver al lobby", _go_to_levels)


func _add_button(parent: Node, text: String, action: Callable) -> Button:
	var button := UITheme.button(text)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
