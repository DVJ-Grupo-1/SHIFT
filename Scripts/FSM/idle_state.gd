class_name IdleState
extends State

@export var velocity_component: VelocityComponent
@export var team: TeamComponent
@export var vision_node: VisionNode
@export var sprite: AnimatedSprite2D

var player: Node2D

func enter(_msg: Dictionary = {}) -> void:
	if velocity_component:
		velocity_component.stop()
	player = get_tree().get_first_node_in_group("player") as Node2D

func physics_update(_delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D
		if not player or not vision_node:
			return

	# Solo actualiza facing_right si el enemigo usa AnimatedSprite2D
	if sprite:
		vision_node.facing_right = not sprite.flip_h

	if vision_node.can_see_target(player):
		state_machine.transition_to(_get_next_state(), {"target": player})

func _get_next_state() -> String:
	var enemy := state_machine.get_parent()
	if not enemy:
		return "FollowState"

	if enemy.is_in_group("TurretEnemy"):
		return "TurretAttackState"
	elif enemy.is_in_group("FlyingEnemy"):
		return "FlyingFollowState"
	elif enemy.is_in_group("GroundEnemy"):
		if state_machine.has_node("FollowState"):
			return "FollowState"

	return "FollowState"
