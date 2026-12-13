class_name PossessedState
extends State

@export var velocity_comp: VelocityComponent
@export var team_comp: TeamComponent
@export var attack_comp: MeleeAttackComponent
@export var sprite: AnimatedSprite2D
@export var possessed_tint: Color = Color(0.5, 0.9, 1.0, 1.0) # Tono azulado mientras está poseído
@export var vision_node: VisionNode
@export var anim_comp : AnimationComponent

func enter(_msg: Dictionary = {}) -> void:
	if team_comp:
		team_comp.team = TeamComponent.Team.PLAYER
	if sprite:
		sprite.modulate = possessed_tint


func exit() -> void:
	if velocity_comp:
		velocity_comp.stop()
	if attack_comp:
		attack_comp.cancel_attack()
	if team_comp:
		team_comp.team = TeamComponent.Team.ENEMY
	if sprite:
		sprite.modulate = Color.WHITE
	

	
func physics_update(_delta: float) -> void:
	if not velocity_comp:
		return

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return
	if anim_comp and anim_comp.look_at_player and sprite:
		var mouse_pos := sprite.get_global_mouse_position()
		var dir_to_mouse := mouse_pos - sprite.global_position
		anim_comp.aim_at(dir_to_mouse);
		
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
	if Input.is_action_just_pressed("atacar") and attack_comp and not anim_comp.look_at_player:
		var aim_dir := Vector2.LEFT if (sprite and sprite.flip_h) else Vector2.RIGHT
		attack_comp.try_attack(aim_dir)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
	#ataque para cuando mira al cursor
	if Input.is_action_just_pressed("atacar") and attack_comp and anim_comp.look_at_player:
		var mouse_pos := sprite.get_global_mouse_position()
		var dir_to_mouse := mouse_pos - sprite.global_position
		attack_comp.try_attack(dir_to_mouse)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
