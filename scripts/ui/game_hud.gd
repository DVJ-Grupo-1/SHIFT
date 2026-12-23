class_name GameHUD
extends CanvasLayer
## Interfaz de partida: vida, objetivo, estado de alerta, disfraz, tiempo de
## posesión, icono del salto de posesión, tiempo de apuntado y nombre del nivel.
## Incluye el menú de pausa. Las pantallas de derrota y victoria son de LevelFlow.
##
## Hay uno por escena y se crea solo al aparecer el jugador ([method ensure]):
## no hay que añadirlo a mano a los niveles.

const GROUP := &"game_hud"


var _player: Node2D
var _player_health: HealthComponent
var _possession: PossessionComponent
var _terminal: ExitTerminal

var _health_title: Label
var _zone: Label
var _health_bar: SpriteBar
var _disguise: Label
var _link_title: Label
var _link_bar: SpriteBar
var _dash_icon: AbilityIcon
var _host_ability_box: Control
var _host_ability_icon: AbilityIcon
var _host_ability_label: Label
## Huésped del que se sacó la silueta del icono de habilidad.
var _host_icon_id: int = 0
var _alert: Label
var _dash_key: Label
var _keys_revision: int = -1
var _finisher_shown: bool = false
var _objective: Label
var _aim_bar: SpriteBar
var _banner: Label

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
	# El nivel arranca congelado: que lo fijo se vea bien antes del primer _process
	_update_health()
	_update_objective()
	_update_dash_icon()
	_show_level_banner()


func _process(delta: float) -> void:
	_search_timer -= delta
	if _search_timer <= 0.0:
		_search_timer = 0.25
		_find_references()
	_update_health()
	_update_disguise()
	_update_alert()
	_update_objective()
	_update_aim()
	_update_dash_icon()
	_update_host_ability()


# --- Datos del juego -----------------------------------------------------------

func _find_references() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node2D
		if _player:
			_possession = PossessionComponent.of(_player)
			_player_health = _player.get_node_or_null("HealthComponent") as HealthComponent
	if get_tree().current_scene:
		# Con varias terminales (el lobby), el objetivo habla de la más cercana al jugador
		var found := get_tree().current_scene.find_children("*", "ExitTerminal", true, false)
		var best := INF
		for node in found:
			var terminal := node as ExitTerminal
			var distance := terminal.global_position.distance_to(_player.global_position) if is_instance_valid(_player) else 0.0
			if distance < best:
				best = distance
				_terminal = terminal


func _update_health() -> void:
	# Dentro de un huésped manda su vida: si muere, muere el jugador
	var in_host := _possession != null and is_instance_valid(_possession.current_host)
	var health := _player_health
	if in_host and is_instance_valid(_possession.host_health):
		health = _possession.host_health
	if not is_instance_valid(health) or health.max_health <= 0.0:
		return
	# Con un golpe basta para morir: la barra de vida no dice nada y se oculta
	_health_bar.visible = not health.one_hit
	_health_title.visible = not health.one_hit
	if health.one_hit:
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
	_link_title.visible = in_host
	_link_bar.visible = in_host
	if not in_host:
		_finisher_shown = false
		return

	# Tiempo que aguanta el cuerpo: al agotarse te expulsa
	var left := _possession.possession_time_left()
	_link_bar.value = _possession.possession_ratio() * 100.0
	_link_title.text = ("ENLACE  %.1f s" % left) if _possession.has_time_limit() else "ENLACE  SIN LÍMITE"
	# Parpadea en el último segundo y medio
	var urgent := left <= 1.5
	var tint := UITheme.ACCENT
	if urgent:
		tint = Color.WHITE if int(left * 8.0) % 2 == 0 else UITheme.DANGER
	_link_title.add_theme_color_override("font_color", tint)
	UITheme.tint_bar(_link_bar, tint)

	# Papel del huésped (lo define su PossessedState) y si te han descubierto
	var state := _possession.current_host.get_node_or_null("StateMachine/PossessedState")
	var role := String(state.get("role")) if state and state.get("role") != null else "HUÉSPED"
	var finisher := _possession.finisher_ready()
	if finisher and not _finisher_shown:
		_flash(_disguise)
	_finisher_shown = finisher
	if finisher:
		# Último enemigo de la sala: salir de él lo detona
		_disguise.text = "SOBRECARGA LISTA · SAL PARA DETONAR"
		var lit := int(Time.get_ticks_msec() / 250) % 2 == 0
		_disguise.add_theme_color_override("font_color", PossessionOutline.FINISHER_COLOR if lit else Color.WHITE)
	elif _possession.is_disguised():
		_disguise.text = "%s · OCULTO" % role
		_disguise.add_theme_color_override("font_color", UITheme.ACCENT)
	else:
		_disguise.text = "%s · DESCUBIERTO" % role
		_disguise.add_theme_color_override("font_color", UITheme.DANGER)


