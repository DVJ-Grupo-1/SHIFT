class_name PossessionComponent
extends Area2D

signal possessed_enemy(enemy: CharacterBody2D)
signal host_died

@export var team_comp: TeamComponent
@export var eject_ignore_time: float = 0.15
## Segundos que el huésped queda aturdido (reiniciándose) después de expulsar al jugador.
@export var reboot_time: float = 1.5

var is_seeking_host: bool = false
var current_host: CharacterBody2D = null
var host_health: HealthComponent = null
## El disfraz se ha roto: los enemigos reconocen al huésped como el jugador.
## Se rompe al atacar o poseer a la vista de un enemigo, o al dañar a uno;
## se recupera al cambiar de huésped o cuando el nivel vuelve a la calma.
var cover_blown: bool = false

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

func _physics_process(delta: float) -> void:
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
	if not (area is HurtboxComponent):
		return

	var hurtbox := area as HurtboxComponent
	if team_comp and hurtbox.team and team_comp.is_hostile_to(hurtbox.team):
		var enemy := hurtbox.get_parent() as CharacterBody2D
		# Ignora temporalmente al enemigo del que acabas de salir
		if enemy and enemy != _ignored_host and enemy.has_node("StateMachine") and not _is_dead(enemy):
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
		
		# El huésped vuelve a vigilar, pero aturdido un momento: salir de él no te delata al instante
		var enemy_fsm := current_host.get_node_or_null("StateMachine") as StateMachine
		if enemy_fsm:
			enemy_fsm.transition_to("IdleState", {"stunned": reboot_time})

	if is_instance_valid(host_health) and host_health.died.is_connected(_on_host_died):
		host_health.died.disconnect(_on_host_died)

	current_host = null
	host_health = null
	cover_blown = false
	ParticleFX.burst(self, ParticleFX.Kind.EJECT, eject_pos, Vector2.ZERO, ParticleFX.PLAYER_COLOR)
	return eject_pos

func _on_host_died() -> void:
	current_host = null
	host_health = null
	host_died.emit()
