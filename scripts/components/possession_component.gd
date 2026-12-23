class_name PossessionComponent
extends Area2D

## [param enemy] es el cuerpo poseído: un enemigo o un enchufe (PowerSocket).
signal possessed_enemy(enemy: Node2D)
signal host_died
## Un enemigo protegido por antivirus ha rechazado el salto de posesión.
signal rejected(enemy: CharacterBody2D)

## Tiempo de posesión de un huésped cuyo PossessedState no lo indica.
const DEFAULT_POSSESSION_TIME := 6.0
## Grupo para futuras entidades/enemigos no activos que ocultan al jugador.
const INACTIVE_GROUP := &"inactive_host"

@export var team_comp: TeamComponent
@export var eject_ignore_time: float = 0.15
@export_group("Aim")
## Velocidad del juego mientras se apunta el salto de posesión (1 = normal).
@export_range(0.05, 1.0) var aim_time_scale: float = 0.2
## Segundos reales que se puede mantener el apuntado; al agotarse salta solo.
@export var aim_max_time: float = 1.0
## Longitud de la línea de apuntado, en píxeles.
@export var aim_line_length: float = 110.0

@export_group("Heal")
## Vida que recupera el jugador la primera vez que posee cada enemigo. Volver a
## poseer al mismo ya no cura.
@export var heal_on_possess: float = 20.0
## Extra por encadenar: poseer otro cuerpo antes de [member chain_window] segundos tras salir del anterior.
@export var chain_bonus: float = 15.0
@export var chain_window: float = 2.5

@export_group("Dash")
## Segundos que tarda en volver a estar disponible el salto de posesión después de usarlo.
@export var dash_cooldown: float = 2.0
## Fracción de ese enfriamiento cuando el salto acierta y posee a un enemigo
## (fallar el salto cuesta el enfriamiento entero).
@export_range(0.0, 1.0) var hit_cooldown_ratio: float = 0.5

@export_group("")
## Segundos que el huésped queda aturdido (reiniciándose) después de expulsar al jugador.
@export var reboot_time: float = 0.8

var is_seeking_host: bool = false
## Cuerpo en el que va metido el jugador: un enemigo o un enchufe (PowerSocket).
var current_host: Node2D = null
var host_health: HealthComponent = null
## El disfraz se ha roto: los enemigos reconocen al huésped como el jugador.
## Se rompe al atacar o poseer a la vista de un enemigo, o al dañar a uno;
## se recupera al cambiar de huésped o cuando el nivel vuelve a la calma.
var cover_blown: bool = false
## Apuntando el salto de posesión a cámara lenta (tecla mantenida).
var is_aiming: bool = false

## En pleno salto de posesión (lo marca PossessDashState; lo lee el HUD).
var is_dashing: bool = false
## El salto está anulado: el jugador cae tras ser expulsado de un huésped (EjectedState).
var dash_locked: bool = false

var _aim_started_msec: int = 0
## Segundos que lleva dentro del huésped actual y los que aguanta ese cuerpo.
var _possession_time: float = 0.0
var _host_time_limit: float = DEFAULT_POSSESSION_TIME
## Segundos desde que salió del último huésped (para la cadena).
var _time_since_eject: float = 999.0
## Enemigos (por id de instancia) que ya han curado al jugador en este nivel.
var _healed_by: Dictionary = {}
## Segundos que faltan para poder volver a usar el salto de posesión.
var _dash_ready_in: float = 0.0
var _aim_line: AimLine

var _ignored_host: Node2D = null
var _ignore_timer: float = 0.0
## Enchufe del que acaba de salir: el salto de salida lo ignora hasta que acaba.
var _exited_socket: PowerSocket = null
## Último enemigo poseído (id de instancia): no se le puede volver a poseer
## hasta haber poseído a otro.
var _last_host_id: int = 0
## Enemigos vivos en el fotograma anterior (para notar cuándo cae el último).
var _alive_before: int = 0

## Remate del último enemigo: cuánto se frena el tiempo y durante cuánto (real).
const FINISHER_SLOW := 0.15
const FINISHER_TIME := 0.35
const FINISHER_GLOW := Color(1.0, 0.8, 0.25)

## Componente de posesión del jugador de la escena (o null si no hay jugador).
static func find(context: Node) -> PossessionComponent:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	return of(context.get_tree().get_first_node_in_group("player"))


