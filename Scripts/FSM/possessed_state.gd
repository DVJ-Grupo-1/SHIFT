class_name PossessedState
extends State

@export var body: CharacterBody2D
@export var velocity_component: VelocityComponent
@export var team: TeamComponent
@export var health: HealthComponent
@export var attack_component: Node
@export var sprite: Sprite2D
@export var return_state: String = "Idle"
@export var possessed_tint: Color = Color(0.3, 1.0, 0.5)

var virus_body: CharacterBody2D
var virus_fsm: StateMachine
var previous_team: TeamComponent.Team
var original_modulate: Color = Color.WHITE
var last_aim_direction: Vector2 = Vector2.RIGHT

func enter(msg: Dictionary = {}) -> void:
	virus_body = msg.get("virus_body")
	virus_fsm = msg.get("virus_fsm")
	
	if team:
		previous_team = team.team
		team.team = TeamComponent.Team.PLAYER
	
	if sprite:
		original_modulate = sprite.modulate
		sprite.modulate = possessed_tint
	
	if health and not health.died.is_connected(_on_host_died):
		health.died.connect(_on_host_died)

func exit() -> void:
	if velocity_component:
		velocity_component.stop()
	
	if health and health.died.is_connected(_on_host_died):
		health.died.disconnect(_on_host_died)
	
	if team:
		team.team = previous_team
	
	if sprite:
		sprite.modulate = original_modulate
	
	if is_instance_valid(virus_body) and body:
		virus_body.global_position = body.global_position
	
	if is_instance_valid(virus_fsm):
		virus_fsm.transition_to("PlayerControl")
	
	virus_body = null
	virus_fsm = null

func physics_update(_delta: float) -> void:
	var dir := Input.get_vector("izquierda", "derecha", "arriba", "abajo")
	if dir != Vector2.ZERO:
		last_aim_direction = dir.normalized()
	
	if velocity_component:
		velocity_component.set_direction(dir)
	
	# El virus viaja oculto en la posición del enemigo poseído
	if is_instance_valid(virus_body) and body:
		virus_body.global_position = body.global_position

func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed("atacar"):
		if attack_component and attack_component.has_method("try_attack"):
			var aim_dir := (body.get_global_mouse_position() - body.global_position).normalized()
			if aim_dir == Vector2.ZERO:
				aim_dir = last_aim_direction
			attack_component.try_attack(aim_dir)
	elif event.is_action_pressed("desposeer"):
		get_viewport().set_input_as_handled()
		state_machine.transition_to(return_state)

func _on_host_died() -> void:
	# Al transicionar fuera de Possessed, exit() expulsa y devuelve el control al virus
	state_machine.transition_to(return_state)
	if body:
		body.queue_free()
