class_name AnimationComponent
extends Node

@export var sprite: AnimatedSprite2D
@export var velocity_comp: VelocityComponent
@export var health_comp: HealthComponent
@export var attack_comp: MeleeAttackComponent # <--- NUEVO

var is_locked: bool = false

func _ready() -> void:
	if health_comp:
		health_comp.damaged.connect(_on_damaged)
		health_comp.died.connect(_on_died)
	if attack_comp:
		attack_comp.attack_started.connect(_on_attack_started) # <--- NUEVO

func _process(_delta: float) -> void:
	if not sprite or not velocity_comp or not velocity_comp.body or is_locked:
		return

	var body := velocity_comp.body
	var vel := body.velocity

	if absf(vel.x) > 5.0:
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

func _on_attack_started(direction: Vector2) -> void:
	if health_comp and health_comp.is_dead:
		return
	# Orienta el sprite hacia el golpe aunque el enemigo esté quieto al atacar
	if sprite and direction.x != 0.0:
		sprite.flip_h = direction.x < 0.0
	_play_one_shot("attack")

func _on_damaged(_amount: float) -> void:
	if health_comp and health_comp.is_dead:
		return
	_play_one_shot("hurt")

func _on_died() -> void:
	is_locked = true
	_play_safe("death")

func _play_one_shot(anim_name: String) -> void:
	if not sprite or not sprite.sprite_frames or not sprite.sprite_frames.has_animation(anim_name):
		return
	is_locked = true
	sprite.play(anim_name)
	await sprite.animation_finished
	# Comprueba que ninguna otra animación (como 'hurt' o 'death') haya interrumpido a esta
	if sprite.animation == anim_name and (not health_comp or not health_comp.is_dead):
		is_locked = false

func _play_safe(anim_name: String) -> void:
	if not sprite or not sprite.sprite_frames:
		return
	if sprite.sprite_frames.has_animation(anim_name) and sprite.animation != anim_name:
		sprite.play(anim_name)