## Componente de posesión de [param target], si lo tiene.
static func of(target: Node) -> PossessionComponent:
	if not is_instance_valid(target):
		return null
	for child in target.get_children():
		if child is PossessionComponent:
			return child
	return null


func _ready() -> void:
	area_entered.connect(_on_area_entered)


## El jugador va dentro de un huésped y nadie lo ha descubierto: pasa por un robot más.
func is_disguised() -> bool:
	return is_instance_valid(current_host) and not cover_blown


## ¿Es [param host] una entidad no activa (PowerSocket o un futuro enemigo inactivo)?
static func is_inactive_host(host: Node) -> bool:
	if not is_instance_valid(host):
		return false
	if host is PowerSocket or host.is_in_group(INACTIVE_GROUP):
		return true
	return host.get(&"is_inactive") == true


## El jugador está controlando actualmente una entidad no activa (p. ej. PowerSocket).
func is_in_inactive_host() -> bool:
	return is_inactive_host(current_host)


func blow_cover() -> void:
	cover_blown = true


func restore_cover() -> void:
	cover_blown = false


## Llamar cuando el huésped hace algo sospechoso (atacar): los enemigos que lo
## estén viendo descubren al jugador y dan la alarma.
func expose_to_witnesses() -> void:
	if not is_instance_valid(current_host):
		return
	for vision in _witnesses():
		cover_blown = true
		vision.alert()


## Enemigos que ahora mismo tienen a la vista al jugador (o a su huésped), disfrazado o no.
func _witnesses() -> Array[VisionNode]:
	var result: Array[VisionNode] = []
	var player := get_parent() as Node2D
	for node in get_tree().get_nodes_in_group(VisionNode.GROUP):
		var vision := node as VisionNode
		if vision and vision.get_parent() != current_host and vision.witnesses(player):
			result.append(vision)
	return result

# --- Apuntado a cámara lenta ---------------------------------------------------

## Empieza a apuntar: el juego se ralentiza hasta que se suelte la tecla o se agote el tiempo.
## Zumbido del tiempo ralentizado mientras se apunta.
var _aim_sound: Node


func begin_aim() -> void:
	if is_aiming or not can_dash():
		return
	is_aiming = true
	_aim_started_msec = Time.get_ticks_msec()
	_aim_sound = Sfx.loop(self, Sfx.Id.SLOW_TIME)
	Engine.time_scale = aim_time_scale
	if _aim_line == null:
		_aim_line = _create_aim_line()
	_aim_line.visible = true
	_update_aim_line()
	# Azul: se le puede poseer. Rojo: no (el último que llevaste, o con antivirus).
	PossessionOutline.show_all(self)


## Llamar cada frame mientras se apunta. Devuelve true cuando toca saltar:
## porque se ha soltado la tecla o porque se ha agotado el tiempo.
func should_release_aim() -> bool:
	if not is_aiming:
		return false
	return not Input.is_action_pressed("poseer") or _aim_elapsed() >= _aim_limit()


## Deja de apuntar y devuelve el juego a su velocidad normal.
func end_aim() -> void:
	Sfx.stop(_aim_sound, 0.25)
	if not is_aiming:
		return
	is_aiming = false
	Engine.time_scale = 1.0
	if _aim_line:
		_aim_line.visible = false
	PossessionOutline.clear_all(self)


## Fracción (1 → 0) del tiempo de apuntado que queda antes de que salte solo.
func aim_remaining_ratio() -> float:
	if not is_aiming:
		return 0.0
	return 1.0 - clampf(_aim_elapsed() / maxf(_aim_limit(), 0.01), 0.0, 1.0)


## Segundos reales de apuntado, con el ajuste de accesibilidad (INF = sin límite).
func _aim_limit() -> float:
	return aim_max_time * GameSettings.aim_time_factor()


func _aim_elapsed() -> float:
	# Reloj real: el tiempo de juego va ralentizado mientras se apunta
	return (Time.get_ticks_msec() - _aim_started_msec) / 1000.0


func _process(_delta: float) -> void:
	if not is_aiming:
		return
	# Se reafirma cada frame por si otro efecto (la micro-pausa de alarma) lo cambia
	Engine.time_scale = aim_time_scale
	_update_aim_line()


