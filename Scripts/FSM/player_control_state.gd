class_name PlayerControlState
extends State

@export var velocity_component: VelocityComponent

func physics_update(_delta: float) -> void:
	if not velocity_component:
		return
	var dir := Input.get_vector("izquierda", "derecha", "arriba", "abajo")
	velocity_component.set_direction(dir)

func exit() -> void:
	if velocity_component:
		velocity_component.stop()
