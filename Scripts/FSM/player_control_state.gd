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

	# Salto de posesión: mantener la tecla apunta a cámara lenta; al soltarla (o al
	# agotarse el tiempo) sale disparado hacia el cursor.
	var possession := PossessionComponent.of(velocity_component.body)
	if possession == null:
		return
	if Input.is_action_just_pressed("poseer"):
		possession.begin_aim()
	if possession.should_release_aim():
		possession.end_aim()
		state_machine.transition_to("PossessDashState")

func exit() -> void:
	var possession := PossessionComponent.of(velocity_component.body) if velocity_component else null
	if possession:
		possession.end_aim()
	if velocity_component:
		velocity_component.stop()
