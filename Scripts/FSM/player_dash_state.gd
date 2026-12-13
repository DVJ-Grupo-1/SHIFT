class_name PossessDashState
extends State

@export var body: CharacterBody2D
@export var velocity_component: VelocityComponentProta
@export var possession_comp: PossessionComponent
@export var hurtbox: HurtboxComponent
@export var dash_speed: float = 520.0
@export var dash_duration: float = 0.22

var dash_timer: float = 0.0
var floor_grace_timer: float = 0.08 # Evita cancelar el salto en el primer frame al despegar del suelo
var _trail: CPUParticles2D

func enter(_msg: Dictionary = {}) -> void:
	if not body or not velocity_component or not possession_comp or not hurtbox:
		return

	dash_timer = dash_duration
	floor_grace_timer = 0.08
	hurtbox.set_deferred("monitorable", false)
	hurtbox.set_deferred("monitoring", false)

	# Calcular vector hacia el cursor e impulsar
	var dir_to_cursor := (body.get_global_mouse_position() - body.global_position).normalized()
	if dir_to_cursor == Vector2.ZERO:
		dir_to_cursor = Vector2.UP

	velocity_component.gravity_paused = true
	velocity_component.set_direction(dir_to_cursor)
	velocity_component.launch(dir_to_cursor * dash_speed)

	# Estallido de arranque y estela mientras dura la búsqueda de huésped
	ParticleFX.burst(self, ParticleFX.Kind.DASH, body.global_position, dir_to_cursor, ParticleFX.PLAYER_COLOR)
	_trail = ParticleFX.emitter(ParticleFX.Kind.TRAIL, ParticleFX.PLAYER_COLOR)
	body.add_child(_trail)

	# Activar detección de enemigos
	if not possession_comp.possessed_enemy.is_connected(_on_possessed_enemy):
		possession_comp.possessed_enemy.connect(_on_possessed_enemy)
	possession_comp.start_seeking()

func physics_update(delta: float) -> void:
	if not body or not velocity_component:
		return

	floor_grace_timer -= delta

	# Fase 1: Impulso recto rápido
	if dash_timer > 0.0:
		dash_timer -= delta
		if dash_timer <= 0.0:
			# Fase 2: Vuelve la gravedad, pero sigue buscando enemigo hasta tocar el suelo
			velocity_component.gravity_paused = false
			velocity_component.stop()

	# Si toca el suelo sin haber poseído a nadie, vuelve al control normal
	if floor_grace_timer <= 0.0 and body.is_on_floor():
		state_machine.transition_to("PlayerControlState")

func exit() -> void:
	ParticleFX.fade_out(_trail)
	_trail = null
	if velocity_component:
		velocity_component.gravity_paused = false
		velocity_component.stop()
	if possession_comp:
		possession_comp.stop_seeking()
		if possession_comp.possessed_enemy.is_connected(_on_possessed_enemy):
			possession_comp.possessed_enemy.disconnect(_on_possessed_enemy)
	if hurtbox:
		hurtbox.set_deferred("monitorable", true)
		hurtbox.set_deferred("monitoring", true)

func _on_possessed_enemy(_enemy: CharacterBody2D) -> void:
	state_machine.transition_to("DormantState", {"host": _enemy})
