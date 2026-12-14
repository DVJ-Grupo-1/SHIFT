class_name DronFollowState
extends FollowState

@export var pathfind_comp: FlyingPathfindComponent
@export var max_range: float = 0.0 # 0.0 para melee, >0 para enemigo a distancia
@export var min_range: float = 110.0



var current_path: Array[Vector2] = []
var recalc_timer: float = 0.0

## Segundos sin verlo tras los que se rinde aunque no haya llegado al punto.
## (El tiempo vigilando el punto es search_time, heredado de FollowState.)
@export var give_up_time: float = 7.0

@export_group("Swoop")
## Distancia a la que se lanza en picado contra el jugador. 0 = no lo hace.
@export var swoop_trigger: float = 130.0
## Cuánto más rápido va durante el picado.
@export var swoop_speed: float = 2.4
@export var swoop_duration: float = 0.45
## Segundos entre picados.
@export var swoop_cooldown: float = 1.4

var _lost_time: float = 0.0
## Ya ha salido a rastrear en la dirección de huida (solo lo hace una vez).
var _trailed: bool = false


func _init() -> void:
	# Volando barre más terreno: vigila menos rato y rastrea algo más lejos que los de a pie
	search_time = 3.5
	pursue_distance = 120.0

var _hover_time: float = 0.0
## >0: en picado. <0: remontando tras el picado. 0: vuelo normal.
var _swoop_time: float = 0.0
var _swoop_ready_in: float = 0.0
var _swoop_dir: Vector2 = Vector2.ZERO

func enter(msg: Dictionary = {}) -> void:
	_swoop_time = 0.0
	_swoop_ready_in = swoop_cooldown * 0.5
	player = get_tree().get_first_node_in_group("player")
	current_path.clear()
	recalc_timer = 0.0
	_lost_time = 0.0
	_hover_time = 0.0
	_trailed = false
	if msg.has("target_pos"):
		last_known_position = msg["target_pos"]
	elif player:
		last_known_position = player.global_position

func exit() -> void:
	if velocity_comp:
		velocity_comp.stop()
		velocity_comp.speed_multiplier = 1.0
	if attack_comp:
		attack_comp.cancel_attack()

func physics_update(delta: float) -> void:
	if not velocity_comp or not velocity_comp.body or not pathfind_comp:
		return

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return

	var body := velocity_comp.body

	# Picado en curso: va recto hacia donde estaba el jugador y luego remonta
	if _swoop_time != 0.0:
		_update_swoop(delta)
		if is_instance_valid(player) and vision_node:
			vision_node.track(player)
		if attack_comp and is_instance_valid(player) and attack_comp.is_in_range(body.global_position, player.global_position):
			attack_comp.try_attack(player.global_position - body.global_position)
		return
	_swoop_ready_in -= delta

	var can_see_player: bool = is_instance_valid(player)
	if can_see_player and vision_node:
		can_see_player = vision_node.track(player)
	if can_see_player:
		last_known_position = player.global_position
		_lost_time = 0.0
		_hover_time = 0.0
		if _trailed:
			_trailed = false
			velocity_comp.speed_multiplier = 1.0
	else:
		_lost_time += delta
		if body.global_position.distance_to(last_known_position) <= arrival_threshold:
			if not _trailed and vision_node and vision_node.escape_direction != Vector2.ZERO and pursue_distance > 0.0:
				# En el último avistamiento: sigue despacio un tramo hacia donde huía
				_trailed = true
				last_known_position = vision_node.escape_point(pursue_distance)
				velocity_comp.speed_multiplier = pursue_speed
				current_path.clear()
				recalc_timer = 0.0
			else:
				_hover_time += delta
		# Vigila el punto un rato (su visión ya barre toda la zona) o se rinde si no consigue llegar
		if _hover_time >= search_time or _lost_time >= give_up_time:
			state_machine.transition_to("IdleState")
			return

	if can_see_player and attack_comp and attack_comp.is_in_range(body.global_position, last_known_position):
		attack_comp.try_attack(last_known_position - body.global_position)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
			return

	var dist := body.global_position.distance_to(last_known_position)

	if can_see_player and swoop_trigger > 0.0 and dist <= swoop_trigger and _swoop_ready_in <= 0.0:
		_swoop_time = swoop_duration
		_swoop_dir = (player.global_position - body.global_position).normalized()
		velocity_comp.speed_multiplier = swoop_speed
		return

	# Si no lo ve, siempre se mueve hasta last_known_position ignorando el rango de disparo
	if not can_see_player or dist > max_range:
		recalc_timer -= delta
		if recalc_timer <= 0.0:
			recalc_timer = 0.3
			current_path = pathfind_comp.get_path_astar(body.global_position, last_known_position)
		_follow_path(body)
	elif dist < min_range:
		velocity_comp.set_direction(body.global_position - last_known_position)
	else:
		velocity_comp.stop()


func _update_swoop(delta: float) -> void:
	if _swoop_time > 0.0:
		velocity_comp.set_direction(_swoop_dir)
		_swoop_time -= delta
		if _swoop_time <= 0.0:
			# Remonta: se aleja hacia arriba y en el mismo sentido en que venía
			_swoop_time = -swoop_duration
			_swoop_dir = Vector2(signf(_swoop_dir.x) * 0.6, -1.0).normalized()
			velocity_comp.speed_multiplier = swoop_speed * 0.6
	else:
		velocity_comp.set_direction(_swoop_dir)
		_swoop_time += delta
		if _swoop_time >= 0.0:
			_swoop_time = 0.0
			_swoop_ready_in = swoop_cooldown
			velocity_comp.speed_multiplier = 1.0
			current_path.clear()
			recalc_timer = 0.0

func _follow_path(body: CharacterBody2D) -> void:
	if current_path.is_empty():
		velocity_comp.stop()
		return
		
	var next_point := current_path[0]
	velocity_comp.set_direction(next_point - body.global_position)
	
	if body.global_position.distance_to(next_point) < 10.0:
		current_path.pop_front()
