class_name FlyingAnimationComponent
extends AnimationComponent
@export var turn_speed: float = 10.0 # Velocidad de giro del cañón (sube el valor si lo quieres instantáneo)
@export var state_machine: StateMachine
@export_group("Drone Hover Effect")
@export var hover_amplitude: float = 4.0   # Píxeles que sube y baja
@export var hover_speed: float = 4.5       # Velocidad de la oscilación
@export var max_tilt_degrees: float = 10.0 # Inclinación al avanzar (pon 0 si no quieres que rote)

var base_sprite_pos: Vector2
var hover_time: float = 0.0

func _ready() -> void:
	super._ready()
	# Fase aleatoria para que varios drones en pantalla no floten sincronizados como robots
	hover_time = randf() * TAU
	if sprite:
		base_sprite_pos = sprite.position

func _process(delta: float) -> void:
	if not sprite or not velocity_comp or not velocity_comp.body:
		return

	var is_dead := health_comp != null and health_comp.is_dead

	# 1. Levitación continua. Al morir se queda tal cual estaba: ni flota ni se
	# endereza, la animación de muerte se ve con la orientación que tenía
	if is_dead:
		return
	hover_time += delta * hover_speed
	sprite.position.y = base_sprite_pos.y + sin(hover_time) * hover_amplitude

	var vel := velocity_comp.body.velocity

	# 2. Inclinación aerodinámica suave hacia la dirección de vuelo. No se aplica
	# mientras apunta (persiguiendo o con el jugador dentro): ahí la rotación del
	# sprite la lleva aim_at(), y la inclinación lo desviaba del cursor.
	if not _is_aiming():
		sprite.flip_v = false
		var speed_ratio := clampf(vel.x / maxf(velocity_comp.max_speed, 1.0), -1.0, 1.0)
		var target_tilt := speed_ratio * max_tilt_degrees
		sprite.rotation_degrees = lerpf(sprite.rotation_degrees, target_tilt, clampf(10.0 * delta, 0.0, 1.0))

	if is_locked or is_attack_locked:
		return

	# 3. Voltear sprite según la dirección horizontal
	if absf(vel.x)  > 5.0 and not look_at_player:
		sprite.flip_h = vel.x < 0.0
		
	# 4. Reproducir 'fly' al moverse (si no existe esa animación, usa 'idle' automáticamente)
	if vel.length() > 15.0 and sprite.sprite_frames and sprite.sprite_frames.has_animation("fly"):
		_play_safe("fly")
	else:
		_play_safe("idle")
		
## ¿Lleva la rotación del sprite el apuntado (y no la inclinación de vuelo)?
func _is_aiming() -> bool:
	if not look_at_player or not is_instance_valid(state_machine) or state_machine.current_state == null:
		return false
	var state_name := state_machine.current_state.name
	return state_name == &"FollowState" or state_name == &"PossessedState"


## Gira el sprite para que su boca (dibujada mirando a la derecha) apunte a
## [param direction]. Apuntando hacia la izquierda se voltea en vertical para
## no quedar boca abajo, y la boca de disparo se voltea con él.
func aim_at(direction: Vector2, delta: float = 1.0) -> void:
	if not sprite or direction == Vector2.ZERO:
		return
	sprite.flip_h = false
	sprite.rotation = lerp_angle(sprite.rotation, direction.angle(), minf(turn_speed * delta, 1.0))
	var upside_down := absf(angle_difference(0.0, sprite.rotation)) > PI * 0.5
	sprite.flip_v = upside_down
	for child in sprite.get_children():
		if child is Marker2D:
			child.position.y = absf(child.position.y) * (1.0 if upside_down else -1.0)
