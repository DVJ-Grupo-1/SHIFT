class_name DormantState
extends State

@export var body: CharacterBody2D
@export var velocity_component: VelocityComponentProta
@export var body_collision: CollisionShape2D
@export var hurtbox: HurtboxComponent
@export var possession_comp: PossessionComponent
@export var health_comp: HealthComponent

var current_host: Node2D

func enter(_msg: Dictionary = {}) -> void:
	current_host = _msg.get("host")
	if velocity_component:
		velocity_component.stop()
		velocity_component.keep_momentum = false
		# Dentro del huésped el cuerpo no tiene física propia: sin esto la gravedad lo
		# sigue acelerando y queda cada vez más hundido bajo el huésped, y los enemigos
		# (que miran y apuntan a su posición) fallan.
		velocity_component.set_physics_process(false)
	if body:
		body.velocity = Vector2.ZERO
		body.visible = false
		body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if body_collision:
		body_collision.set_deferred("disabled", true)
	if hurtbox:
		hurtbox.set_deferred("monitorable", false)
		hurtbox.set_deferred("monitoring", false)
	if possession_comp and not possession_comp.host_died.is_connected(_on_host_died):
		possession_comp.host_died.connect(_on_host_died)

func physics_update(_delta: float) -> void:
	# El huésped puede cambiar sin salir (de un enchufe a su pareja)
	if possession_comp and is_instance_valid(possession_comp.current_host):
		current_host = possession_comp.current_host
	if is_instance_valid(current_host) and body:
		body.global_position = current_host.global_position
	if not possession_comp or not body:
		return
	# Se acabó el tiempo que aguanta este cuerpo: expulsa al jugador, que cae
	# indefenso... salvo que ya estuviera apuntando un salto: entonces salta igual.
	if possession_comp.possession_expired():
		if possession_comp.is_aiming:
			_dash_out()
		else:
			_force_eject()
		return
	# Al volver a pulsar posesión apunta a cámara lenta sin salir todavía del huésped;
	# al soltar (o agotarse el tiempo) sale desde su posición e impulsa hacia el cursor
	if Input.is_action_just_pressed("poseer"):
		possession_comp.begin_aim()
	if possession_comp.should_release_aim():
		_dash_out()


## Sale del huésped con un salto de posesión hacia el cursor.
func _dash_out() -> void:
	possession_comp.end_aim()
	body.global_position = possession_comp.eject_from_host()
	state_machine.transition_to("PossessDashState")


func exit() -> void:
	if possession_comp:
		possession_comp.end_aim()
	if velocity_component:
		velocity_component.set_physics_process(true)
	if body:
		body.velocity = Vector2.ZERO
		body.visible = true
		body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		body.reset_physics_interpolation()
	if body_collision:
		body_collision.set_deferred("disabled", false)
	if hurtbox:
		hurtbox.set_deferred("monitorable", true)
		hurtbox.set_deferred("monitoring", true)
	if possession_comp and possession_comp.host_died.is_connected(_on_host_died):
		possession_comp.host_died.disconnect(_on_host_died)

## Sale despedido hacia arriba y hacia un lado: el que esté pulsando el jugador o,
## si no pulsa ninguno, hacia donde se movía el huésped.
func _force_eject() -> void:
	possession_comp.end_aim()
	var side := signf(Input.get_axis("izquierda", "derecha"))
	if side == 0.0 and current_host is CharacterBody2D:
		side = signf((current_host as CharacterBody2D).velocity.x)
	if side == 0.0:
		side = 1.0 if randf() < 0.5 else -1.0
	body.global_position = possession_comp.eject_from_host()
	state_machine.transition_to("EjectedState", {"side": side})


func _on_host_died() -> void:
	# Primero reaparece Prota en el lugar del enemigo y luego recibe daño letal
	if possession_comp and body:
		body.global_position = possession_comp.eject_from_host()
	state_machine.transition_to("PlayerControlState")
	if health_comp:
		health_comp.take_damage(99999.0)
