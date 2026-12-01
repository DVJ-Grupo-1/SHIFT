class_name DormantState
extends State

@export var body: CharacterBody2D
@export var velocity_component: VelocityComponent
@export var body_collision: CollisionShape2D
@export var hurtbox: HurtboxComponent

func enter(_msg: Dictionary = {}) -> void:
	if velocity_component:
		velocity_component.stop()
	if body:
		body.visible = false
	if body_collision:
		body_collision.set_deferred("disabled", true)
	if hurtbox:
		hurtbox.set_deferred("monitorable", false)
		hurtbox.set_deferred("monitoring", false)

func exit() -> void:
	if body:
		body.visible = true
	if body_collision:
		body_collision.set_deferred("disabled", false)
	if hurtbox:
		hurtbox.set_deferred("monitorable", true)
		hurtbox.set_deferred("monitoring", true)
