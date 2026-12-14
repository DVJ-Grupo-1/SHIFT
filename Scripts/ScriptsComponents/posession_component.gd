class_name PossessionComponent
extends Area2D

signal possessed_enemy(enemy: CharacterBody2D)
signal host_died
## Un enemigo protegido por antivirus ha rechazado el salto de posesión.
signal rejected(enemy: CharacterBody2D)

## Tiempo de posesión de un huésped cuyo PossessedState no lo indica.
const DEFAULT_POSSESSION_TIME := 6.0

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

@export_group("")
## Segundos que el huésped queda aturdido (reiniciándose) después de expulsar al jugador.
@export var reboot_time: float = 0.8

var is_seeking_host: bool = false
var current_host: CharacterBody2D = null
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
var _aim_line: Line2D

var _ignored_host: Node2D = null
var _ignore_timer: float = 0.0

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
func begin_aim() -> void:
	if is_aiming or not can_dash():
		return
	is_aiming = true
	_aim_started_msec = Time.get_ticks_msec()
	Engine.time_scale = aim_time_scale
	if _aim_line == null:
		_aim_line = _create_aim_line()
	_aim_line.visible = true
	_update_aim_line()


## Llamar cada frame mientras se apunta. Devuelve true cuando toca saltar:
## porque se ha soltado la tecla o porque se ha agotado el tiempo.
func should_release_aim() -> bool:
	if not is_aiming:
		return false
	return not Input.is_action_pressed("poseer") or _aim_elapsed() >= aim_max_time


## Deja de apuntar y devuelve el juego a su velocidad normal.
func end_aim() -> void:
	if not is_aiming:
		return
	is_aiming = false
	Engine.time_scale = 1.0
	if _aim_line:
		_aim_line.visible = false


## Fracción (1 → 0) del tiempo de apuntado que queda antes de que salte solo.
func aim_remaining_ratio() -> float:
	if not is_aiming:
		return 0.0
	return 1.0 - clampf(_aim_elapsed() / maxf(aim_max_time, 0.01), 0.0, 1.0)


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
	# time_scale es global: que no sobreviva al jugador (muerte, cambio de nivel)
	if is_aiming:
		Engine.time_scale = 1.0


func _create_aim_line() -> Line2D:
	var line := Line2D.new()
	line.top_level = true
	line.width = 1.5
	line.default_color = ParticleFX.PLAYER_COLOR
	line.z_index = ParticleFX.Z_INDEX
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	line.material = unshaded
	# Se desvanece hacia la punta
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([ParticleFX.PLAYER_COLOR, Color(ParticleFX.PLAYER_COLOR, 0.0)])
	line.gradient = gradient
	add_child(line)
	return line


func _update_aim_line() -> void:
	# La línea nace en el centro del ojo del virus
	var prota := get_parent() as Prota
	var origin := prota.aim_origin() if prota else global_position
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
	return maxf(_host_time_limit - _possession_time, 0.0)


## Tiempo de posesión que queda, de 1 (recién poseído) a 0 (expulsión).
func possession_ratio() -> float:
	return possession_time_left() / maxf(_host_time_limit, 0.01)


## El cuerpo actual ya no aguanta más: toca salir a la fuerza.
func possession_expired() -> bool:
	return is_instance_valid(current_host) and _possession_time >= _host_time_limit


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


func _physics_process(delta: float) -> void:
	_dash_ready_in = maxf(_dash_ready_in - delta, 0.0)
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
	if not (area is HurtboxComponent):
		return

	var hurtbox := area as HurtboxComponent
	if team_comp and hurtbox.team and team_comp.is_hostile_to(hurtbox.team):
		var enemy := hurtbox.get_parent() as CharacterBody2D
		# Ignora temporalmente al enemigo del que acabas de salir
		if enemy and enemy != _ignored_host and enemy.has_node("StateMachine") and not _is_dead(enemy):
			if is_protected(enemy):
				# El antivirus rechaza al jugador: chispazo y el salto rebota
				ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, enemy.global_position, Vector2.ZERO, AntivirusShield.COLOR)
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

	# 1. Cambiar la máquina de estados del enemigo a PossessedState
	var enemy_fsm := enemy.get_node("StateMachine") as StateMachine
	enemy_fsm.transition_to("PossessedState")

	# 2. Enlazar la vida del enemigo: si muere, Prota también muere
	host_health = enemy.get_node_or_null("HealthComponent") as HealthComponent
	if host_health and not host_health.died.is_connected(_on_host_died):
		host_health.died.connect(_on_host_died)

	_possession_time = 0.0
	_host_time_limit = time_limit_of(enemy)
	_heal_on_possess(enemy)
	possessed_enemy.emit(enemy)

func eject_from_host() -> Vector2:
	var eject_pos := global_position
	# Si era el último enemigo que quedaba, no sobrevive a la salida del jugador
	var doomed: HealthComponent = null
	if is_instance_valid(current_host):
		var alive := Enemies.alive(self)
		if alive.size() == 1 and alive[0] == current_host:
			doomed = host_health
		var eject_marker := current_host.get_node_or_null("EjectPoint") as Marker2D
		if eject_marker:
			eject_pos = eject_marker.global_position
		else:
			eject_pos = current_host.global_position

		_ignored_host = current_host
		_ignore_timer = eject_ignore_time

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
	# Ya desligado del jugador: su muerte no le arrastra
	if is_instance_valid(doomed) and not doomed.is_dead:
		doomed.take_damage(999999.0)
	return eject_pos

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
