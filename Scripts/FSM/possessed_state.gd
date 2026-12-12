class_name PossessedState
extends State

@export var velocity_comp: VelocityComponent
@export var team_comp: TeamComponent
@export var attack_comp: MeleeAttackComponent
@export var sprite: AnimatedSprite2D
@export var possessed_tint: Color = Color(0.5, 0.9, 1.0, 1.0) # Tono azulado mientras está poseído
@export var vision_node: VisionNode

func enter(_msg: Dictionary = {}) -> void:
	if team_comp:
		team_comp.team = TeamComponent.Team.PLAYER
	if sprite:
		sprite.modulate = possessed_tint
	if vision_node:
		vision_node.show_vision = false
		vision_node.show_debug = false

func exit() -> void:
	if velocity_comp:
		velocity_comp.stop()
	if attack_comp:
		attack_comp.cancel_attack()
	if team_comp:
		team_comp.team = TeamComponent.Team.ENEMY
	if sprite:
		sprite.modulate = Color.WHITE
	if vision_node:
		vision_node.show_vision = true

	
func physics_update(_delta: float) -> void:
	if not velocity_comp:
		return

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return

	# 1. Movimiento (se adapta automáticamente si el enemigo es terrestre o volador)
	if velocity_comp.use_gravity:
		var dir_x := Input.get_axis("izquierda", "derecha")
		velocity_comp.set_direction(Vector2(dir_x, 0.0))
		if Input.is_action_just_pressed("saltar"):
			velocity_comp.jump()
	else:
		var dir := Input.get_vector("izquierda", "derecha", "arriba", "abajo")
		velocity_comp.set_direction(dir)

	# 2. Ataque orientado según hacia dónde mire el AnimatedSprite2D
	if Input.is_action_just_pressed("atacar") and attack_comp:
		var aim_dir := Vector2.LEFT if (sprite and sprite.flip_h) else Vector2.RIGHT
		attack_comp.try_attack(aim_dir)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
