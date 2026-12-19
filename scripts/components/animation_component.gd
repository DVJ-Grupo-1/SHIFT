class_name AnimationComponent
extends Node

@export var sprite: AnimatedSprite2D
@export var velocity_comp: VelocityComponent
@export var health_comp: HealthComponent
@export var attack_comp: MeleeAttackComponent
@export var look_at_player: bool = false

var is_locked: bool = false
## Fuerza hacia dónde mira el sprite (-1 izquierda, 1 derecha, 0 = según se mueva).
## Lo usan los enemigos que retroceden o se mueven de lado sin dejar de encarar al jugador.
var facing_lock: float = 0.0
## Píxeles que recorre a pie entre paso y paso (sonido). 0 = no suena al andar.
@export var footstep_distance: float = 0.0
var _step_left: float = 0.0
var is_attack_locked: bool = false
var _one_shot_token: int = 0


func _ready() -> void:
	if health_comp:
		health_comp.damaged.connect(_on_damaged)
		health_comp.died.connect(_on_died)
	if attack_comp:
		attack_comp.attack_started.connect(_on_attack_started)
		attack_comp.attack_finished.connect(_on_attack_finished)

func _process(delta: float) -> void:
	if not sprite or not velocity_comp or not velocity_comp.body:
		return
	if is_locked or is_attack_locked or (health_comp and health_comp.is_dead):
		return
	var body := velocity_comp.body
	# Sin el retroceso del disparo: un empujón hacia atrás no le hace darse la vuelta
	var vel: Vector2 = velocity_comp.own_velocity() if velocity_comp.has_method("own_velocity") else body.velocity

	if footstep_distance > 0.0 and body.is_on_floor() and absf(vel.x) > 10.0:
		_step_left -= absf(vel.x) * delta
		if _step_left <= 0.0:
			_step_left = footstep_distance
			Sfx.play(self, Sfx.Id.STEP, body.global_position)

	if facing_lock != 0.0:
		sprite.flip_h = facing_lock < 0.0
	elif absf(vel.x) > 5.0:
		sprite.flip_h = vel.x < 0.0

	if velocity_comp.use_gravity and not body.is_on_floor():
		if vel.y < 0.0:
			_play_safe("jump")
		else:
			_play_safe("fall")
	elif absf(vel.x) > 10.0:
		_play_safe("run")
	else:
		_play_safe("idle")

## Orienta el sprite hacia una dirección. Solo lo implementan los enemigos que apuntan.
func aim_at(_direction: Vector2, _delta: float = 1.0) -> void:
	pass

func _on_attack_started(direction: Vector2) -> void:
	if health_comp and health_comp.is_dead:
		return
	# Orienta el sprite hacia el golpe aunque el enemigo esté quieto al atacar

	if sprite and direction.x != 0.0 and not look_at_player:
		sprite.flip_h = direction.x < 0.0

	# Usa la misma ventana de is_attacking (attack_started -> attack_finished)
	is_attack_locked = true
	if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("attack"):
		sprite.sprite_frames.set_animation_loop("attack", false)
		sprite.stop()
		sprite.frame = 0
		sprite.play("attack")

func _on_attack_finished() -> void:
	is_attack_locked = false

func _on_damaged(_amount: float) -> void:
	if health_comp and health_comp.is_dead:
		return
	_play_one_shot("hurt")

func _on_died() -> void:
	_one_shot_token += 1
	is_locked = true
	is_attack_locked = false
	_play_safe("death")

func _play_one_shot(anim_name: String) -> void:
	if not sprite or not sprite.sprite_frames or not sprite.sprite_frames.has_animation(anim_name):
		return
	_one_shot_token += 1
	var token := _one_shot_token
	is_locked = true
	sprite.sprite_frames.set_animation_loop(anim_name, false)
	sprite.stop()
	sprite.frame = 0
	sprite.play(anim_name)
	await sprite.animation_finished
	if not is_inside_tree() or token != _one_shot_token:
		return
	if not health_comp or not health_comp.is_dead:
		is_locked = false

func _play_safe(anim_name: String) -> void:
	if not sprite or not sprite.sprite_frames:
		return
	if sprite.sprite_frames.has_animation(anim_name) and sprite.animation != anim_name:
		sprite.play(anim_name)
