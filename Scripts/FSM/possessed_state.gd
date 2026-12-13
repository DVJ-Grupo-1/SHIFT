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
	if velocity_comp:
		velocity_comp.speed_multiplier = move_speed_multiplier
	if attack_comp:
		attack_comp.attack_speed_multiplier = attack_speed_multiplier
	if vision_node:
		vision_node.set_possessed(true)

func exit() -> void:
	if vision_node:
		vision_node.set_possessed(false)
	if velocity_comp:
		velocity_comp.stop()
		velocity_comp.speed_multiplier = 1.0
	if attack_comp:
		attack_comp.cancel_attack()
		attack_comp.attack_speed_multiplier = 1.0
	if team_comp:
		team_comp.team = TeamComponent.Team.ENEMY
	if sprite:
		sprite.modulate = Color.WHITE
		sprite.speed_scale = 1.0

## Atacar delata: los enemigos que vean al huésped descubren al jugador.
func _expose() -> void:
	var possession := PossessionComponent.find(self)
	if possession:
		possession.expose_to_witnesses()


func physics_update(delta: float) -> void:
	if not velocity_comp:
		return

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return

	# Los enemigos que apuntan (drones con cañón) giran el sprite hacia el cursor
	if anim_comp and anim_comp.look_at_player and sprite:
		anim_comp.aim_at(sprite.get_global_mouse_position() - sprite.global_position, delta)

	# La luz del huésped acompaña hacia donde mira
	if vision_node and sprite and not (anim_comp and anim_comp.look_at_player):
		vision_node.facing_right = not sprite.flip_h

	# 1. Movimiento (terrestre o volador)
	if velocity_comp.use_gravity:
		var dir_x := Input.get_axis("izquierda", "derecha")
		velocity_comp.set_direction(Vector2(dir_x, 0.0))
		if Input.is_action_just_pressed("saltar"):
			velocity_comp.jump()
		# Bajar de una plataforma atravesable, igual que a pie
		if Input.is_action_just_pressed("abajo"):
			OneWayPlatforms.drop_through(velocity_comp.body)
	else:
		var dir := Input.get_vector("izquierda", "derecha", "arriba", "abajo")
		velocity_comp.set_direction(dir)

	# 2. Ataque hacia el cursor (cada AttackComponent lo adapta: el láser solo usa el lado)
	if Input.is_action_just_pressed("atacar") and attack_comp:
		var origin: Node2D = attack_comp
		if velocity_comp.body:
			origin = velocity_comp.body
		attack_comp.try_attack(origin.get_global_mouse_position() - origin.global_position)
		_expose()
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
