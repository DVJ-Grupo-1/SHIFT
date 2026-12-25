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
## Factor de velocidad vertical al soltar la tecla de salto mientras sube (0.7071 ≈ mitad de altura con toque corto).
@export_range(0.1, 1.0) var jump_release_scale: float = 0.7071

var desired_direction: Vector2 = Vector2.ZERO
var jumps_remaining: int = 2
var gravity_paused: bool = false
## Bonus de velocidad en modo alarma (lo escribe AlertDirector).
var combat_multiplier: float = 1.0
## Fracción del control lateral disponible (1 = normal). El salto de posesión la
## baja mientras cae, para que solo se pueda corregir un poco la trayectoria.
var control_scale: float = 1.0
## Impulso del salto de posesión: la velocidad no se toca (ni control, ni
## rozamiento, ni gravedad), así el salto mide lo mismo en cualquier dirección.
var velocity_locked: bool = false
## Tras el impulso conserva la inercia horizontal en vez de frenar en seco: en
## el aire apenas se pierde y al tocar suelo se apaga en un momento. Se
## desactiva solo cuando el cuerpo ya va a su velocidad normal.
var keep_momentum: bool = false
var _momentum_floor_time: float = 0.0
var _was_on_floor: bool = true

## Rozamiento (s^-1) de la inercia conservada, en el aire y en el suelo.
const MOMENTUM_AIR_DRAG := 1.0
const MOMENTUM_FLOOR_DRAG := 5.0
## Segundos en el suelo tras los que la inercia deja de conservarse.
const MOMENTUM_FLOOR_TIME := 0.3
## Tiempo restante de retroceso: mientras dure, no obedece a desired_direction.
var _knockback_timer: float = 0.0
## Velocidad horizontal que lleva puesta por una cinta transportadora.
var _carry_x: float = 0.0

func set_direction(direction: Vector2) -> void:
	desired_direction = direction.normalized()

func stop() -> void:
	desired_direction = Vector2.ZERO

func jump() -> void:
	if body and use_gravity and jumps_remaining > 0:
		# En el aire (doble salto) el virus se impulsa con sus propios bits
		var prota := body as Prota
		var airborne := not body.is_on_floor()
		body.velocity.y = jump_velocity
		jumps_remaining -= 1
		Sfx.play(self, Sfx.Id.DOUBLE_JUMP if airborne else Sfx.Id.JUMP, body.global_position)
		if airborne and prota and prota.swarm:
			prota.swarm.thrust(Vector2.DOWN)
		else:
			_spawn_dust()


func release_jump() -> void:
	if body and use_gravity and not gravity_paused and not velocity_locked and body.velocity.y < 0.0:
		body.velocity.y *= jump_release_scale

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
	# El arrastre de la cinta va aparte de la velocidad propia: se quita aquí, se
	# actualiza abajo y se vuelve a sumar, así el rozamiento no se lo come.
	# Si una pared lo ha parado, ese arrastre ya no está en la velocidad
	if body.is_on_wall() and body.get_wall_normal().x * _carry_x < 0.0:
		_carry_x = 0.0
	body.velocity.x -= _carry_x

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
		elif velocity_locked:
			pass
		elif keep_momentum:
			_apply_momentum(delta)
		else:
			var weight := acceleration if desired_direction.x != 0.0 else friction
			var t := clampf(weight * delta, 0.0, 1.0)
			body.velocity.x = lerpf(body.velocity.x, desired_direction.x * max_speed * combat_multiplier * control_scale, t)

		if not body.is_on_floor() and not gravity_paused and not velocity_locked:
			body.velocity.y += gravity * delta
	else:
		var weight := acceleration if desired_direction != Vector2.ZERO else friction
		var t := clampf(weight * delta, 0.0, 1.0)
		body.velocity = body.velocity.lerp(desired_direction * max_speed * combat_multiplier, t)
	_carry_x = Conveyor.carry(body, _carry_x, conveyor_speed, delta)
	body.velocity.x += _carry_x
	StepClimb.move(body)

	# Polvo al aterrizar
	var on_floor := body.is_on_floor()
	if on_floor and not _was_on_floor and use_gravity:
		_spawn_dust()
	_was_on_floor = on_floor


## Movimiento lateral conservando la inercia de un salto de posesión: lo que
## exceda de la velocidad normal se pierde poco a poco, no de golpe.
func _apply_momentum(delta: float) -> void:
	var on_floor := body.is_on_floor()
	var top := max_speed * combat_multiplier
	var drag := MOMENTUM_FLOOR_DRAG if on_floor else MOMENTUM_AIR_DRAG
	var dir := desired_direction.x
	var vx := body.velocity.x
	var fast := absf(vx) > top
	if dir == 0.0:
		vx = lerpf(vx, 0.0, clampf(drag * delta, 0.0, 1.0))
	elif fast and signf(vx) == signf(dir):
		# Empujando a favor no se gana velocidad, pero tampoco se pierde tan deprisa
		vx = lerpf(vx, dir * top, clampf(drag * delta, 0.0, 1.0))
	else:
		# Corregir o frenar: en el aire con el poco control que deja el salto
		var rate := acceleration * top if on_floor else top * control_scale * 4.0
		vx = move_toward(vx, dir * top, rate * delta)
	body.velocity.x = vx

	if on_floor:
		_momentum_floor_time += delta
	if _momentum_floor_time >= MOMENTUM_FLOOR_TIME or (on_floor and absf(vx) <= top):
		keep_momentum = false
		_momentum_floor_time = 0.0


## Empieza a conservar la inercia horizontal que lleve el cuerpo ahora mismo.
func start_momentum() -> void:
	keep_momentum = true
	_momentum_floor_time = 0.0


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


## Velocidad del cuerpo por su propio pie, sin el arrastre de la cinta
## transportadora: llevado por una, ni se gira ni rueda.
func own_velocity() -> Vector2:
	if not body:
		return Vector2.ZERO
	return Vector2(body.velocity.x - _carry_x, body.velocity.y)
