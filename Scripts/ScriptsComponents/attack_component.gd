class_name MeleeAttackComponent
extends Node2D

signal attack_started(direction: Vector2) # <--- NUEVO
signal attack_finished

@export var hitbox_shape: CollisionShape2D
@export var visual_indicator: CanvasItem
@export var attack_duration: float = 0.2
@export var cooldown: float = 1.0
@export var attack_range: float = 36.0
@export var move_while_attacking: bool = false

var can_attack: bool = true
var is_attacking: bool = false
var _attack_token: int = 0

func _ready() -> void:
	if hitbox_shape:
		hitbox_shape.disabled = true
	if visual_indicator:
		visual_indicator.visible = false

func is_in_range(origin_pos: Vector2, target_pos: Vector2) -> bool:
	return origin_pos.distance_to(target_pos) <= attack_range

func should_lock_movement() -> bool:
	return is_attacking and not move_while_attacking

func cancel_attack() -> void:
	var was_attacking := is_attacking
	_attack_token += 1
	is_attacking = false
	can_attack = true
	if hitbox_shape:
		hitbox_shape.disabled = true
	if visual_indicator:
		visual_indicator.visible = false
	if was_attacking:
		attack_finished.emit()
	
func try_attack(direction: Vector2) -> void:
	if not can_attack or not hitbox_shape:
		return

	_attack_token += 1
	var token := _attack_token

	can_attack = false
	is_attacking = true
	if direction != Vector2.ZERO:
		rotation = direction.angle()
	
	attack_started.emit(direction) # <--- NUEVO
	
	hitbox_shape.disabled = false
	if visual_indicator:
		visual_indicator.visible = true
	
	await get_tree().create_timer(attack_duration).timeout
	if not is_inside_tree() or token != _attack_token:
		return
	
	hitbox_shape.disabled = true
	if visual_indicator:
		visual_indicator.visible = false
	is_attacking = false
	attack_finished.emit()
	
	await get_tree().create_timer(cooldown).timeout
	if is_inside_tree() and token == _attack_token:
		can_attack = true
