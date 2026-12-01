class_name VelocityComponent
extends Node

@export var body: CharacterBody2D
@export var max_speed: float = 200.0
@export var acceleration: float = 15.0
@export var friction: float = 20.0

var desired_direction: Vector2 = Vector2.ZERO

func set_direction(direction: Vector2) -> void:
	desired_direction = direction.normalized()

func stop() -> void:
	desired_direction = Vector2.ZERO

func apply_impulse(impulse: Vector2) -> void:
	if body:
		body.velocity += impulse

func _physics_process(delta: float) -> void:
	if not body:
		return
	
	var target_velocity := desired_direction * max_speed
	var weight := acceleration if desired_direction != Vector2.ZERO else friction
	body.velocity = body.velocity.lerp(target_velocity, clampf(weight * delta, 0.0, 1.0))
	body.move_and_slide()
