class_name MeleeAttackComponent
extends Node2D

signal attack_started(direction: Vector2) # <--- NUEVO

@export var hitbox_shape: CollisionShape2D
@export var visual_indicator: CanvasItem
@export var attack_duration: float = 0.2
@export var cooldown: float = 1.0
@export var attack_range: float = 36.0

var can_attack: bool = true

func _ready() -> void:
	if hitbox_shape:
		hitbox_shape.disabled = true
	if visual_indicator:
		visual_indicator.visible = false

func is_in_range(origin_pos: Vector2, target_pos: Vector2) -> bool:
	return origin_pos.distance_to(target_pos) <= attack_range
	
func try_attack(direction: Vector2) -> void:
	if not can_attack or not hitbox_shape:
		return

	can_attack = false
	if direction != Vector2.ZERO:
		rotation = direction.angle()
	
	attack_started.emit(direction) # <--- NUEVO
	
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
