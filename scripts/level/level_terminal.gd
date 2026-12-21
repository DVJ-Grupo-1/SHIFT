class_name LevelTerminal
extends ExitTerminal
## Terminal del lobby: lleva a un nivel de la secuencia. Si ese nivel está
## desbloqueado se enciende y el jugador la posee con el salto de posesión; si
## no, está apagada y lo rechaza.
##
## Poseerla no arranca el nivel: el virus se queda dentro (remolino azul) hasta
## que se confirma con [constant ENTER_ACTION]. Moverse lo saca otra vez, como
## de la terminal de pared del principio, y el salto de posesión también: sale
## apuntando y salta al soltar. Al volver de un nivel al lobby se
## aparece ya dentro de la terminal de ese nivel ([method claim]).
##
## Muestra encima el número del nivel: verde si se puede entrar, rojo si no.

const GROUP := &"level_terminals"
const ENTER_ACTION := &"atacar"
## Moverse con cualquiera de estas saca al virus de la terminal.
const LEAVE_ACTIONS: Array[StringName] = [&"izquierda", &"derecha", &"arriba", &"abajo", &"saltar"]
## El salto de posesión también saca de la terminal, ya apuntando.
const DASH_ACTION := &"poseer"
const REDOCK_BLOCK := 0.5
## Medio ancho de la terminal: la marca se escribe a partir de ahí.
const WIDTH_HALF := 12.0
## Contorno de las terminales de niveles ya superados (el dorado del récord).
const BEATEN_COLOR := Color(1.0, 0.82, 0.3)
const OPTIONAL_COLOR := Color(0.45, 0.8, 1.0)
const DOCK_COLOR := Color(0.35, 0.75, 1.0)

## Posición del nivel en levels/secuencia_niveles.tres (0 = el primero).
@export var level_index: int = 0
## El récord del nivel se escribe a la izquierda de la terminal en vez de a la
## derecha (para las que tienen una pared u otra pieza pegada a ese lado).
@export var record_on_left: bool = false
## Segundos que hay que mantener el movimiento para salir (evita salidas por un roce).
@export var leave_hold: float = 0.12
## Segundos tras entrar en los que no cuenta ni el clic ni el movimiento.
@export var settle_time: float = 0.2

## Nivel del que se vuelve al lobby: su terminal recibe al jugador ya dentro.
static var arriving_from: String = ""

var _docked: Node2D
var _dock_time: float = 0.0
var _leave_held: float = 0.0
## Tras salir con el salto, un momento sin volver a entrar: el salto arranca
## desde dentro de la terminal y la tocaría al instante.
var _redock_in: float = 0.0
var _dock_swirl: CPUParticles2D
var _dock_sparks: CPUParticles2D
var _prompt: EnterPrompt
## Tu mejor marca del nivel, al lado de la terminal (oculta si aún no hay).
var _best: BestTime


func _ready() -> void:
	super._ready()
	add_to_group(GROUP)


## Si se vuelve de un nivel, mete a [param player] en la terminal de ese nivel.
## Devuelve false si no toca (arranque normal: terminal de pared).
static func claim(player: Node2D) -> bool:
	var from := arriving_from
	arriving_from = ""
	if from.is_empty() or not is_instance_valid(player) or not player.is_inside_tree():
		return false
	for node in player.get_tree().get_nodes_in_group(GROUP):
		var terminal := node as LevelTerminal
		if terminal and terminal.level_path() == from and terminal.is_available():
			terminal._dock(player, true)
			return true
	return false


func is_docked() -> bool:
	return is_instance_valid(_docked)


## Poseerla no entra al nivel: deja al virus dentro, a la espera de confirmar.
func try_enter(player: Node2D) -> bool:
	if is_completed or is_docked() or _redock_in > 0.0:
		return false
	if not is_unlocked:
		return super.try_enter(player)
	_dock(player, false)
	return true


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	_redock_in = maxf(_redock_in - delta, 0.0)
	if not is_docked() or is_completed:
		return
	_docked.global_position = _dock_point()
	_dock_time += delta
	if _dock_time < settle_time:
		return
	if Input.is_action_just_pressed(ENTER_ACTION):
		var player := _docked
		_undock_effects()
		_docked = null
		_complete(player)
		return
	if Input.is_action_just_pressed(DASH_ACTION):
		_release_aiming()
		return
	var moving := false
	for action in LEAVE_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			moving = true
	_leave_held = _leave_held + delta if moving else 0.0
	if _leave_held >= leave_hold:
		_release()


## Dónde queda el jugador mientras está dentro: de pie delante de la terminal.
func _dock_point() -> Vector2:
	return global_position + Vector2(0.0, -8.0)


