class_name MeleeAttackComponent
extends Node2D

@export var hitbox_shape: CollisionShape2D
@export var visual_indicator: CanvasItem
@export var attack_duration: float = 0.2
@export var cooldown: float = 1.0

var can_attack: bool = true

func _ready() -> void:
	if hitbox_shape:
		hitbox_shape.disabled = true
	if visual_indicator:
		visual_indicator.visible = false

func try_attack(direction: Vector2) -> void:
	if not can_attack or not hitbox_shape:
		return
	
	can_attack = false
	if direction != Vector2.ZERO:
		rotation = direction.angle()
	
	hitbox_shape.disabled = false
	if visual_indicator:
		visual_indicator.visible = true
	
	await get_tree().create_timer(attack_duration).timeout
	if not is_inside_tree():
		return
	
	hitbox_shape.disabled = true
	if visual_indicator:
		visual_indicator.visible = false
	
	await get_tree().create_timer(cooldown).timeout
	if is_inside_tree():
		can_attack = true
