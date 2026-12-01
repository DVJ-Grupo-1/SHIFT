class_name IdleState
extends State

@export var velocity_component: VelocityComponent
@export var team: TeamComponent
@export var detection_area: Area2D

func enter(_msg: Dictionary = {}) -> void:
	if velocity_component:
		velocity_component.stop()

func physics_update(_delta: float) -> void:
	if not detection_area or not team:
		return
	
	for area in detection_area.get_overlapping_areas():
		if area is HurtboxComponent and area.monitorable and team.is_hostile_to(area.team):
			state_machine.transition_to("Follow", {"target": area})
			return
