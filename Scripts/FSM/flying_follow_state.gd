class_name FlyingFollowState
extends State

@export var velocity_comp: VelocityComponent
@export var pathfind_comp: FlyingPathfindComponent
@export var attack_comp: MeleeAttackComponent
@export var max_range: float = 0.0 # 0.0 para melee, >0 para enemigo a distancia
@export var min_range: float = 110.0
@export var arrival_threshold: float = 12.0
@export var look_at_player: bool = false;
@export var anim_comp: AnimationComponent

var player: Node2D
var last_known_position: Vector2
var current_path: Array[Vector2] = []
var recalc_timer: float = 0.0

func enter(msg: Dictionary = {}) -> void:
	player = get_tree().get_first_node_in_group("player")
	current_path.clear()
	recalc_timer = 0.0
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
		
	# --- HOOK PARA EL FUTURO VISION COMPONENT ---
	var can_see_player: bool = (player != null)
	if can_see_player:
		last_known_position = player.global_position
	elif body.global_position.distance_to(last_known_position) <= arrival_threshold:
		state_machine.transition_to("IdleState")
		return
	# --------------------------------------------
	
	if anim_comp.look_at_player:
		var dir_to_player := (player.global_position - body.global_position).normalized()
		anim_comp.aim_at(dir_to_player, delta);
	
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
		velocity_comp.stop()

func _follow_path(body: CharacterBody2D) -> void:
	if current_path.is_empty():
		velocity_comp.stop()
		return
		
	var next_point := current_path[0]
	velocity_comp.set_direction(next_point - body.global_position)
	
	if body.global_position.distance_to(next_point) < 10.0:
		current_path.pop_front()
