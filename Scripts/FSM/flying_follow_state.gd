class_name FlyingFollowState
extends State

@export var velocity_comp: VelocityComponent
@export var pathfind_comp: FlyingPathfindComponent
@export var attack_comp: MeleeAttackComponent
@export var max_range: float = 0.0 # 0.0 para melee, >0 para enemigo a distancia
@export var min_range: float = 110.0
@export var arrival_threshold: float = 12.0
@export var anim_comp: AnimationComponent
## Si no se asigna, se usa el VisionNode del propio cuerpo.
@export var vision_node: VisionNode

var player: Node2D
var last_known_position: Vector2
var current_path: Array[Vector2] = []
var recalc_timer: float = 0.0

## Segundos que se queda vigilando el último punto donde vio al jugador.
@export var search_time: float = 2.5
## Segundos sin verlo tras los que se rinde aunque no haya llegado al punto.
@export var give_up_time: float = 7.0

var _lost_time: float = 0.0
var _hover_time: float = 0.0
var _strafe_time: float = 0.0

func enter(msg: Dictionary = {}) -> void:
	_strafe_time = randf() * TAU
	player = get_tree().get_first_node_in_group("player")
	if vision_node == null and velocity_comp and velocity_comp.body:
		vision_node = velocity_comp.body.get_node_or_null("VisionNode") as VisionNode
	current_path.clear()
	recalc_timer = 0.0
	_lost_time = 0.0
	_hover_time = 0.0
	if msg.has("target_pos"):
		last_known_position = msg["target_pos"]
	elif player:
		last_known_position = player.global_position

func exit() -> void:
	if velocity_comp:
		velocity_comp.stop()
	if attack_comp:
		attack_comp.cancel_attack()

func physics_update(delta: float) -> void:
	if not velocity_comp or not velocity_comp.body or not pathfind_comp:
		return

	if attack_comp and attack_comp.should_lock_movement():
		velocity_comp.stop()
		return

	var body := velocity_comp.body
		
	var can_see_player: bool = is_instance_valid(player)
	if can_see_player and vision_node:
		can_see_player = vision_node.track(player)
	if can_see_player:
		last_known_position = player.global_position
		_lost_time = 0.0
		_hover_time = 0.0
	else:
		_lost_time += delta
		if body.global_position.distance_to(last_known_position) <= arrival_threshold:
			_hover_time += delta
		# Vigila el punto un rato (su visión ya barre toda la zona) o se rinde si no consigue llegar
		if _hover_time >= search_time or _lost_time >= give_up_time:
			state_machine.transition_to("IdleState")
			return
	
	if can_see_player and anim_comp and anim_comp.look_at_player:
		var dir_to_player := (player.global_position - body.global_position).normalized()
		anim_comp.aim_at(dir_to_player, delta)
	
	if can_see_player and attack_comp and attack_comp.is_in_range(body.global_position, last_known_position):
		attack_comp.try_attack(last_known_position - body.global_position)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
			return

	var dist := body.global_position.distance_to(last_known_position)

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
		# A distancia de tiro no se queda clavado: se mece de lado a lado mientras dispara
		_strafe_time += delta
		velocity_comp.set_direction(Vector2(sin(_strafe_time * 1.7), 0.35 * cos(_strafe_time * 2.3)))

func _follow_path(body: CharacterBody2D) -> void:
	if current_path.is_empty():
		velocity_comp.stop()
		return
		
	var next_point := current_path[0]
	velocity_comp.set_direction(next_point - body.global_position)
	
	if body.global_position.distance_to(next_point) < 10.0:
		current_path.pop_front()
