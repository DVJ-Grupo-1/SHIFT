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

	# 1. Levitación continua (se detiene al morir para que no flote durante la animación de muerte)
	if not is_dead:
		hover_time += delta * hover_speed
		sprite.position.y = base_sprite_pos.y + sin(hover_time) * hover_amplitude
	else:
		sprite.position = base_sprite_pos
		sprite.rotation_degrees = 0.0
		return

	var vel := velocity_comp.body.velocity

	# 2. Inclinación aerodinámica suave hacia la dirección de vuelo
	if not is_instance_valid(state_machine):
		return
	
	var is_following := state_machine.current_state != null and state_machine.current_state.name == "FollowState"
	if not is_following or not look_at_player:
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
		
func aim_at(direction: Vector2, delta: float = 1.0) -> void:
	if not sprite or direction == Vector2.ZERO:
		return
	sprite.flip_h = false
	sprite.rotation = lerp_angle(sprite.rotation, direction.angle(), minf(turn_speed * delta, 1.0))