func _exit_tree() -> void:
	Sfx.stop(_aim_sound, 0.25)
	# time_scale es global: que no sobreviva al jugador (muerte, cambio de nivel)
	if is_aiming:
		Engine.time_scale = 1.0
		PossessionOutline.clear_all(self)
	if is_instance_valid(_aim_line):
		_aim_line.queue_free()


## Línea de puntería en pixel art: una fila de píxeles del mundo, sin suavizar,
## que se desvanece hacia la punta.
class AimLine extends Node2D:
	var points := PackedVector2Array():
		set(value):
			points = value
			queue_redraw()

	func _draw() -> void:
		if points.size() < 2:
			return
		var from := points[0]
		var span := points[1] - from
		# Un píxel por paso a lo largo del eje dominante: sin huecos ni dobles
		var steps := int(maxf(absf(span.x), absf(span.y)))
		if steps <= 0:
			return
		for i in steps + 1:
			var t := float(i) / steps
			var pixel := (from + span * t).floor()
			draw_rect(Rect2(pixel, Vector2.ONE), Color(ParticleFX.PLAYER_COLOR, 1.0 - t))


func _create_aim_line() -> AimLine:
	var line := AimLine.new()
	line.top_level = true
	line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	line.z_index = ParticleFX.Z_INDEX
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	line.material = unshaded
	# Cuelga del mundo, no del jugador: dentro de un huésped el jugador está
	# oculto y una línea hija suya tampoco se vería
	ParticleFX.world_host(self).add_child(line)
	return line


func _update_aim_line() -> void:
	# La línea nace en el centro del ojo del virus o, dentro de un huésped, del
	# punto por el que saldrá de él
	var prota := get_parent() as Prota
	var origin := prota.aim_origin() if prota else global_position
	if is_instance_valid(current_host):
		var eject_marker := current_host.get_node_or_null("EjectPoint") as Marker2D
		origin = eject_marker.global_position if eject_marker else current_host.global_position
	var direction := (get_global_mouse_position() - origin).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.UP
	# La línea se acorta según se agota el tiempo de apuntado
	var remaining := 1.0 - clampf(_aim_elapsed() / maxf(aim_max_time, 0.01), 0.0, 1.0)
	var length := aim_line_length * (0.35 + 0.65 * remaining)
	_aim_line.points = PackedVector2Array([origin, origin + direction * length])


# --- Enfriamiento del salto -----------------------------------------------------

## ¿Se puede usar ahora el salto de posesión?
func can_dash() -> bool:
	return not dash_locked and _dash_ready_in <= 0.0


## Llamar al usar el salto: empieza a contar el enfriamiento.
func start_dash_cooldown() -> void:
	_dash_ready_in = dash_cooldown


## Deja el salto listo ya (al caer el último enemigo).
func recharge_dash() -> void:
	_dash_ready_in = 0.0


## Recarga del salto, de 0 (recién usado) a 1 (listo).
func dash_ready_ratio() -> float:
	if dash_cooldown <= 0.0:
		return 1.0
	return 1.0 - clampf(_dash_ready_in / dash_cooldown, 0.0, 1.0)


# --- Tiempo de posesión ----------------------------------------------------------

## Segundos que quedan antes de que el huésped expulse al jugador (0 si no lleva ninguno).
func possession_time_left() -> float:
	if not is_instance_valid(current_host):
		return 0.0
	if has_time_limit():
		return maxf(_host_time_limit - _possession_time, 0.0)
	return INF


## ¿El huésped actual tiene tiempo límite? Un enchufe con `stay_time` 0 no lo tiene.
func has_time_limit() -> bool:
	return _host_time_limit > 0.0


## Tiempo de posesión que queda, de 1 (recién poseído) a 0 (expulsión).
func possession_ratio() -> float:
	if not has_time_limit():
		return 1.0
	return possession_time_left() / maxf(_host_time_limit, 0.01)


## El cuerpo actual ya no aguanta más: toca salir a la fuerza.
func possession_expired() -> bool:
	return is_instance_valid(current_host) and has_time_limit() and _possession_time >= _host_time_limit


