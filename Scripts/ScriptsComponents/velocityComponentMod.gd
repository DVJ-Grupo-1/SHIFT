class_name VelocityComponent
extends Node

@export var body: CharacterBody2D
@export var max_speed: float = 40.0
@export var acceleration: float = 15.0
@export var friction: float = 20.0
## Empuje de las cintas transportadoras sobre este cuerpo.
@export var conveyor_speed: float = Conveyor.DEFAULT_SPEED

@export_group("Gravity & Jump")
@export var use_gravity: bool = true # True = Terrestre | False = Volador
@export var gravity: float = 980.0
@export var jump_velocity: float = -380.0

var desired_direction: Vector2 = Vector2.ZERO
var speed_multiplier: float = 1.0
## Bonus de velocidad en modo alarma (lo escribe AlertDirector). Se multiplica con speed_multiplier.
var combat_multiplier: float = 1.0
## Tiempo restante de retroceso: mientras dure, no obedece a desired_direction.
var _knockback_timer: float = 0.0

func set_direction(direction: Vector2) -> void:
	desired_direction = direction.normalized()

func stop() -> void:
	desired_direction = Vector2.ZERO

func jump() -> void:
	if body and use_gravity and body.is_on_floor():
		body.velocity.y = jump_velocity

func apply_impulse(impulse: Vector2) -> void:
	if body:
		body.velocity += impulse


## Retroceso: fija la velocidad y suspende el control durante [param duration] segundos.
func apply_knockback(impulse: Vector2, duration: float = 0.22) -> void:
	if body:
		body.velocity = impulse
		_knockback_timer = duration

func _physics_process(delta: float) -> void:
	if not body:
		return
	
	var effective_speed := max_speed * speed_multiplier * combat_multiplier
	var weight := acceleration if desired_direction != Vector2.ZERO else friction
	var t := clampf(weight * delta, 0.0, 1.0)

	if _knockback_timer > 0.0:
		# En retroceso: conserva el empujón (con un poco de rozamiento) en vez de frenar en seco
		_knockback_timer -= delta
		body.velocity.x = lerpf(body.velocity.x, 0.0, clampf(3.0 * delta, 0.0, 1.0))
		if use_gravity:
			if not body.is_on_floor():
				body.velocity.y += gravity * delta
		else:
			body.velocity.y = lerpf(body.velocity.y, 0.0, clampf(3.0 * delta, 0.0, 1.0))
		Conveyor.push(body, conveyor_speed)
		body.move_and_slide()
		return

	if use_gravity:
		# Terrestre: suaviza solo X, aplica gravedad en Y
		var target_vx := desired_direction.x * effective_speed
		body.velocity.x = lerpf(body.velocity.x, target_vx, t)
		if not body.is_on_floor():
			body.velocity.y += gravity * delta
	else:
		# Volador: movimiento libre en 2D
		var target_velocity := desired_direction * effective_speed
		body.velocity = body.velocity.lerp(target_velocity, t)

	# Las cintas transportadoras empujan también a los robots que las pisan
	Conveyor.push(body, conveyor_speed)
	body.move_and_slide()
