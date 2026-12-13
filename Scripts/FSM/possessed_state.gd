class_name PossessedState
extends State

@export var velocity_comp: VelocityComponent
@export var team_comp: TeamComponent
@export var attack_comp: MeleeAttackComponent
@export var sprite: AnimatedSprite2D
@export var possessed_tint: Color = Color(0.5, 0.9, 1.0, 1.0) # Tono azulado mientras está poseído
@export var vision_node: VisionNode
@export var anim_comp: AnimationComponent

@export var move_speed_multiplier: float = 1.4   # 40% más rápido al moverse
@export var attack_speed_multiplier: float = 1.5 # 50% más rápido al atacar

func enter(_msg: Dictionary = {}) -> void:
	if team_comp:
		team_comp.team = TeamComponent.Team.PLAYER
	if sprite:
		sprite.modulate = possessed_tint
		sprite.speed_scale = attack_speed_multiplier
	if velocity_comp and "speed_multiplier" in velocity_comp:
		velocity_comp.speed_multiplier = move_speed_multiplier
	if attack_comp and "attack_speed_multiplier" in attack_comp:
		attack_comp.attack_speed_multiplier = attack_speed_multiplier

func exit() -> void:
	if velocity_comp:
		velocity_comp.stop()
		if "speed_multiplier" in velocity_comp:
			velocity_comp.speed_multiplier = 1.0
	if attack_comp:
		attack_comp.cancel_attack()
		if "attack_speed_multiplier" in attack_comp:
			attack_comp.attack_speed_multiplier = 1.0
	if team_comp:
		team_comp.team = TeamComponent.Team.ENEMY
	if sprite:
		sprite.modulate = Color.WHITE
		sprite.speed_scale = 1.0

func physics_update(delta: float) -> void:
	if not velocity_comp:
		return

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return

	

	if anim_comp.look_at_player and sprite:
		var mouse_pos := sprite.get_global_mouse_position()
		anim_comp.aim_at(mouse_pos - sprite.global_position)

	# 1. Movimiento (terrestre o volador)
	if velocity_comp.use_gravity:
		var dir_x := Input.get_axis("izquierda", "derecha")
		velocity_comp.set_direction(Vector2(dir_x, 0.0))
		if Input.is_action_just_pressed("saltar"):
			velocity_comp.jump()
	else:
		var dir := Input.get_vector("izquierda", "derecha", "arriba", "abajo")
		velocity_comp.set_direction(dir)

	# 2. Ataque (hacia el cursor o hacia donde mire el sprite)
	if Input.is_action_just_pressed("atacar") and attack_comp and not anim_comp.look_at_player:
		var aim_dir: Vector2
		aim_dir = Vector2.LEFT if (sprite and sprite.flip_h) else Vector2.RIGHT
	if Input.is_action_just_pressed("atacar") and attack_comp and anim_comp.look_at_player:
		var mouse_pos := sprite.get_global_mouse_position()
		var aim_dir = (mouse_pos - sprite.global_position)
		
		attack_comp.try_attack(aim_dir)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
