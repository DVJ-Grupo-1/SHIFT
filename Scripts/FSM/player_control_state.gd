class_name PlayerControlState
extends State

@export var velocity_component: VelocityComponentProta

func physics_update(_delta: float) -> void:
	if not velocity_component:
		return

	var dir_x := Input.get_axis("izquierda", "derecha")
	velocity_component.set_direction(Vector2(dir_x, 0.0))

	if Input.is_action_just_pressed("saltar"):
		velocity_component.jump()

	# Bajar de una plataforma atravesable
	if Input.is_action_just_pressed("abajo"):
		OneWayPlatforms.drop_through(velocity_component.body)

	if Input.is_action_just_pressed("poseer"):
		state_machine.transition_to("PossessDashState")

func exit() -> void:
	if velocity_component:
		velocity_component.stop()
