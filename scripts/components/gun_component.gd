class_name GunComponent
extends Node2D

@export var gun_sprite: AnimatedSprite2D
@export var muzzle: Marker2D
@export var attack_comp: MeleeAttackComponent
@export var vision_node: VisionNode      # Opcional: si lo asignas, solo apunta cuando ve al jugador
@export var state_machine: StateMachine  # Opcional: para apuntar al ratón al poseer al enemigo

var _player: Node2D
var _base_offset_x: float
var _base_muzzle_y: float

func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as Node2D
	_base_offset_x = absf(position.x)
	if muzzle:
		_base_muzzle_y = absf(muzzle.position.y)

	if attack_comp:
		attack_comp.attack_started.connect(_on_attack_started)

	var health := get_parent().get_node_or_null("HealthComponent") as HealthComponent
	if health:
		health.died.connect(_on_died)

	if gun_sprite:
		gun_sprite.animation_finished.connect(_on_gun_animation_finished)
		if gun_sprite.sprite_frames and gun_sprite.sprite_frames.has_animation("idle"):
			gun_sprite.play("idle")

func _process(_delta: float) -> void:
	var aim_dir := _get_aim_direction()
	if aim_dir == Vector2.ZERO:
		return

	var looking_left := aim_dir.x < 0.0

	# 1. Cambia la pistola de hombro (izquierda/derecha) manteniendo la distancia al cuerpo
	position.x = -_base_offset_x if looking_left else _base_offset_x

	# 2. Gira la pistola y el Muzzle exactamente hacia el objetivo
	rotation = aim_dir.angle()

	# 3. Evita que la pistola quede boca abajo al apuntar hacia la izquierda
	if gun_sprite:
		gun_sprite.flip_v = looking_left
	if muzzle:
		muzzle.position.y = _base_muzzle_y if looking_left else -_base_muzzle_y

func _get_aim_direction() -> Vector2:
	# Si el jugador está poseyendo a este enemigo, apunta al cursor
	if state_machine and state_machine.current_state is PossessedState:
		return get_global_mouse_position() - global_position

	# Si es controlado por la IA, apunta al jugador (si lo ve o si no hay VisionNode)
	if is_instance_valid(_player):
		if not vision_node or vision_node.can_see_target(_player):
			return _player.global_position - global_position

	# En reposo sin ver al jugador, apunta hacia donde mira el robot
	if vision_node:
		return Vector2.RIGHT.rotated(vision_node.facing_angle)
	var body_sprite := get_parent().get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
	if body_sprite:
		return Vector2.LEFT if body_sprite.flip_h else Vector2.RIGHT
	return Vector2.LEFT if position.x < 0.0 else Vector2.RIGHT

## Al morir se le cae el arma: sale despedida hacia donde apuntaba y un poco
## hacia arriba, y queda tirada en el suelo aunque el cuerpo ya haya desaparecido.
func _on_died() -> void:
	set_process(false)
	if not gun_sprite:
		return
	if gun_sprite.sprite_frames and gun_sprite.sprite_frames.has_animation("idle"):
		gun_sprite.play("idle")
	var side := -1.0 if gun_sprite.flip_v else 1.0
	var push := Vector2(side * randf_range(40.0, 90.0), -randf_range(130.0, 190.0))
	var body := get_parent() as CharacterBody2D
	if body:
		push.x += body.velocity.x * 0.4
	DroppedWeapon.drop(gun_sprite, push)
	gun_sprite = null


func _on_attack_started(_direction: Vector2) -> void:
	if not gun_sprite or not gun_sprite.sprite_frames:
		return
	if gun_sprite.sprite_frames.has_animation("shoot"):
		gun_sprite.sprite_frames.set_animation_loop("shoot", false)
		gun_sprite.stop()
		gun_sprite.frame = 0
		gun_sprite.play("shoot")

func _on_gun_animation_finished() -> void:
	if gun_sprite and gun_sprite.animation == "shoot":
		if gun_sprite.sprite_frames.has_animation("idle"):
			gun_sprite.play("idle")