func _update_alert() -> void:
	# En el lobby no hay enemigos ni alarma: el indicador sobraba
	var scene := get_tree().current_scene
	_alert.visible = scene == null or not scene.is_in_group(LevelFlow.LOBBY_GROUP)
	if not _alert.visible:
		return
	var director := get_tree().get_first_node_in_group(AlertDirector.GROUP) as AlertDirector
	var text := "CALMA"
	var color := UITheme.TEXT_DIM
	if director and director.mode == AlertDirector.Mode.COMBAT:
		text = "ALARMA"
		color = UITheme.DANGER
	elif director and director.is_visually_on_guard():
		text = "EN GUARDIA"
		color = UITheme.WARNING
	# El crono va en una segunda línea bajo el estado de alerta, si está activado
	if GameSettings.show_timer() and LevelFlow.is_timed(self):
		text += "\n" + LevelFlow.format_time(LevelFlow.elapsed(self))
	_alert.text = text
	_alert.add_theme_color_override("font_color", color)


func _update_objective() -> void:
	if not is_instance_valid(_terminal):
		_objective.text = ""
		return
	_objective.text = _terminal.objective_text()
	var color := UITheme.SUCCESS if _terminal.is_unlocked else UITheme.TEXT
	# En el lobby el rótulo va del color de la terminal a la que se refiere
	# (dorado si está superada, azul si es opcional, etc.)
	if _terminal.has_method("objective_color"):
		color = _terminal.objective_color()
	_objective.add_theme_color_override("font_color", color)


func _update_aim() -> void:
	var aiming := _possession != null and _possession.is_aiming
	_aim_bar.visible = aiming
	if aiming:
		_aim_bar.value = _possession.aim_remaining_ratio() * 100.0


func _update_dash_icon() -> void:
	# La tecla del salto, por si se ha reasignado en ajustes
	if _dash_key and _dash_key.text != KeyBindings.label(&"poseer"):
		_dash_key.text = KeyBindings.label(&"poseer")
	if _possession == null:
		_dash_icon.visible = false
		return
	_dash_icon.visible = true
	if not _dash_icon.has_silhouette():
		_dash_icon.set_source(_player_frame())
	if _possession.dash_locked:
		_dash_icon.set_state(AbilityIcon.Mode.LOCKED, 0.0)
	elif _possession.is_aiming or _possession.is_dashing:
		_dash_icon.set_state(AbilityIcon.Mode.ACTIVE, 1.0)
	elif _possession.can_dash():
		_dash_icon.set_state(AbilityIcon.Mode.READY, 1.0)
	else:
		_dash_icon.set_state(AbilityIcon.Mode.COOLDOWN, _possession.dash_ready_ratio())


## Habilidad especial del cuerpo que llevas (clic derecho): solo se ve si ese cuerpo tiene una.
func _update_host_ability() -> void:
	# Dentro de una terminal del lobby el hueco enseña cómo entrar al nivel
	var docked := _docked_terminal()
	_host_ability_icon.mouse_left = docked != null and KeyBindings.is_left_click(LevelTerminal.ENTER_ACTION)
	if docked:
		_host_ability_box.visible = true
		_host_icon_id = 0
		_host_ability_label.text = "%s · ENTRAR\nMOVERSE O %s · SALIR" % [KeyBindings.label(LevelTerminal.ENTER_ACTION), KeyBindings.label(LevelTerminal.DASH_ACTION)]
		_host_ability_icon.set_state(AbilityIcon.Mode.READY, 1.0)
		return
	var host: Node = _possession.current_host if _possession else null
	var ability := HostAbility.of(host)
	_host_ability_box.visible = ability != null
	if ability == null:
		return
	if host.get_instance_id() != _host_icon_id or _keys_revision != KeyBindings.revision:
		_keys_revision = KeyBindings.revision
		_host_icon_id = host.get_instance_id()
		_host_ability_icon.set_source(_frame_of(host))
		_host_ability_label.text = "%s · %s" % [KeyBindings.label(&"habilidad"), ability.ability_name]
	if ability.is_active():
		_host_ability_icon.set_state(AbilityIcon.Mode.ACTIVE, 1.0)
	elif ability.can_use():
		_host_ability_icon.set_state(AbilityIcon.Mode.READY, 1.0)
	else:
		_host_ability_icon.set_state(AbilityIcon.Mode.COOLDOWN, ability.ready_ratio())


