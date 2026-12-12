class_name IdleState
extends State

@export var velocity_component: VelocityComponent
@export var team: TeamComponent
@export var detection_area: Area2D
@export var vision_node: VisionNode
@export var sprite: AnimatedSprite2D

var player: Node2D

func enter(_msg: Dictionary = {}) -> void:
	if velocity_component:
		velocity_component.stop()
	player = get_tree().get_first_node_in_group("player") as Node2D
	
func physics_update(_delta: float) -> void:
	
	if not player or not vision_node:
		return

	# Sincroniza la dirección del cono con el sprite del enemigo
	if sprite:
		vision_node.facing_right = not sprite.flip_h

	# Si entra en el cono sin paredes de por medio, pasa a perseguir
	if vision_node.can_see_target(player):
		state_machine.transition_to("FollowState")
	
	
	#No se que huevos es detection area, puede que ya sea obsoleto
	if not detection_area or not team:
		return
	
	for area in detection_area.get_overlapping_areas():
		if area is HurtboxComponent and area.monitorable and team.is_hostile_to(area.team):
			state_machine.transition_to("Follow", {"target": area})
			return
