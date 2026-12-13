class_name PossessionComponent
extends Area2D

signal possessed_enemy(enemy: CharacterBody2D)
signal host_died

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
## Vida que recupera el jugador cada vez que posee un cuerpo.
@export var heal_on_possess: float = 20.0
## Extra por encadenar: poseer otro cuerpo antes de [member chain_window] segundos tras salir del anterior.
@export var chain_bonus: float = 15.0
@export var chain_window: float = 2.5

@export_group("Overload")
## Segundos de posesión necesarios para poder sobrecargar al huésped.
@export var overload_charge_time: float = 4.0
## Daño de la explosión a los enemigos cercanos.
@export var overload_damage: float = 80.0
@export var overload_radius: float = 70.0

@export_group("Antivirus")
## Segundos que se puede permanecer dentro de un enemigo con antivirus (grupo "antivirus").
@export var antivirus_time: float = 6.0
## Segundos que ese enemigo rechaza una nueva posesión después de salir de él.
@export var antivirus_cooldown: float = 8.0

@export_group("")
## Segundos que el huésped queda aturdido (reiniciándose) después de expulsar al jugador.
@export var reboot_time: float = 1.5

var is_seeking_host: bool = false
var current_host: CharacterBody2D = null
var host_health: HealthComponent = null
## El disfraz se ha roto: los enemigos reconocen al huésped como el jugador.
## Se rompe al atacar o poseer a la vista de un enemigo, o al dañar a uno;
## se recupera al cambiar de huésped o cuando el nivel vuelve a la calma.
var cover_blown: bool = false
## Apuntando el salto de posesión a cámara lenta (tecla mantenida).
var is_aiming: bool = false

var _aim_started_msec: int = 0
## Segundos que lleva dentro del huésped actual (carga de la sobrecarga).
var _possession_time: float = 0.0
## Segundos desde que salió del último huésped (para la cadena).
var _time_since_eject: float = 999.0
## Reloj de juego y, por enemigo con antivirus, el instante en que vuelve a aceptar una posesión.
var _clock: float = 0.0
var _antivirus_ready_at: Dictionary = {}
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
	if is_aiming:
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
	var origin := global_position
	var direction := (get_global_mouse_position() - origin).normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.UP
	# La línea se acorta según se agota el tiempo de apuntado
	var remaining := 1.0 - clampf(_aim_elapsed() / maxf(aim_max_time, 0.01), 0.0, 1.0)
	var length := aim_line_length * (0.35 + 0.65 * remaining)
	_aim_line.points = PackedVector2Array([origin, origin + direction * length])


# --- Sobrecarga ----------------------------------------------------------------

## Carga de la sobrecarga, de 0 a 1.
func overload_ratio() -> float:
	if not is_instance_valid(current_host):
		return 0.0
	return clampf(_possession_time / maxf(overload_charge_time, 0.01), 0.0, 1.0)


func can_overload() -> bool:
	return is_instance_valid(current_host) and overload_ratio() >= 1.0 and not host_has_antivirus()


# --- Antivirus -----------------------------------------------------------------

static func has_antivirus(enemy: Node) -> bool:
	return is_instance_valid(enemy) and enemy.is_in_group("antivirus")


## ¿Tiene antivirus el cuerpo que lleva ahora el jugador?
func host_has_antivirus() -> bool:
	return has_antivirus(current_host)


## Segundos que quedan antes de que el antivirus expulse al jugador (0 si no aplica).
func antivirus_time_left() -> float:
	if not host_has_antivirus():
		return 0.0
	return maxf(antivirus_time - _possession_time, 0.0)


## El antivirus del huésped actual ha agotado su tiempo: toca salir a la fuerza.
func antivirus_expired() -> bool:
	return host_has_antivirus() and _possession_time >= antivirus_time


## Segundos que [param enemy] seguirá rechazando una posesión (0 = se le puede poseer).
func antivirus_cooldown_left(enemy: Node) -> float:
	if not is_instance_valid(enemy):
		return 0.0
	return maxf(float(_antivirus_ready_at.get(enemy.get_instance_id(), 0.0)) - _clock, 0.0)


## Detona al huésped: el jugador sale despedido y el cuerpo explota, dañando a
## los enemigos cercanos. Devuelve la posición desde la que sale el jugador.
func overload() -> Vector2:
	var host := current_host
	var center := host.global_position
	# Primero se suelta al jugador: si el huésped muriera con él dentro, moriría también
	var eject_pos := eject_from_host()

	for node in get_tree().get_nodes_in_group(VisionNode.GROUP):
		var vision := node as VisionNode
		var body := vision.get_parent() as Node2D
		if body == null or body == host:
			continue
		var distance := body.global_position.distance_to(center)
		if distance <= overload_radius:
			var health := body.get_node_or_null("HealthComponent") as HealthComponent
			if health:
				health.take_damage(overload_damage)
		# La explosión se oye: quien esté cerca sabe que el jugador anda por ahí
		if distance <= overload_radius * 3.0:
			vision.alert()

	var host_health_comp := host.get_node_or_null("HealthComponent") as HealthComponent
	if host_health_comp:
		host_health_comp.take_damage(999999.0)

	ParticleFX.burst(self, ParticleFX.Kind.EXPLOSION, center, Vector2.UP, ParticleFX.PLAYER_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, center, Vector2.ZERO, ParticleFX.PLAYER_COLOR)
	GlowLight.flash(self, center, ParticleFX.PLAYER_COLOR, overload_radius * 2.2, 0.45)
	AlertDirector.shake_camera(self, 9.0)
	return eject_pos


func _physics_process(delta: float) -> void:
	_clock += delta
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
			if antivirus_cooldown_left(enemy) > 0.0:
				# El antivirus rechaza al jugador: chispazo y el salto sigue de largo
				ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, enemy.global_position, Vector2.ZERO, AntivirusShield.COOLDOWN_COLOR)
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
	_heal_on_possess(enemy)
	possessed_enemy.emit(enemy)

func eject_from_host() -> Vector2:
	var eject_pos := global_position
	if is_instance_valid(current_host):
		var eject_marker := current_host.get_node_or_null("EjectPoint") as Marker2D
		if eject_marker:
			eject_pos = eject_marker.global_position
		else:
			eject_pos = current_host.global_position

		_ignored_host = current_host
		_ignore_timer = eject_ignore_time
		if host_has_antivirus():
			_antivirus_ready_at[current_host.get_instance_id()] = _clock + antivirus_cooldown
		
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
	return eject_pos

func _on_host_died() -> void:
	current_host = null
	host_health = null
	host_died.emit()


## Poseer cura; encadenar posesiones seguidas cura más.
func _heal_on_possess(enemy: Node2D) -> void:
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