## Segundos que aguanta [param enemy] poseído; lo define el `possession_time` de su PossessedState.
static func time_limit_of(enemy: Node) -> float:
	var state := enemy.get_node_or_null("StateMachine/PossessedState") if is_instance_valid(enemy) else null
	var seconds: Variant = state.get("possession_time") if state else null
	return float(seconds) if seconds != null and float(seconds) > 0.0 else DEFAULT_POSSESSION_TIME


# --- Antivirus -----------------------------------------------------------------

static func has_antivirus(enemy: Node) -> bool:
	return is_instance_valid(enemy) and enemy.is_in_group("antivirus")


## ¿Rechaza [param enemy] la posesión? El antivirus protege mientras quede vivo
## algún enemigo sin él; cuando solo quedan protegidos, el escudo cae y se les
## puede poseer (si no, el nivel no tendría salida).
static func is_protected(enemy: Node) -> bool:
	if not has_antivirus(enemy):
		return false
	for other in Enemies.alive(enemy):
		if not other.is_in_group("antivirus"):
			return true
	return false


## ¿Se puede poseer a [param enemy] ahora mismo? No si está muerto, si le protege
## un antivirus o si es el último cuerpo que llevó el jugador.
func can_possess(enemy: Node) -> bool:
	if not is_instance_valid(enemy) or not enemy.has_node("StateMachine") or _is_dead(enemy):
		return false
	return not is_protected(enemy) and not is_repeat(enemy)


## No se puede poseer dos veces seguidas al mismo enemigo: hay que pasar antes
## por otro. La regla se levanta cuando no queda ningún otro al que poseer (si
## no, el nivel no tendría salida).
func is_repeat(enemy: Node) -> bool:
	if not is_instance_valid(enemy) or enemy.get_instance_id() != _last_host_id:
		return false
	for other in Enemies.alive(self):
		if other != enemy and other.has_node("StateMachine") and not is_protected(other):
			return true
	return false


func _physics_process(delta: float) -> void:
	_dash_ready_in = maxf(_dash_ready_in - delta, 0.0)
	# Al caer el último enemigo, el salto se recarga al instante
	var alive := Enemies.alive(self).size()
	if last_enemy_rule():
		if alive == 0 and _alive_before > 0:
			recharge_dash()
			for outline in get_tree().get_nodes_in_group(PossessionOutline.LAST_GROUP):
				outline.queue_free()
		elif alive == 1 and _alive_before != 1:
			# Queda uno: se marca, y salir de él lo detonará
			PossessionOutline.mark_last(self)
			if _alive_before > 1:
				Sfx.play(self, Sfx.Id.UNLOCK, null, 1.3, -8.0)
	_alive_before = alive
	if is_instance_valid(current_host):
		_possession_time += delta
	else:
		_time_since_eject += delta
	if _ignore_timer > 0.0:
		_ignore_timer -= delta
		if _ignore_timer <= 0.0:
			_ignored_host = null

func start_seeking() -> void:
	is_seeking_host = true
	# Por si Prota ya estaba pegado a un enemigo justo al pulsar el botón
	for area in get_overlapping_areas():
		_on_area_entered(area)
		if not is_seeking_host:
			break

func stop_seeking() -> void:
	_exited_socket = null
	is_seeking_host = false

