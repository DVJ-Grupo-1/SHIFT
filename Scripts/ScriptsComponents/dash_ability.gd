class_name DashAbility
extends HostAbility
## Embestida: el cuerpo sale disparado en línea recta hacia el cursor. Es la
## versión para el jugador del picado con el que ataca el dron eléctrico.

## Velocidad de la embestida, en px/s. Si el cuerpo tiene picado propio
## (DronFollowState), se ignora: velocidad, duración y espera se copian de él,
## para que embista igual poseído que por su cuenta.
@export var speed: float = 288.0
## Lanza también el ataque del cuerpo al embestir. Desactivado: la descarga del
## dron se carga aparte con el clic izquierdo (y se puede cargar mientras embiste).
@export var attack_on_use: bool = false

## Rozamiento por segundo con que VelocityComponent frena a un cuerpo en retroceso.
const KNOCKBACK_FRICTION := 3.0

var _trail: CPUParticles2D
var _mover: VelocityComponent
var _direction: Vector2 = Vector2.ZERO
## Velocidad de la embestida sin el rozamiento del retroceso.
var _velocity: Vector2 = Vector2.ZERO


func _init() -> void:
	ability_name = "EMBESTIDA"
	duration = 0.45
	cooldown = 1.4


func _ready() -> void:
	_match_own_swoop()


## Copia de la embestida que hace el cuerpo cuando lo lleva la IA: su velocidad
## (velocidad máxima × multiplicador), su longitud y su espera.
func _match_own_swoop() -> void:
	var body := get_parent()
	if body == null:
		return
	var swoop: DronFollowState = null
	for node in body.find_children("*", "Node", true, false):
		if node is DronFollowState:
			swoop = node
			break
	for child in body.get_children():
		if child is VelocityComponent:
			_mover = child
			break
	if swoop == null or _mover == null or swoop.swoop_trigger <= 0.0:
		return
	speed = _mover.max_speed * swoop.swoop_speed
	duration = swoop.swoop_distance / maxf(speed, 1.0)
	cooldown = swoop.swoop_cooldown


func _activate(direction: Vector2) -> void:
	var body := get_parent() as CharacterBody2D
	if body == null:
		return
	_direction = direction.normalized()
	_velocity = body.velocity
	# El retroceso suspende el control mientras dura; la velocidad la lleva _drive()
	Knockback.apply(body, body.velocity, duration)
	_drive(get_physics_process_delta_time())
	ParticleFX.burst(self, ParticleFX.Kind.DASH, body.global_position, direction, ParticleFX.PLAYER_COLOR)
	Sfx.play(self, Sfx.Id.DRONE_WHOOSH, body.global_position)
	_trail = ParticleFX.emitter(ParticleFX.Kind.TRAIL, ParticleFX.PLAYER_COLOR)
	body.add_child(_trail)
	if attack_on_use:
		for child in body.get_children():
			if child is MeleeAttackComponent:
				child.try_attack(direction)
				break


func _physics_process(delta: float) -> void:
	super(delta)
	if is_active():
		_drive(delta)


## Acelera hacia la velocidad de embestida igual que el picado de la IA (misma
## aceleración del cuerpo) y la mantiene: el retroceso por sí solo la iría frenando.
func _drive(delta: float) -> void:
	var body := get_parent() as CharacterBody2D
	if body == null:
		return
	var acceleration := _mover.acceleration if _mover else 15.0
	_velocity = _velocity.lerp(_direction * speed, clampf(acceleration * delta, 0.0, 1.0))
	# VelocityComponent frenará esto un poco antes de mover: se compensa de antemano
	var kept := 1.0 - clampf(KNOCKBACK_FRICTION * delta, 0.0, 0.9)
	var damps_y := _mover == null or not _mover.use_gravity
	body.velocity = Vector2(_velocity.x / kept, _velocity.y / kept if damps_y else _velocity.y)


func _finish() -> void:
	ParticleFX.fade_out(_trail)
	_trail = null
