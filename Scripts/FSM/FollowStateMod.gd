class_name FollowState
extends State

@export var velocity_comp: VelocityComponent
@export var jump_sensor: JumpSensorComponent
@export var attack_comp: MeleeAttackComponent
@export var vision_node: VisionNode
@export var sprite: AnimatedSprite2D
@export var arrival_threshold: float = 16.0


var player: Node2D
var last_known_position: Vector2


func enter(_msg: Dictionary = {}) -> void:
	player = get_tree().get_first_node_in_group("player")
	if player:
		last_known_position = player.global_position

func exit() -> void:
	if velocity_comp:
		velocity_comp.stop()
	if attack_comp:
		attack_comp.cancel_attack()

func physics_update(_delta: float) -> void:

	if not velocity_comp or not velocity_comp.body:
		return
		
	if not player:
		velocity_comp.stop()
		return

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return


# 1. Mantener el cono orientado hacia donde mira el enemigo
	if vision_node and sprite:
		vision_node.facing_right = not sprite.flip_h

	# 2. Comprobar visión real con VisionNode
	var can_see_player: bool = false
	if player and vision_node:
		can_see_player = vision_node.can_see_target(player)

	var body := velocity_comp.body

	# 3. Si lo ve, actualiza su última posición; si lo perdió y llegó allí, vuelve a Idle
	if can_see_player:
		last_known_position = player.global_position
	elif absf(body.global_position.x - last_known_position.x) <= arrival_threshold:
		state_machine.transition_to("IdleState")
		return



	
	var dir_x := signf(player.global_position.x - body.global_position.x)
	
	if attack_comp and attack_comp.is_in_range(body.global_position, player.global_position) and vision_node.can_see_target(player):
		var dir_to_player := player.global_position - body.global_position
		attack_comp.try_attack(dir_to_player)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
			return
	# 1. Indicar dirección horizontal al VelocityComponent
	velocity_comp.set_direction(Vector2(dir_x, 0.0))
	
	# 2. Girar sensores y evaluar salto
	if jump_sensor:
		jump_sensor.set_facing_direction(dir_x)
		if body.is_on_floor():
			if jump_sensor.can_jump_wall() or jump_sensor.can_jump_one_way(player.global_position.y):
				velocity_comp.jump()
