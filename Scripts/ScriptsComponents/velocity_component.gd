class_name VelocityComponentProta
extends Node

@export var body: CharacterBody2D
@export var max_speed: float = 200.0
@export var acceleration: float = 15.0
@export var friction: float = 20.0
@export var conveyor_speed: float = 40.0 # Velocidad de empuje de las cintas
@export_group("Gravity & Jump")
@export var use_gravity: bool = true
@export var gravity: float = 980.0
@export var jump_velocity: float = -380.0
@export var max_jumps: int = 2

var desired_direction: Vector2 = Vector2.ZERO
var jumps_remaining: int = 2
var gravity_paused: bool = false
## Bonus de velocidad en modo alarma (lo escribe AlertDirector).
var combat_multiplier: float = 1.0
## Fracción del control lateral disponible (1 = normal). El salto de posesión la
## baja mientras cae, para que solo se pueda corregir un poco la trayectoria.
var control_scale: float = 1.0
var _was_on_floor: bool = true
## Tiempo restante de retroceso: mientras dure, no obedece a desired_direction.
var _knockback_timer: float = 0.0

func set_direction(direction: Vector2) -> void:
	desired_direction = direction.normalized()

func stop() -> void:
	desired_direction = Vector2.ZERO

func jump() -> void:
	if body and use_gravity and jumps_remaining > 0:
		body.velocity.y = jump_velocity
		jumps_remaining -= 1
		_spawn_dust()

func launch(velocity_vector: Vector2) -> void:
	if body:
		body.velocity = velocity_vector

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
	
	if use_gravity:
		if body.is_on_floor():
			jumps_remaining = max_jumps
		elif jumps_remaining == max_jumps:
			# Si caminó fuera de una plataforma sin saltar, gasta el salto de suelo y conserva el aéreo
			jumps_remaining = max_jumps - 1

		if _knockback_timer > 0.0:
			# En retroceso: conserva el empujón (con un poco de rozamiento) y no hay control
			_knockback_timer -= delta
			body.velocity.x = lerpf(body.velocity.x, 0.0, clampf(3.0 * delta, 0.0, 1.0))
		else:
			var weight := acceleration if desired_direction.x != 0.0 else friction
			var t := clampf(weight * delta, 0.0, 1.0)
			body.velocity.x = lerpf(body.velocity.x, desired_direction.x * max_speed * combat_multiplier * control_scale, t)

		if not body.is_on_floor() and not gravity_paused:
			body.velocity.y += gravity * delta
	else:
		var weight := acceleration if desired_direction != Vector2.ZERO else friction
		var t := clampf(weight * delta, 0.0, 1.0)
		body.velocity = body.velocity.lerp(desired_direction * max_speed * combat_multiplier, t)
	# --- EMPUJE DE CINTAS TRANSPORTADORAS ---
	if body.is_on_floor():
		for i in body.get_slide_collision_count():
			var collision := body.get_slide_collision(i)
			# Comprueba que la colisión sea por debajo (suelo) y no contra una pared lateral
			if collision.get_normal().y < -0.7:
				var collider := collision.get_collider()
				if collider is TileMapLayer:
					if collider.name == "CorredoraDerecha":
						body.velocity.x += conveyor_speed
						break
					elif collider.name == "CorredoraIzquierda":
						body.velocity.x -= conveyor_speed
						break
	# ----------------------------------------
	body.move_and_slide()

	# Polvo al aterrizar
	var on_floor := body.is_on_floor()
	if on_floor and not _was_on_floor and use_gravity:
		_spawn_dust()
	_was_on_floor = on_floor


func _spawn_dust() -> void:
	ParticleFX.burst(self, ParticleFX.Kind.DUST, _feet_position())


## Punto inferior de la colisión del cuerpo (o su origen si no tiene forma rectangular).
func _feet_position() -> Vector2:
	for child in body.get_children():
		var collision := child as CollisionShape2D
		if collision and collision.shape is RectangleShape2D:
			var half_height := (collision.shape as RectangleShape2D).size.y * 0.5
			return collision.global_position + Vector2(0.0, half_height)
	return body.global_position
