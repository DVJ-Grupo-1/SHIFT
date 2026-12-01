class_name FollowState
extends State

@export var body: CharacterBody2D
@export var velocity_component: VelocityComponent
@export var team: TeamComponent
@export var attack_component: MeleeAttackComponent
@export var attack_range: float = 70.0
@export var lose_target_distance: float = 400.0

var target: HurtboxComponent

func enter(msg: Dictionary = {}) -> void:
	target = msg.get("target")

func exit() -> void:
	target = null
	if velocity_component:
		velocity_component.stop()

func physics_update(_delta: float) -> void:
	if not is_instance_valid(target) or not target.monitorable or not team.is_hostile_to(target.team):
		state_machine.transition_to("Idle")
		return
	
	var to_target := target.global_position - body.global_position
	var distance := to_target.length()
	
	if distance > lose_target_distance:
		state_machine.transition_to("Idle")
		return
	
	if distance <= attack_range:
		velocity_component.stop()
		if attack_component:
			attack_component.try_attack(to_target.normalized())
	else:
		velocity_component.set_direction(to_target)
