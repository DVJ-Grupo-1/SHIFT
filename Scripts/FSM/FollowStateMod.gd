class_name FollowState
extends State
## Persecución terrestre. Mientras ve al jugador va a por él; al perderlo camina
## hasta el último punto donde lo vio, registra la zona un rato mirando a ambos
## lados y, si no lo encuentra, vuelve a vigilar.

@export var velocity_comp: VelocityComponent
@export var jump_sensor: JumpSensorComponent
@export var attack_comp: MeleeAttackComponent
@export var vision_node: VisionNode
@export var sprite: AnimatedSprite2D
@export var arrival_threshold: float = 16.0

@export_group("Search")
## Segundos que registra la zona del último avistamiento antes de rendirse.
@export var search_time: float = 3.5
## Cada cuánto se da la vuelta mientras registra.
@export var look_interval: float = 0.7
## Distancia que se aleja a cada lado del punto mientras registra.
@export var search_pace: float = 28.0
## Si lleva este tiempo bloqueado sin poder llegar al punto, registra donde esté.
@export var stuck_time: float = 0.8

var player: Node2D
var last_known_position: Vector2

var _searching: bool = false
var _search_timer: float = 0.0
var _look_timer: float = 0.0
var _stuck_timer: float = 0.0
var _search_dir: float = 1.0
var _search_origin_x: float = 0.0


func enter(_msg: Dictionary = {}) -> void:
	player = get_tree().get_first_node_in_group("player")
	if player:
		last_known_position = player.global_position
	_searching = false
	_stuck_timer = 0.0


func exit() -> void:
	if velocity_comp:
		velocity_comp.stop()
	if attack_comp:
		attack_comp.cancel_attack()


func physics_update(delta: float) -> void:
	if not velocity_comp or not velocity_comp.body:
		return

	if not is_instance_valid(player):
		velocity_comp.stop()
		return

	# El cono de visión mira hacia donde mira el sprite
	if vision_node and sprite:
		vision_node.facing_right = not sprite.flip_h

	var can_see_player: bool = vision_node != null and vision_node.track(player)

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return

	var body := velocity_comp.body

	if can_see_player:
		last_known_position = player.global_position
		_searching = false
		_stuck_timer = 0.0
		_chase(body)
	elif _searching:
		_search(delta, body)
	else:
		_go_to_last_known(delta, body)


## Lo está viendo: ataca si llega y, si no, se acerca.
func _chase(body: CharacterBody2D) -> void:
	if attack_comp and attack_comp.is_in_range(body.global_position, player.global_position):
		attack_comp.try_attack(player.global_position - body.global_position)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
			return
	_move_towards(body, player.global_position)


## Lo ha perdido: va al último punto donde lo vio, no a donde esté ahora.
func _go_to_last_known(delta: float, body: CharacterBody2D) -> void:
	var arrived := absf(body.global_position.x - last_known_position.x) <= arrival_threshold

	# Bloqueado por una pared o un desnivel que no puede salvar
	if absf(body.velocity.x) < 5.0:
		_stuck_timer += delta
	else:
		_stuck_timer = 0.0

	if arrived or _stuck_timer >= stuck_time:
		_begin_search(body)
	else:
		_move_towards(body, last_known_position)


func _begin_search(body: CharacterBody2D) -> void:
	_searching = true
	_search_timer = search_time
	_look_timer = look_interval
	_search_origin_x = body.global_position.x
	_search_dir = -1.0 if (sprite and sprite.flip_h) else 1.0
	velocity_comp.stop()


## Registra la zona: pasea unos pasos a cada lado y se va girando para barrer con el cono.
func _search(delta: float, body: CharacterBody2D) -> void:
	_search_timer -= delta
	if _search_timer <= 0.0:
		state_machine.transition_to("IdleState")
		return

	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = look_interval
		_search_dir = -_search_dir

	var offset := body.global_position.x - _search_origin_x
	if offset * _search_dir < search_pace:
		velocity_comp.set_direction(Vector2(_search_dir, 0.0))
	else:
		velocity_comp.stop()

	# Parado no hay velocidad que oriente el sprite: se gira a mano
	if sprite:
		sprite.flip_h = _search_dir < 0.0


func _move_towards(body: CharacterBody2D, target: Vector2) -> void:
	var delta_x := target.x - body.global_position.x
	# Con el objetivo justo encima o debajo no hay hacia dónde andar: se queda quieto en vez de temblar
	var dir_x := signf(delta_x) if absf(delta_x) > 4.0 else 0.0
	velocity_comp.set_direction(Vector2(dir_x, 0.0))

	if jump_sensor and dir_x != 0.0:
		jump_sensor.set_facing_direction(dir_x)
		if body.is_on_floor():
			if jump_sensor.can_jump_wall() or jump_sensor.can_jump_one_way(target.y):
				velocity_comp.jump()
