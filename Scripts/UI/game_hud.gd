class_name GameHUD
extends CanvasLayer
## Interfaz de partida: vida, objetivo, estado de alerta, disfraz, tiempo de
## apuntado, nombre del nivel y pantalla de muerte. Incluye el menú de pausa.
##
## Hay uno por escena y se crea solo al aparecer el jugador ([method ensure]):
## no hay que añadirlo a mano a los niveles.

const GROUP := &"game_hud"

const BAR_SIZE := Vector2(190.0, 12.0)

var _player: Node2D
var _player_health: HealthComponent
var _possession: PossessionComponent
var _terminal: ExitTerminal

var _health_title: Label
var _health_bar: ProgressBar
var _disguise: Label
var _overload_title: Label
var _overload_bar: ProgressBar
var _alert: Label
var _objective: Label
var _aim_bar: ProgressBar
var _banner: Label
var _death: Control

var _last_health_ratio: float = 1.0
var _search_timer: float = 0.0


## Garantiza que la escena actual tiene su HUD.
static func ensure(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var tree := context.get_tree()
	if tree.get_first_node_in_group(GROUP):
		return
	var hud := GameHUD.new()
	hud.name = "GameHUD"
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(hud)


func _ready() -> void:
	add_to_group(GROUP)
	layer = 10
	_build()
	add_child(PauseMenu.new())
	_find_references()
	_show_level_banner()


func _process(delta: float) -> void:
	_search_timer -= delta
	if _search_timer <= 0.0:
		_search_timer = 0.5
		_find_references()
	_update_health()
	_update_disguise()
	_update_alert()
	_update_objective()
	_update_aim()


# --- Datos del juego -----------------------------------------------------------

func _find_references() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
		if _player:
			_possession = PossessionComponent.of(_player)
			_player_health = _player.get_node_or_null("HealthComponent") as HealthComponent
			if _player_health and not _player_health.died.is_connected(_on_player_died):
				_player_health.died.connect(_on_player_died)
	if not is_instance_valid(_terminal) and get_tree().current_scene:
		var found := get_tree().current_scene.find_children("*", "ExitTerminal", true, false)
		_terminal = found[0] as ExitTerminal if not found.is_empty() else null


func _update_health() -> void:
	# Dentro de un huésped manda su vida: si muere, muere el jugador
	var in_host := _possession != null and is_instance_valid(_possession.current_host)
	var health := _player_health
	if in_host and is_instance_valid(_possession.host_health):
		health = _possession.host_health
	if not is_instance_valid(health) or health.max_health <= 0.0:
		return

	var ratio := clampf(health.current_health / health.max_health, 0.0, 1.0)
	_health_bar.value = ratio * 100.0
	_health_title.text = "HUÉSPED" if in_host else "VIDA"

	var color := UITheme.ACCENT if in_host else UITheme.SUCCESS
	if ratio <= 0.3:
		color = UITheme.DANGER
	UITheme.tint_bar(_health_bar, color)

	if ratio < _last_health_ratio - 0.001:
		_flash(_health_bar)
	_last_health_ratio = ratio


func _update_disguise() -> void:
	var in_host := _possession != null and is_instance_valid(_possession.current_host)
	_disguise.visible = in_host
	_overload_title.visible = in_host
	_overload_bar.visible = in_host
	if not in_host:
		return

	# Antivirus: cuenta atrás hasta que el cuerpo te expulse, y sin sobrecarga
	if _possession.host_has_antivirus():
		var left := _possession.antivirus_time_left()
		_overload_bar.value = left / maxf(_possession.antivirus_time, 0.01) * 100.0
		_overload_title.text = "ANTIVIRUS  %.1f s" % left
		# Parpadea en el último segundo y medio
		var urgent := left <= 1.5 and int(left * 8.0) % 2 == 0
		var tint := Color.WHITE if urgent else UITheme.DANGER
		_overload_title.add_theme_color_override("font_color", tint)
		UITheme.tint_bar(_overload_bar, tint)
		return

	# Sobrecarga: se llena mientras llevas el cuerpo; llena, se puede detonar
	var charge := _possession.overload_ratio()
	_overload_bar.value = charge * 100.0
	var charged := charge >= 1.0
	_overload_title.text = "SOBRECARGA LISTA  [Q]" if charged else "SOBRECARGA"
	_overload_title.add_theme_color_override("font_color", UITheme.WARNING if charged else UITheme.TEXT_DIM)
	UITheme.tint_bar(_overload_bar, UITheme.WARNING if charged else UITheme.TEXT_DIM)
	# Papel del huésped (lo define su PossessedState) y si te han descubierto
	var state := _possession.current_host.get_node_or_null("StateMachine/PossessedState")
	var role := String(state.get("role")) if state and state.get("role") != null else "HUÉSPED"
	if _possession.is_disguised():
		_disguise.text = "%s · OCULTO" % role
		_disguise.add_theme_color_override("font_color", UITheme.ACCENT)
	else:
		_disguise.text = "%s · DESCUBIERTO" % role
		_disguise.add_theme_color_override("font_color", UITheme.DANGER)


func _update_alert() -> void:
	var director := get_tree().get_first_node_in_group(AlertDirector.GROUP) as AlertDirector
	var text := "CALMA"
	var color := UITheme.TEXT_DIM
	if director and director.mode == AlertDirector.Mode.COMBAT:
		text = "ALARMA"
		color = UITheme.DANGER
	elif director and director.alarm_raised:
		text = "EN GUARDIA"
		color = UITheme.WARNING
	_alert.text = text
	_alert.add_theme_color_override("font_color", color)


func _update_objective() -> void:
	if not is_instance_valid(_terminal):
		_objective.text = ""
		return
	_objective.text = _terminal.objective_text()
	_objective.add_theme_color_override("font_color", UITheme.SUCCESS if _terminal.is_unlocked else UITheme.TEXT)


func _update_aim() -> void:
	var aiming := _possession != null and _possession.is_aiming
	_aim_bar.visible = aiming
	if aiming:
		_aim_bar.value = _possession.aim_remaining_ratio() * 100.0


func _on_player_died() -> void:
	_death.visible = true
	_death.modulate.a = 0.0
	create_tween().tween_property(_death, "modulate:a", 1.0, 0.5)


func _show_level_banner() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path.is_empty():
		_banner.visible = false
		return
	var title := LevelSequence.title_of(scene.scene_file_path).to_upper()
	var sequence := LevelSequence.load_default()
	var index := sequence.index_of(scene.scene_file_path) if sequence else -1
	_banner.text = "NIVEL %d · %s" % [index + 1, title] if index >= 0 else title

	_banner.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_interval(0.6)
	tween.tween_property(_banner, "modulate:a", 1.0, 0.4)
	tween.tween_interval(2.0)
	tween.tween_property(_banner, "modulate:a", 0.0, 0.8)


func _flash(item: CanvasItem) -> void:
	item.modulate = Color(2.0, 2.0, 2.0)
	create_tween().tween_property(item, "modulate", Color.WHITE, 0.25)


# --- Construcción --------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.theme = UITheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	root.add_child(margin)

	# Arriba a la izquierda: vida y disfraz
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 3)
	margin.add_child(left)
	_health_title = UITheme.label("VIDA", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	left.add_child(_health_title)
	_health_bar = _make_bar(BAR_SIZE)
	left.add_child(_health_bar)
	_disguise = UITheme.label("OCULTO", UITheme.SIZE_SMALL, UITheme.ACCENT)
	left.add_child(_disguise)
	_overload_title = UITheme.label("SOBRECARGA", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	left.add_child(_overload_title)
	_overload_bar = _make_bar(Vector2(BAR_SIZE.x, 6.0))
	_overload_bar.value = 0.0
	left.add_child(_overload_bar)

	# Arriba en el centro: estado de alerta
	_alert = UITheme.label("CALMA", UITheme.SIZE_NORMAL, UITheme.TEXT_DIM)
	_alert.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_alert.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin.add_child(_alert)

	# Arriba a la derecha: objetivo
	_objective = UITheme.label("", UITheme.SIZE_NORMAL)
	_objective.size_flags_horizontal = Control.SIZE_SHRINK_END
	_objective.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin.add_child(_objective)

	# Abajo en el centro: tiempo de apuntado
	_aim_bar = _make_bar(Vector2(180.0, 6.0))
	_aim_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_aim_bar.size_flags_vertical = Control.SIZE_SHRINK_END
	_aim_bar.visible = false
	margin.add_child(_aim_bar)

	# Rótulo del nivel
	_banner = UITheme.label("", UITheme.SIZE_LARGE, UITheme.ACCENT)
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.position.y = 110.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_banner)

	# Pantalla de muerte
	_death = ColorRect.new()
	(_death as ColorRect).color = Color(0.25, 0.0, 0.02, 0.55)
	_death.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death.visible = false
	root.add_child(_death)
	var lost := UITheme.label("CONEXIÓN PERDIDA", UITheme.SIZE_LARGE, UITheme.DANGER)
	lost.set_anchors_preset(Control.PRESET_FULL_RECT)
	lost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_death.add_child(lost)


func _make_bar(bar_size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = bar_size
	bar.show_percentage = false
	bar.max_value = 100.0
	bar.value = 100.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar
