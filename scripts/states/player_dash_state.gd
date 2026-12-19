class_name PossessDashState
extends State

@export var body: CharacterBody2D
@export var velocity_component: VelocityComponentProta
@export var possession_comp: PossessionComponent
@export var hurtbox: HurtboxComponent
## Salto de posesión, en dos fases:
##  1. Impulso recto hacia el cursor, sin gravedad y a velocidad constante: recorre
##     lo mismo (dash_speed x dash_duration) apunte adonde apunte. Durante
##     [member invincible_time] el jugador es invencible.
##  2. Caída: vuelve la gravedad y el jugador es vulnerable. Conserva
##     [member momentum_kept] de la velocidad del impulso (no frena en seco). No
##     puede saltar, pero sí corregir un poco la trayectoria a los lados, y si
##     toca a un enemigo lo posee.
## Termina al poseer a alguien o al tocar el suelo una vez acabado el impulso.

@export var dash_speed: float = 620.0
## Segundos de impulso recto, sin gravedad.
@export var dash_duration: float = 0.25
## Fracción de la velocidad del impulso que conserva al acabar, en cualquier dirección.
@export_range(0.0, 1.0) var momentum_kept: float = 0.45
## Segundos de invencibilidad desde que empieza el salto.
@export var invincible_time: float = 0.25
## Control lateral durante la caída, como fracción de la velocidad normal a pie.
@export_range(0.0, 1.0) var air_control: float = 0.4

var dash_timer: float = 0.0
var floor_grace_timer: float = 0.08 # Evita cancelar el salto en el primer frame al despegar del suelo
var _invincible_left: float = 0.0
var _trail: CPUParticles2D
var _prota: Prota
## Un antivirus lo ha rechazado: ya no es una flecha, rebota deshecho.
var _bounced: bool = false

func enter(_msg: Dictionary = {}) -> void:
	if not body or not velocity_component or not possession_comp or not hurtbox:
		return

	dash_timer = dash_duration
	floor_grace_timer = 0.08
	possession_comp.is_dashing = true
	possession_comp.start_dash_cooldown()
	_invincible_left = invincible_time
	_set_vulnerable(_invincible_left <= 0.0)

	# Calcular vector hacia el cursor e impulsar
	# Misma referencia que la línea de apuntado: el ojo
	var aim_from := (body as Prota).aim_origin() if body is Prota else body.global_position
	var dir_to_cursor := (body.get_global_mouse_position() - aim_from).normalized()
	if dir_to_cursor == Vector2.ZERO:
		dir_to_cursor = Vector2.UP

	velocity_component.gravity_paused = true
	velocity_component.velocity_locked = true
	velocity_component.keep_momentum = false
	velocity_component.stop()
	velocity_component.launch(dir_to_cursor * dash_speed)
	# Se transforma en flecha y apunta hacia donde sale disparado
	_prota = body as Prota
	_bounced = false
	if _prota:
		_prota.play_animation(&"Poseer")
		_prota.aim_sprite(dir_to_cursor)

	# Estallido de arranque y estela mientras dura la búsqueda de huésped
	ParticleFX.burst(self, ParticleFX.Kind.DASH, body.global_position, dir_to_cursor, ParticleFX.PLAYER_COLOR)
	Sfx.play(self, Sfx.Id.DASH, body.global_position)
	_trail = ParticleFX.emitter(ParticleFX.Kind.TRAIL, ParticleFX.PLAYER_COLOR)
	body.add_child(_trail)

	# Activar detección de enemigos
	if not possession_comp.possessed_enemy.is_connected(_on_possessed_enemy):
		possession_comp.possessed_enemy.connect(_on_possessed_enemy)
	if not possession_comp.rejected.is_connected(_on_rejected):
		possession_comp.rejected.connect(_on_rejected)
	possession_comp.start_seeking()

func physics_update(delta: float) -> void:
	if not body or not velocity_component:
		return

	floor_grace_timer -= delta
	# La flecha sigue la trayectoria, también cuando la gravedad la curva
	if _prota and not _bounced:
		_prota.aim_sprite(body.velocity)

	if _invincible_left > 0.0:
		_invincible_left -= delta
		if _invincible_left <= 0.0:
			_set_vulnerable(true)

	# Fase 1: Impulso recto rápido
	if dash_timer > 0.0:
		dash_timer -= delta
		if dash_timer <= 0.0:
			# Fase 2: Vuelve la gravedad, pero sigue buscando enemigo hasta tocar el suelo
			_end_impulse()
	if dash_timer <= 0.0:
		# Cayendo: sin salto, solo un poco de control a los lados
		velocity_component.jumps_remaining = 0
		velocity_component.set_direction(Vector2(Input.get_axis("izquierda", "derecha"), 0.0))

	# Si toca el suelo sin haber poseído a nadie, vuelve al control normal. Durante
	# el impulso no: un salto a ras de suelo tiene que recorrer su distancia entera.
	if dash_timer <= 0.0 and floor_grace_timer <= 0.0 and body.is_on_floor():
		state_machine.transition_to("PlayerControlState")

## Acaba el impulso: vuelve la gravedad y se queda con parte de la velocidad.
func _end_impulse() -> void:
	velocity_component.gravity_paused = false
	velocity_component.control_scale = air_control
	if velocity_component.velocity_locked:
		velocity_component.velocity_locked = false
		body.velocity *= momentum_kept
		velocity_component.start_momentum()


func exit() -> void:
	ParticleFX.fade_out(_trail)
	_trail = null
	if _prota:
		_prota.level_sprite()
	if velocity_component:
		# Si el salto se corta a medio impulso (al poseer), no queda nada a medias
		velocity_component.velocity_locked = false
		velocity_component.gravity_paused = false
		velocity_component.control_scale = 1.0
		velocity_component.stop()
	if possession_comp:
		possession_comp.is_dashing = false
		possession_comp.stop_seeking()
		if possession_comp.rejected.is_connected(_on_rejected):
			possession_comp.rejected.disconnect(_on_rejected)
		if possession_comp.possessed_enemy.is_connected(_on_possessed_enemy):
			possession_comp.possessed_enemy.disconnect(_on_possessed_enemy)
	if hurtbox:
		hurtbox.set_deferred("monitorable", true)
		hurtbox.set_deferred("monitoring", true)

func _set_vulnerable(vulnerable: bool) -> void:
	hurtbox.set_deferred("monitorable", vulnerable)
	hurtbox.set_deferred("monitoring", vulnerable)


## Un antivirus ha rechazado el salto: rebota hacia atrás y cae.
func _on_rejected(_enemy: CharacterBody2D) -> void:
	dash_timer = 0.0
	_bounced = true
	if _prota:
		_prota.level_sprite()
		_prota.play_animation(&"DashColision")
	velocity_component.velocity_locked = false
	velocity_component.keep_momentum = false
	velocity_component.gravity_paused = false
	velocity_component.control_scale = air_control
	velocity_component.apply_knockback(Vector2(-signf(body.velocity.x) * 140.0, -160.0), 0.2)


func _on_possessed_enemy(_enemy: Node2D) -> void:
	state_machine.transition_to("DormantState", {"host": _enemy})
