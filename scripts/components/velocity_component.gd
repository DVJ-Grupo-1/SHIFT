class_name VelocityComponent
extends Node

@export var body: CharacterBody2D
@export var max_speed: float = 40.0
@export var acceleration: float = 15.0
@export var friction: float = 20.0
## Empuje de las cintas transportadoras sobre este cuerpo.
@export var conveyor_speed: float = Conveyor.DEFAULT_SPEED

@export_group("Gravity & Jump")
@export var use_gravity: bool = true # True = Terrestre | False = Volador
@export var gravity: float = 980.0
@export var jump_velocity: float = -380.0
## Factor de velocidad vertical al soltar la tecla de salto mientras sube (0.7071 ≈ mitad de altura con toque corto).
@export_range(0.1, 1.0) var jump_release_scale: float = 0.7071

var desired_direction: Vector2 = Vector2.ZERO
var speed_multiplier: float = 1.0
## Bonus de velocidad en modo alarma (lo escribe AlertDirector). Se multiplica con speed_multiplier.
var combat_multiplier: float = 1.0
## Freno mientras se carga un ataque (1 = sin freno). En el suelo, o volando,
## reduce la velocidad a esa fracción; en el aire reduce solo la influencia del
## control lateral: la inercia que ya lleva el cuerpo se conserva entera.
var charge_slow: float = 1.0
## Tiempo restante de retroceso: mientras dure, no obedece a desired_direction.
var _knockback_timer: float = 0.0
## Empuje horizontal de un retroceso de disparo: se suma al control (que sigue
## respondiendo) y se va apagando solo.
var _recoil_x: float = 0.0
## Velocidad horizontal que lleva puesta por una cinta transportadora.
var _carry_x: float = 0.0

## Segundos^-1 a los que se apaga el empuje horizontal de un retroceso. En el
## suelo es una patada seca que el rozamiento frena enseguida; en el aire no hay
## dónde agarrarse y el empujón se lleva puesto casi entero.
const RECOIL_DECAY_FLOOR := 16.0
const RECOIL_DECAY_AIR := 1.5

func set_direction(direction: Vector2) -> void:
	desired_direction = direction.normalized()

func stop() -> void:
	desired_direction = Vector2.ZERO

func jump() -> void:
	if is_bound():
		return
	if body and use_gravity and body.is_on_floor():
		body.velocity.y = jump_velocity


func release_jump() -> void:
	if body and use_gravity and body.velocity.y < 0.0:
		body.velocity.y *= jump_release_scale


## Meta que ata a un enemigo a su plataforma (los guardias: `G` en los mapas):
## ni salta ni se sale por el borde. Poseído por el jugador, se mueve libre.
const BOUND_META := &"platform_bound"
## Píxeles por delante del cuerpo en los que tiene que seguir habiendo suelo.
const BOUND_REACH := 10.0


func is_bound() -> bool:
	if body == null or not body.has_meta(BOUND_META):
		return false
	var possession := PossessionComponent.find(body)
	return possession == null or possession.current_host != body


## ¿Se acaba el suelo justo delante, yendo hacia [param side]?
func _ledge_ahead(side: float) -> bool:
	var ahead := body.global_transform.translated(Vector2(side * BOUND_REACH, 0.0))
	return not body.test_move(ahead, Vector2(0.0, 14.0))

func apply_impulse(impulse: Vector2) -> void:
	if body:
		body.velocity += impulse


## Retroceso de un disparo: empuja sin quitar el control. La parte vertical es
## un impulso normal; la horizontal se mantiene un momento aunque se esté andando.
## Velocidad del cuerpo sin el empujón del retroceso: hacia dónde va por su pie.
func own_velocity() -> Vector2:
	if not body:
		return Vector2.ZERO
	# Sin el arrastre de la cinta: llevado por una, ni se gira ni «corre»
	return Vector2(body.velocity.x - _recoil_x - _carry_x, body.velocity.y)


