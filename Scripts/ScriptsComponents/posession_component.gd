class_name PossessionComponent
extends Area2D

signal possessed_enemy(enemy: CharacterBody2D)
signal host_died

@export var team_comp: TeamComponent

var is_seeking_host: bool = false
var current_host: CharacterBody2D = null
var host_health: HealthComponent = null

func _ready() -> void:
	area_entered.connect(_on_area_entered)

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
		if enemy and enemy.has_node("StateMachine"):
			_possess(enemy)

func _possess(enemy: CharacterBody2D) -> void:
	is_seeking_host = false
	current_host = enemy

	# 1. Cambiar la máquina de estados del enemigo a PossessedState
	var enemy_fsm := enemy.get_node("StateMachine") as StateMachine
	enemy_fsm.transition_to("PossessedState")

	# 2. Enlazar la vida del enemigo: si muere, Prota también muere
	host_health = enemy.get_node_or_null("HealthComponent") as HealthComponent
	if host_health:
		host_health.died.connect(_on_host_died)

	possessed_enemy.emit(enemy)

func eject_from_host() -> Vector2:
	var eject_pos := global_position
	if is_instance_valid(current_host):
		eject_pos = current_host.global_position
		var enemy_fsm := current_host.get_node_or_null("StateMachine") as StateMachine
		if enemy_fsm:
			enemy_fsm.transition_to("IdleState")

	if is_instance_valid(host_health) and host_health.died.is_connected(_on_host_died):
		host_health.died.disconnect(_on_host_died)

	current_host = null
	host_health = null
	return eject_pos

func _on_host_died() -> void:
	current_host = null
	host_health = null
	host_died.emit()
