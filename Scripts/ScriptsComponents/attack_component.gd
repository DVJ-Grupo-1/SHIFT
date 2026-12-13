class_name MeleeAttackComponent
extends Node2D
## Ataque base: activa un hitbox durante [member attack_duration] y luego espera
## [member cooldown]. Las variantes (láser, dron, proyectil) heredan de aquí y
## reutilizan el control de turnos (_begin_attack / _wait / _end_attack).

signal attack_started(direction: Vector2)
signal attack_finished

@export var hitbox_shape: CollisionShape2D
@export var visual_indicator: CanvasItem
@export var attack_duration: float = 0.2
@export var cooldown: float = 1.0
@export var attack_range: float = 36.0
@export var move_while_attacking: bool = false
## Gira el componente (y su hitbox) hacia la dirección del golpe. Los ataques en área lo desactivan.
@export var rotate_to_direction: bool = true

var can_attack: bool = true
var is_attacking: bool = false
## >1 acelera duración y enfriamiento (lo sube PossessedState al poseer al enemigo).
var attack_speed_multiplier: float = 1.0
## Bonus de cadencia en modo alarma (lo escribe AlertDirector). Se multiplica con el anterior.
var combat_multiplier: float = 1.0

## Cada ataque recibe un token; si cambia durante una espera, el ataque fue cancelado.
var _attack_token: int = 0


func _ready() -> void:
	_set_hitbox_active(false)


func is_in_range(origin_pos: Vector2, target_pos: Vector2) -> bool:
	return origin_pos.distance_to(target_pos) <= attack_range


func should_lock_movement() -> bool:
	return is_attacking and not move_while_attacking


func cancel_attack() -> void:
	var was_attacking := is_attacking
	_attack_token += 1
	is_attacking = false
	can_attack = true
	_set_hitbox_active(false)
	if was_attacking:
		attack_finished.emit()


func try_attack(direction: Vector2) -> void:
	if not can_attack or not hitbox_shape:
		return

	var token := _begin_attack(direction)
	if rotate_to_direction and direction != Vector2.ZERO:
		rotation = direction.angle()
	_set_hitbox_active(true)
	_spawn_attack_fx(direction)

	if not await _wait(attack_duration, token):
		return
	_set_hitbox_active(false)
	_end_attack()

	if await _wait(cooldown, token):
		can_attack = true


## Marca el inicio del ataque, avisa a los oyentes y devuelve su token.
func _begin_attack(direction: Vector2) -> int:
	_attack_token += 1
	can_attack = false
	is_attacking = true
	attack_started.emit(direction)
	return _attack_token


func _end_attack() -> void:
	is_attacking = false
	attack_finished.emit()


## Espera [param seconds] (escalados por la velocidad de ataque).
## Devuelve false si el ataque se canceló o el nodo salió del árbol mientras tanto.
func _wait(seconds: float, token: int) -> bool:
	await get_tree().create_timer(seconds / _speed_scale()).timeout
	return is_inside_tree() and token == _attack_token


## Velocidad de ataque efectiva (posesión x alarma).
func _speed_scale() -> float:
	return maxf(attack_speed_multiplier * combat_multiplier, 0.1)


func _set_hitbox_active(active: bool) -> void:
	if hitbox_shape:
		# Diferido: puede llamarse desde una señal de física (p. ej. al morir por un impacto)
		hitbox_shape.set_deferred("disabled", not active)
	if visual_indicator:
		visual_indicator.visible = active


## Partículas del golpe. Las variantes lo sobrescriben con su propio efecto.
func _spawn_attack_fx(direction: Vector2) -> void:
	var dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	ParticleFX.burst(self, ParticleFX.Kind.SLASH, global_position + dir * attack_range * 0.5, dir, _fx_color())


## Color de las partículas según el bando actual del atacante.
func _fx_color() -> Color:
	if hitbox_shape:
		var hitbox := hitbox_shape.get_parent() as HitboxComponent
		if hitbox:
			return ParticleFX.team_color(hitbox.team)
	return ParticleFX.NEUTRAL_COLOR
