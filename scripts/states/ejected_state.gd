class_name EjectedState
extends State
## El huésped ha expulsado al jugador al agotarse el tiempo de posesión: sale
## despedido hacia arriba y a un lado y cae indefenso. Hasta tocar el suelo no
## puede saltar ni poseer, pero sí moverse a izquierda y derecha, y recibe daño.

## Impulso de salida: x hacia el lado elegido, y hacia arriba (negativo).
@export var launch: Vector2 = Vector2(150.0, -260.0)
## Segundos iniciales sin control lateral, para que el empujón se note.
@export var no_control_time: float = 0.25

var _body: CharacterBody2D
var _velocity: VelocityComponentProta
var _possession: PossessionComponent
var _floor_grace: float = 0.0


func enter(msg: Dictionary = {}) -> void:
	_body = state_machine.get_parent() as CharacterBody2D
	_possession = PossessionComponent.of(_body)
	for child in _body.get_children():
		if child is VelocityComponentProta:
			_velocity = child
	if _possession:
		_possession.dash_locked = true
	_floor_grace = 0.1 # no cuenta como aterrizaje el suelo del que despega
	if _velocity:
		var side: float = msg.get("side", 1.0)
		_velocity.gravity_paused = false
		_velocity.jumps_remaining = 0
		_velocity.apply_knockback(Vector2(launch.x * side, launch.y), no_control_time)
	ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, _body.global_position, Vector2.ZERO, UITheme.DANGER)
	Sfx.play(self, Sfx.Id.FORCED_EJECT, _body.global_position)
	if _body is Prota:
		(_body as Prota).play_animation(&"SaltoAbajo")


func physics_update(delta: float) -> void:
	if _velocity == null:
		state_machine.transition_to("PlayerControlState")
		return
	_velocity.jumps_remaining = 0
	_velocity.set_direction(Vector2(Input.get_axis("izquierda", "derecha"), 0.0))
	_floor_grace -= delta
	if _floor_grace <= 0.0 and _body.is_on_floor():
		state_machine.transition_to("PlayerControlState")


func exit() -> void:
	if _velocity:
		_velocity.stop()
	if _possession:
		_possession.dash_locked = false
		# El enfriamiento del salto de posesión empieza al tocar el suelo
		_possession.start_dash_cooldown()