func _dock(player: Node2D, arriving: bool) -> void:
	_docked = player
	_dock_time = 0.0
	_leave_held = 0.0
	# Corta el salto de posesión y deja al virus quieto y escondido dentro
	var fsm := player.get_node_or_null("StateMachine") as StateMachine
	if fsm and fsm.current_state and fsm.current_state.name != &"PlayerControlState" and fsm.has_state("PlayerControlState"):
		fsm.transition_to("PlayerControlState")
	if player is CharacterBody2D:
		(player as CharacterBody2D).velocity = Vector2.ZERO
	player.global_position = _dock_point()
	player.visible = false
	player.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)

	(_outline.material as ShaderMaterial).set_shader_parameter("outline_color", DOCK_COLOR)
	_dock_swirl = ParticleFX.emitter(ParticleFX.Kind.PORTAL, DOCK_COLOR)
	_dock_swirl.emission_sphere_radius = 20.0
	_dock_swirl.local_coords = true
	_dock_swirl.position = Vector2(0.0, -HEIGHT * 0.6)
	add_child(_dock_swirl)
	_dock_sparks = ParticleFX.emitter(ParticleFX.Kind.SPARKS, DOCK_COLOR)
	_dock_sparks.amount = 5
	_dock_sparks.position = Vector2(0.0, -HEIGHT * 0.75)
	add_child(_dock_sparks)
	if _swirl:
		_swirl.emitting = false
	if _light:
		_light.color = DOCK_COLOR
	_prompt = EnterPrompt.new()
	_prompt.position = Vector2(0.0, -HEIGHT - 20.0)
	add_child(_prompt)
	if not arriving:
		ParticleFX.burst(self, ParticleFX.Kind.POSSESS, _sprite.global_position, Vector2.ZERO, DOCK_COLOR)
		Sfx.play(self, Sfx.Id.POSSESS, _sprite.global_position)
		GlowLight.flash(self, _sprite.global_position, DOCK_COLOR, 120.0, 0.35)


## Quita el remolino azul y devuelve a la terminal su aspecto de siempre.
func _undock_effects() -> void:
	ParticleFX.fade_out(_dock_swirl)
	ParticleFX.fade_out(_dock_sparks)
	_dock_swirl = null
	_dock_sparks = null
	if is_instance_valid(_prompt):
		_prompt.queue_free()
	_prompt = null
	(_outline.material as ShaderMaterial).set_shader_parameter("outline_color", _outline_color())
	if _swirl:
		_swirl.emitting = true
	if _light:
		_light.color = READY_COLOR


## Sale con el salto de posesión: aparece delante de la terminal ya apuntando
## (con el salto listo) y salta al soltar la tecla, como en cualquier otro sitio.
func _release_aiming() -> void:
	var player := _docked
	_release()
	_redock_in = REDOCK_BLOCK
	var possession := PossessionComponent.of(player)
	if possession:
		possession.recharge_dash()
		possession.begin_aim()


## El virus sale de la terminal de un brinco, como de la de pared al empezar.
func _release() -> void:
	var player := _docked
	_docked = null
	_undock_effects()
	if not is_instance_valid(player):
		return
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.visible = true
	var screen := _sprite.global_position
	ParticleFX.burst(self, ParticleFX.Kind.EJECT, screen, Vector2.DOWN, DOCK_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, screen, Vector2.ZERO, DOCK_COLOR)
	Sfx.play(self, Sfx.Id.SPAWN, screen)
	GlowLight.flash(self, screen, DOCK_COLOR, 90.0, 0.35)
	if player is Prota and (player as Prota).swarm:
		(player as Prota).emerge_from(screen)


## Escena a la que lleva, o "" si la secuencia no tiene tantos niveles.
func level_path() -> String:
	var sequence := LevelSequence.load_default()
	if sequence == null or level_index < 0 or level_index >= sequence.levels.size():
		return ""
	return LevelSequence.normalize(sequence.levels[level_index])


## ¿Se ha ganado ya este nivel? (Ganarlo desbloquea el siguiente.)
func is_beaten() -> bool:
	return not level_path().is_empty() and GameProgress.is_beaten(level_index)


## ¿Es un nivel que se puede saltar? Su número va en azul en vez de verde.
func is_optional() -> bool:
	var sequence := LevelSequence.load_default()
	return sequence != null and sequence.is_optional(level_index)


## Color del contorno en reposo: dorado si el nivel ya está superado.
func _outline_color() -> Color:
	return BEATEN_COLOR if is_beaten() else (OPTIONAL_COLOR if is_optional() else READY_COLOR)


func is_available() -> bool:
	return not level_path().is_empty() and GameProgress.is_unlocked(level_index)


func remaining() -> int:
	return 0 if is_available() else 1


## Color del rótulo del HUD: el mismo que el número y el borde de la terminal.
func objective_color() -> Color:
	return LOCKED_COLOR if not is_unlocked else _outline_color()