func _on_area_entered(area: Area2D) -> void:
	if not is_seeking_host or current_host != null:
		return
	# La terminal de salida también se "posee": si está desbloqueada, acaba el nivel
	if area is ExitTerminal:
		if area.try_enter(get_parent()):
			is_seeking_host = false
		return
	# Los nodos y los puntos de guardado también se activan con el salto
	if area is HackNode:
		if area.try_hack():
			is_seeking_host = false
		return
	if area is Checkpoint:
		area.save()
		return
	# Los enchufes también se poseen: dentro, el virus está a salvo un rato
	if area is PowerSocket:
		var socket := area as PowerSocket
		# Averiado: tocarlo lo arregla, y ya se entra en él
		if socket.is_broken():
			socket.repair()
		# El salto con el que sale de un enchufe no vuelve a meterlo en él (sigue
		# buscando huésped hasta tocar el suelo, y solía caer otra vez encima)
		if socket == _exited_socket or socket.is_rearming():
			return
		if socket.can_enter():
			_enter_socket(socket)
		elif socket != _ignored_host:
			# En espera: lo atraviesa. Sin chispazo si es del que acaba de salir.
			socket.refuse()
		return
	if not (area is HurtboxComponent):
		return

	var hurtbox := area as HurtboxComponent
	if team_comp and hurtbox.team and team_comp.is_hostile_to(hurtbox.team):
		var enemy := hurtbox.get_parent() as CharacterBody2D
		# Ignora temporalmente al enemigo del que acabas de salir
		if enemy and enemy != _ignored_host and enemy.has_node("StateMachine") and not _is_dead(enemy):
			if is_repeat(enemy):
				# Lo atraviesa sin más. El chispazo rojo solo si no es el cuerpo del
				# que acaba de salir (de ese siempre parte tocándolo).
				ParticleFX.burst(self, ParticleFX.Kind.HIT, enemy.global_position, Vector2.UP, PossessionOutline.BLOCKED_COLOR)
				Sfx.play(self, Sfx.Id.BLOCKED, enemy.global_position)
				return
			if is_protected(enemy):
				# El antivirus rechaza al jugador: chispazo y el salto rebota
				ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, enemy.global_position, Vector2.ZERO, AntivirusShield.COLOR)
				Sfx.play(self, Sfx.Id.SHOCK, enemy.global_position)
				rejected.emit(enemy)
				return
			_possess(enemy)

func _is_dead(enemy: Node) -> bool:
	var health := enemy.get_node_or_null("HealthComponent") as HealthComponent
	return health != null and health.is_dead

func _possess(enemy: CharacterBody2D) -> void:
	is_seeking_host = false
	# Si algún enemigo ve al jugador meterse en el robot, el disfraz nace roto
	cover_blown = not _witnesses().is_empty()
	current_host = enemy
	ParticleFX.burst(self, ParticleFX.Kind.POSSESS, enemy.global_position, Vector2.ZERO, ParticleFX.PLAYER_COLOR)
	Sfx.play(self, Sfx.Id.POSSESS, enemy.global_position)

	# 1. Cambiar la máquina de estados del enemigo a PossessedState
	var enemy_fsm := enemy.get_node("StateMachine") as StateMachine
	enemy_fsm.transition_to("PossessedState")

	# 2. Enlazar la vida del enemigo: si muere, Prota también muere
	host_health = enemy.get_node_or_null("HealthComponent") as HealthComponent
	if host_health and not host_health.died.is_connected(_on_host_died):
		host_health.died.connect(_on_host_died)

	_last_host_id = enemy.get_instance_id()
	# Acertar el salto cuesta menos enfriamiento que fallarlo
	_dash_ready_in = minf(_dash_ready_in, dash_cooldown * hit_cooldown_ratio)
	_possession_time = 0.0
	_host_time_limit = time_limit_of(enemy)
	_heal_on_possess(enemy)
	if not is_inactive_host(enemy):
		var director := AlertDirector.get_instance(self)
		if director:
			director.notify_possession()
	possessed_enemy.emit(enemy)

## Se mete en [param socket]: cuenta como huésped (te oculta y tiene tiempo
## límite), pero no es un enemigo: ni cura ni cuenta para la regla de no repetir.
func _enter_socket(socket: PowerSocket) -> void:
	is_seeking_host = false
	cover_blown = false
	current_host = socket
	host_health = null
	_dash_ready_in = minf(_dash_ready_in, dash_cooldown * hit_cooldown_ratio)
	_possession_time = 0.0
	_host_time_limit = socket.stay_time
	socket.occupy(self)
	ParticleFX.burst(self, ParticleFX.Kind.POSSESS, socket.global_position, Vector2.ZERO, ParticleFX.PLAYER_COLOR)
	Sfx.play(self, Sfx.Id.POSSESS, socket.global_position)
	possessed_enemy.emit(socket)


## El virus pasa por el cable de un enchufe a otro sin salir. El tiempo que le
## queda no se renueva: es el mismo enlace.
func move_to_socket(socket: PowerSocket) -> void:
	current_host = socket