## La terminal de nivel en la que está metido el virus, si hay alguna.
func _docked_terminal() -> LevelTerminal:
	for node in get_tree().get_nodes_in_group(LevelTerminal.GROUP):
		var terminal := node as LevelTerminal
		if terminal and terminal.is_docked() and not terminal.is_completed:
			return terminal
	return null


## Un fotograma del sprite del jugador, para sacar de él la silueta del icono.
func _player_frame() -> Texture2D:
	return _frame_of(_player)


func _frame_of(character: Node) -> Texture2D:
	if not is_instance_valid(character):
		return null
	for child in character.get_children():
		var sprite := child as AnimatedSprite2D
		if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation(sprite.animation):
			return sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
	return null


func _show_level_banner() -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path.is_empty():
		_banner.visible = false
		_zone.visible = false
		return
	var title := LevelSequence.title_of(scene.scene_file_path).to_upper()
	var sequence := LevelSequence.load_default()
	var index := sequence.index_of(scene.scene_file_path) if sequence else -1
	_banner.text = "NIVEL %d · %s" % [index + 1, title] if index >= 0 else title
	_zone.text = _banner.text
	_zone.visible = not _zone.text.is_empty()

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
	# Nombre de la zona, siempre a la vista (el rótulo grande solo sale al entrar)
	_zone = UITheme.label("", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	left.add_child(_zone)
	_health_title = UITheme.label("VIDA", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	left.add_child(_health_title)
	_health_bar = _make_bar(64.0)
	left.add_child(_health_bar)
	_disguise = UITheme.label("OCULTO", UITheme.SIZE_SMALL, UITheme.ACCENT)
	left.add_child(_disguise)
	_link_title = UITheme.label("ENLACE", UITheme.SIZE_SMALL, UITheme.ACCENT)
	left.add_child(_link_title)
	_link_bar = _make_bar(64.0)
	left.add_child(_link_bar)
	# Solo se ven dentro de un huésped (el nivel arranca congelado, antes del primer _process)
	for item: Control in [_disguise, _link_title, _link_bar]:
		item.visible = false

	# Abajo a la izquierda: el salto de posesión y, al lado, la habilidad del cuerpo que lleves
	var abilities := HBoxContainer.new()
	abilities.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	abilities.size_flags_vertical = Control.SIZE_SHRINK_END
	abilities.mouse_filter = Control.MOUSE_FILTER_IGNORE
	abilities.add_theme_constant_override("separation", 14)
	margin.add_child(abilities)
	var ability := VBoxContainer.new()
	ability.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability.add_theme_constant_override("separation", 2)
	abilities.add_child(ability)

	_host_ability_box = VBoxContainer.new()
	_host_ability_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_host_ability_box.add_theme_constant_override("separation", 2)
	_host_ability_box.visible = false
	abilities.add_child(_host_ability_box)
	_host_ability_icon = AbilityIcon.new()
	_host_ability_icon.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_host_ability_box.add_child(_host_ability_icon)
	_host_ability_label = UITheme.label("Q", UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	_host_ability_box.add_child(_host_ability_label)
	_dash_icon = AbilityIcon.new()
	ability.add_child(_dash_icon)
	_dash_key = UITheme.label(KeyBindings.label(&"poseer"), UITheme.SIZE_SMALL, UITheme.TEXT_DIM)
	_dash_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ability.add_child(_dash_key)

	# Arriba en el centro: estado de alerta
	_alert = UITheme.label("CALMA", UITheme.SIZE_NORMAL, UITheme.TEXT_DIM)
	_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alert.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_alert.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin.add_child(_alert)

	# Arriba a la derecha: objetivo
	_objective = UITheme.label("", UITheme.SIZE_NORMAL)
	_objective.size_flags_horizontal = Control.SIZE_SHRINK_END
	_objective.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin.add_child(_objective)

	# Abajo en el centro: tiempo de apuntado
	_aim_bar = _make_bar(90.0, false)
	_aim_bar.pixel_scale = 2.0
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



## Barra con los sprites de interfaz; [param length] en píxeles del sprite.
func _make_bar(length: float, framed: bool = true) -> SpriteBar:
	var bar := SpriteBar.new()
	bar.length = length
	bar.framed = framed
	# Barras inclinadas con degradado; si falta su hoja, vuelve a la hexagonal
	bar.slanted = true
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return bar