func add_recoil(impulse: Vector2) -> void:
	if not body:
		return
	if use_gravity:
		# Hacia abajo con los pies en el suelo no hay adónde ir
		if not (impulse.y > 0.0 and body.is_on_floor()):
			body.velocity.y += impulse.y
		body.velocity.x += impulse.x
		_recoil_x += impulse.x
	else:
		body.velocity += impulse


## Retroceso: fija la velocidad y suspende el control durante [param duration] segundos.
func apply_knockback(impulse: Vector2, duration: float = 0.22) -> void:
	if body:
		body.velocity = impulse
		_knockback_timer = duration
		_recoil_x = 0.0

## Arrastre de la cinta que pisa. Los que vuelan no pisan nada: si rozaban una
## cinta se llevaban el empujón puesto y, al no tocar nunca suelo que los
## frenase, lo arrastraban el resto del nivel.
func _conveyor_carry(delta: float) -> float:
	if not use_gravity:
		return 0.0
	return Conveyor.carry(body, _carry_x, conveyor_speed, delta)


func _physics_process(delta: float) -> void:
	if not body:
		return
	# El arrastre de la cinta va aparte de la velocidad propia: se quita aquí, se
	# actualiza abajo y se vuelve a sumar, así el rozamiento no se lo come.
	# Si una pared lo ha parado, ese arrastre ya no está en la velocidad
	if body.is_on_wall() and body.get_wall_normal().x * _carry_x < 0.0:
		_carry_x = 0.0
	body.velocity.x -= _carry_x

	var effective_speed := max_speed * speed_multiplier * combat_multiplier
	var weight := acceleration if desired_direction != Vector2.ZERO else friction
	var t := clampf(weight * delta, 0.0, 1.0)

	if _knockback_timer > 0.0:
		# En retroceso: conserva el empujón (con un poco de rozamiento) en vez de frenar en seco
		_knockback_timer -= delta
		body.velocity.x = lerpf(body.velocity.x, 0.0, clampf(3.0 * delta, 0.0, 1.0))
		if use_gravity:
			if not body.is_on_floor():
				body.velocity.y += gravity * delta
		else:
			body.velocity.y = lerpf(body.velocity.y, 0.0, clampf(3.0 * delta, 0.0, 1.0))
		_carry_x = _conveyor_carry(delta)
		body.velocity.x += _carry_x
		StepClimb.move(body)
		return

	if use_gravity:
		# Terrestre: suaviza solo X, aplica gravedad en Y. El empuje de un retroceso
		# va aparte: se quita antes de aplicar el control y se vuelve a sumar después.
		if body.is_on_wall():
			_recoil_x = 0.0
		var own_vx := body.velocity.x - _recoil_x
		if body.is_on_floor() or charge_slow >= 1.0:
			own_vx = lerpf(own_vx, desired_direction.x * effective_speed * charge_slow, t)
		elif desired_direction.x != 0.0:
			# Cargando en el aire: menos control, pero sin frenar la inercia
			own_vx = lerpf(own_vx, desired_direction.x * effective_speed, t * charge_slow)
		# Un guardia no pisa fuera de su plataforma
		if own_vx != 0.0 and body.is_on_floor() and is_bound() and _ledge_ahead(signf(own_vx)):
			own_vx = 0.0
		var decay := RECOIL_DECAY_FLOOR if body.is_on_floor() else RECOIL_DECAY_AIR
		_recoil_x *= exp(-decay * delta)
		if absf(_recoil_x) < 4.0:
			_recoil_x = 0.0
		body.velocity.x = own_vx + _recoil_x
		if not body.is_on_floor():
			body.velocity.y += gravity * delta
	else:
		# Volador: movimiento libre en 2D
		var target_velocity := desired_direction * effective_speed * charge_slow
		body.velocity = body.velocity.lerp(target_velocity, t)

	# Las cintas transportadoras empujan también a los robots que las pisan
	_carry_x = _conveyor_carry(delta)
	body.velocity.x += _carry_x
	StepClimb.move(body)
