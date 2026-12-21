class_name WheelBalance
extends Node
## Equilibrio de un robot de una rueda: el cuerpo es un péndulo invertido sobre
## el eje. Se echa hacia delante para arrancar, hacia atrás para frenar, se
## bambolea al parar y cabecea con el retroceso de un disparo. Es solo visual:
## inclina el sprite alrededor del punto donde la rueda toca el suelo.

@export var body: CharacterBody2D
@export var sprite: Node2D
## Altura (en y local del cuerpo) del punto de apoyo de la rueda.
@export var wheel_y: float = 9.0
## Radianes de inclinación por cada px/s² de aceleración.
@export var lean_per_acceleration: float = 0.00045
## Radianes de inclinación por cada px/s de velocidad: a toda marcha va algo echado hacia delante.
@export var lean_per_speed: float = 0.0006
## Inclinación máxima, en grados.
@export_range(0.0, 45.0) var max_lean_degrees: float = 16.0
## Rigidez y amortiguación del muelle que lo endereza. Poca amortiguación = más bamboleo.
@export var stiffness: float = 110.0
@export var damping: float = 7.0

var _angle: float = 0.0
var _spin: float = 0.0
var _last_velocity_x: float = 0.0
var _acceleration: float = 0.0
var _rest_position: Vector2


func _ready() -> void:
	if sprite:
		_rest_position = sprite.position


func _physics_process(delta: float) -> void:
	if not body or not sprite or delta <= 0.0:
		return
	var velocity_x := body.velocity.x
	# Suavizada: un empujón de un solo fotograma (el retroceso) cuenta como un golpe corto
	var raw := (velocity_x - _last_velocity_x) / delta
	_last_velocity_x = velocity_x
	_acceleration = lerpf(_acceleration, raw, 1.0 - exp(-18.0 * delta))

	var limit := deg_to_rad(max_lean_degrees)
	var target := clampf(_acceleration * lean_per_acceleration + velocity_x * lean_per_speed, -limit, limit)
	# En el aire no hay suelo contra el que hacer fuerza: solo cuenta la inercia
	if not body.is_on_floor():
		target *= 0.5

	_spin += (target - _angle) * stiffness * delta
	_spin *= exp(-damping * delta)
	_angle = clampf(_angle + _spin * delta, -limit * 1.5, limit * 1.5)

	# Gira alrededor del apoyo de la rueda, no del centro del sprite
	var pivot := Vector2(_rest_position.x, wheel_y)
	sprite.rotation = _angle
	sprite.position = pivot + (_rest_position - pivot).rotated(_angle)
