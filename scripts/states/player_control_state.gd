class_name PlayerControlState
extends State

@export var velocity_component: VelocityComponentProta
## Sprite con las animaciones del protagonista. Si no se asigna en la escena,
## se usa el primer AnimatedSprite2D del cuerpo.
@export var animated_sprite: AnimatedSprite2D

var _was_in_air: bool = false
var _is_landing: bool = false

func enter(_msg: Dictionary = {}) -> void:
	_was_in_air = false
	_is_landing = false
	if animated_sprite == null and velocity_component and velocity_component.body:
		for child in velocity_component.body.get_children():
			if child is AnimatedSprite2D:
				animated_sprite = child
				break
	if animated_sprite:
		if not animated_sprite.animation_finished.is_connected(_on_animation_finished):
			animated_sprite.animation_finished.connect(_on_animation_finished)
		animated_sprite.play("Idle")


func exit() -> void:
	var possession := PossessionComponent.of(velocity_component.body) if velocity_component else null
	if possession:
		possession.end_aim()
	if velocity_component:
		velocity_component.stop()
	if animated_sprite and animated_sprite.animation_finished.is_connected(_on_animation_finished):
		animated_sprite.animation_finished.disconnect(_on_animation_finished)


func physics_update(_delta: float) -> void:
	if not velocity_component or not velocity_component.body:
		return

	var body := velocity_component.body
	var dir_x := Input.get_axis("izquierda", "derecha")
	velocity_component.set_direction(Vector2(dir_x, 0.0))

	if Input.is_action_just_pressed("saltar"):
		velocity_component.jump()
	elif Input.is_action_just_released("saltar"):
		velocity_component.release_jump()

	# Bajar de una plataforma atravesable; mantenido, baja también las siguientes
	if Input.is_action_pressed("abajo"):
		OneWayPlatforms.drop_through(body)

	_update_animations(body, dir_x)

	# Salto de posesión: mantener la tecla apunta a cámara lenta; al soltarla (o al
	# agotarse el tiempo) sale disparado hacia el cursor.
	var possession := PossessionComponent.of(body)
	if possession == null:
		return
	if Input.is_action_just_pressed("poseer"):
		possession.begin_aim()
	if possession.should_release_aim():
		possession.end_aim()
		state_machine.transition_to("PossessDashState")


func _update_animations(body: CharacterBody2D, dir_x: float) -> void:
	if not animated_sprite:
		return

	# Orientación horizontal del sprite
	if dir_x < 0.0:
		animated_sprite.flip_h = true
	elif dir_x > 0.0:
		animated_sprite.flip_h = false

	# 1. En el aire: sube (SaltoArriba) o cae (SaltoAbajo, incluso sin haber saltado)
	if not body.is_on_floor():
		_was_in_air = true
		_is_landing = false
		if body.velocity.y < 0.0:
			_play_if_not_current("SaltoArriba")
		else:
			_play_if_not_current("SaltoAbajo")
		return

	# 2. Justo al tocar el suelo tras caer
	if _was_in_air:
		_was_in_air = false
		_is_landing = true
		animated_sprite.play("Aterrizar")
		return

	# 3. En el suelo: si empieza a andar interrumpe aterrizaje para responder rápido
	if absf(dir_x) > 0.01:
		_is_landing = false
		_play_if_not_current("Andar")
	elif not _is_landing:
		_play_if_not_current("Idle")

func _play_if_not_current(anim_name: String) -> void:
	if animated_sprite.animation != anim_name:
		animated_sprite.play(anim_name)

func _on_animation_finished() -> void:
	if animated_sprite.animation == "Aterrizar":
		_is_landing = false