func eject_from_host() -> Vector2:
	var eject_pos := global_position
	# Si era el último enemigo que quedaba, no sobrevive a la salida del jugador
	var doomed: HealthComponent = null
	if is_instance_valid(current_host):
		if finisher_ready():
			doomed = host_health
		var eject_marker := current_host.get_node_or_null("EjectPoint") as Marker2D
		if eject_marker:
			eject_pos = eject_marker.global_position
		else:
			eject_pos = current_host.global_position

		_ignored_host = current_host
		_ignore_timer = eject_ignore_time
		if current_host is PowerSocket:
			eject_pos = (current_host as PowerSocket).exit_position()
			_exited_socket = current_host as PowerSocket
			(current_host as PowerSocket).release()

		# El huésped vuelve a vigilar, pero aturdido un momento: salir de él no te delata al instante
		var enemy_fsm := current_host.get_node_or_null("StateMachine") as StateMachine
		if enemy_fsm:
			enemy_fsm.transition_to("IdleState", {"stunned": reboot_time})

	if is_instance_valid(host_health) and host_health.died.is_connected(_on_host_died):
		host_health.died.disconnect(_on_host_died)

	current_host = null
	host_health = null
	cover_blown = false
	_time_since_eject = 0.0
	ParticleFX.burst(self, ParticleFX.Kind.EJECT, eject_pos, Vector2.ZERO, ParticleFX.PLAYER_COLOR)
	Sfx.play(self, Sfx.Id.EJECT, eject_pos)
	# Ya desligado del jugador: su muerte no le arrastra
	if is_instance_valid(doomed) and not doomed.is_dead:
		_finisher(doomed, eject_pos)
	return eject_pos


## ¿Vale aquí la regla del último enemigo? En el menú principal no: su prota
## va suelto (standalone) y los drones siguen llegando.
func last_enemy_rule() -> bool:
	return not bool(get_parent().get("standalone"))


## ¿Va el virus dentro del último enemigo vivo? Entonces salir lo detona.
func finisher_ready() -> bool:
	if not last_enemy_rule() or not is_instance_valid(current_host) or current_host is PowerSocket:
		return false
	var alive := Enemies.alive(self)
	return alive.size() == 1 and alive[0] == current_host


## Remate: el último enemigo no sobrevive a la salida del virus. Un instante de
## cámara lenta, sobrecarga y explosión grande.
func _finisher(victim: HealthComponent, at: Vector2) -> void:
	var body := victim.get_parent() as Node2D
	var team := ParticleFX.team_color(body.get_node_or_null("TeamComponent") as TeamComponent) if body else FINISHER_GLOW
	ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, at, Vector2.ZERO, FINISHER_GLOW)
	ParticleFX.burst(self, ParticleFX.Kind.EXPLOSION, at, Vector2.UP, ParticleFX.PLAYER_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.EXPLOSION, at, Vector2.DOWN, team)
	GlowLight.flash(self, at, FINISHER_GLOW, 200.0, 0.5)
	Sfx.play(self, Sfx.Id.DISCHARGE, at)
	AlertDirector.shake_camera(self, 10.0)
	ScreenFX.kick(self, ScreenFX.Kick.FINISHER)
	victim.take_damage(999999.0)
	if is_aiming:
		return # ya está a cámara lenta apuntando otro salto: no se pisa
	Engine.time_scale = FINISHER_SLOW
	# Temporizador en tiempo real, y que corra aunque se pause
	await get_tree().create_timer(FINISHER_TIME, true, false, true).timeout
	if not is_aiming and is_equal_approx(Engine.time_scale, FINISHER_SLOW):
		Engine.time_scale = 1.0

func _on_host_died() -> void:
	current_host = null
	host_health = null
	host_died.emit()


## Poseer a un enemigo por primera vez cura; si además se encadena con la
## posesión anterior, cura más. Repetir con el mismo enemigo no cura.
func _heal_on_possess(enemy: Node2D) -> void:
	if _healed_by.has(enemy.get_instance_id()):
		return
	_healed_by[enemy.get_instance_id()] = true
	var health := get_parent().get_node_or_null("HealthComponent") as HealthComponent
	if health == null or health.is_dead:
		return
	var amount := heal_on_possess
	if _time_since_eject <= chain_window:
		amount += chain_bonus
	var before := health.current_health
	health.heal(amount)
	var gained := roundi(health.current_health - before)
	if gained > 0:
		PixelNumber.pop(self, enemy.global_position + Vector2(0.0, -20.0), "+%d" % gained, Color(0.35, 1.0, 0.6))