func objective_text() -> String:
	var path := level_path()
	if path.is_empty():
		return "NIVEL %d · PRÓXIMAMENTE" % (level_index + 1)
	if not is_available():
		return "NIVEL %d · BLOQUEADO" % (level_index + 1)
	# Cómo entrar lo dicen el aviso sobre la terminal y el icono del HUD
	var text := "NIVEL %d · %s" % [level_index + 1, LevelSequence.title_of(path).to_upper()]
	if is_optional():
		text += " · OPCIONAL"
	var best := GameProgress.best_time(path)
	return text + " · " + LevelFlow.format_time(best) if best > 0.0 else text


func _refresh() -> void:
	if is_available() and not is_unlocked:
		_set_unlocked(true, true)
	# El contador de la terminal hace aquí de rótulo con el número del nivel
	_counter.text = str(level_index + 1)
	_counter.color = LOCKED_COLOR if not is_unlocked else _outline_color()
	_counter.visible = true
	if not is_docked():
		(_outline.material as ShaderMaterial).set_shader_parameter("outline_color", _outline_color())
	if _best == null:
		_best = BestTime.new()
		_best.on_left = record_on_left
		_best.position = Vector2(roundf(-WIDTH_HALF if record_on_left else WIDTH_HALF), roundf(-HEIGHT * 0.5))
		add_child(_best)
	var best := GameProgress.best_time(level_path()) if is_unlocked else 0.0
	_best.text = LevelFlow.format_time(best) if best > 0.0 else ""
	_best.visible = best > 0.0


## En vez de la pantalla de victoria, la transferencia al nivel elegido.
func _finish() -> void:
	await get_tree().create_timer(exit_delay).timeout
	if is_inside_tree():
		LevelTransition.go(self, level_path(), _sprite.global_position, READY_COLOR)


## Aviso que flota sobre la terminal mientras el virus está dentro: un ratón con
## el botón izquierdo parpadeando y «ENTRAR».
class EnterPrompt extends Node2D:
	const TEXT := "ENTRAR"

	var _time: float = 0.0
	var _base_y: float = 0.0

	func _ready() -> void:
		z_index = ParticleFX.Z_INDEX
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_base_y = position.y

	func _process(delta: float) -> void:
		_time += delta
		position.y = _base_y + roundf(sin(_time * 3.0) * 1.5)
		queue_redraw()

	func _draw() -> void:
		var font := PixelFont.get_font()
		# Con el clic izquierdo, el dibujo del ratón; reasignado, el nombre de la tecla
		var with_mouse := KeyBindings.is_left_click(LevelTerminal.ENTER_ACTION)
		var key := "" if with_mouse else KeyBindings.label(LevelTerminal.ENTER_ACTION)
		var lead := 7.0 if with_mouse else font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PixelFont.SIZE).x
		var text_size := font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PixelFont.SIZE)
		var width := lead + 4.0 + text_size.x
		var left := roundf(-width * 0.5)
		draw_rect(Rect2(left - 3.0, -8.0, width + 6.0, 16.0), Color(0.0, 0.02, 0.06, 0.8))
		draw_rect(Rect2(left - 3.0, -8.0, width + 6.0, 16.0), Color(LevelTerminal.DOCK_COLOR, 0.7), false, 1.0)
		if with_mouse:
			AbilityIcon.draw_mouse(self, Vector2(left + 3.5, 0.0), 1.0, Color.WHITE, LevelTerminal.DOCK_COLOR)
		else:
			draw_string(font, Vector2(left, 4.0), key, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PixelFont.SIZE, LevelTerminal.DOCK_COLOR)
		draw_string(font, Vector2(left + lead + 4.0, 4.0), TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PixelFont.SIZE, Color.WHITE)


## Tu mejor marca del nivel, en dorado, a la derecha de la terminal.
class BestTime extends Node2D:
	## El texto acaba en el origen en vez de empezar en él.
	var on_left: bool = false
	var text: String = "":
		set(value):
			text = value
			queue_redraw()

	func _ready() -> void:
		z_index = ParticleFX.Z_INDEX
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# Sin luces: la luz verde de la terminal lo teñiría y dejaría de ser dorado
		var unlit := CanvasItemMaterial.new()
		unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = unlit

	func _draw() -> void:
		if text.is_empty():
			return
		var font := PixelFont.get_font()
		var origin := Vector2(0.0, 3.0)
		if on_left:
			origin.x = -font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PixelFont.SIZE).x
		# Borde oscuro para que se lea sobre cualquier fondo
		for offset: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			draw_string(font, origin + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PixelFont.SIZE, Color(0.0, 0.02, 0.06, 0.9))
		draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PixelFont.SIZE, LevelFlow.TIME_RECORD)
