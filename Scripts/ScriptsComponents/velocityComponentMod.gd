class_name VelocityComponent
extends Node

@export var body: CharacterBody2D
@export var max_speed: float = 40.0
@export var acceleration: float = 15.0
@export var friction: float = 20.0

@export_group("Gravity & Jump")
@export var use_gravity: bool = true # True = Terrestre | False = Volador
@export var gravity: float = 980.0
@export var jump_velocity: float = -380.0

var desired_direction: Vector2 = Vector2.ZERO
var speed_multiplier: float = 1.0
## Bonus de velocidad en modo alarma (lo escribe AlertDirector). Se multiplica con speed_multiplier.
var combat_multiplier: float = 1.0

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

func _physics_process(delta: float) -> void:
	if not body:
		return
	
	var effective_speed := max_speed * speed_multiplier * combat_multiplier
	var weight := acceleration if desired_direction != Vector2.ZERO else friction
	var t := clampf(weight * delta, 0.0, 1.0)
	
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
		
	body.move_and_slide()
