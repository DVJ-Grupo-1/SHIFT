class_name TurretAttackState
extends State

@export var cannon: Node2D
@export var muzzle: Marker2D
@export var team_comp: TeamComponent
@export var detection_area: Area2D
@export var escena_bala: PackedScene
@export var fire_cooldown: float = 1.0
@export var rotation_speed: float = 6.0

var target: Node2D = null
var _timer: float = 0.0

func enter(msg: Dictionary = {}) -> void:
	_timer = fire_cooldown * 0.5 # Pequeña pausa inicial antes del primer disparo
	if msg.has("target") and is_instance_valid(msg["target"]):
		target = msg["target"]
	else:
		target = get_tree().get_first_node_in_group("player") as Node2D

func exit() -> void:
	target = null

func physics_update(delta: float) -> void:
	if not is_instance_valid(target):
		state_machine.transition_to("IdleState")
		return

	# Si tenemos DetectionArea asignada y el objetivo sale del radio, volvemos a IdleState
	if detection_area:
		var still_in_range := false
		for area in detection_area.get_overlapping_areas():
			if area == target or area.get_parent() == target or area == target.get_parent():
				still_in_range = true
				break
		if not still_in_range:
			state_machine.transition_to("IdleState")
			return

	# Girar suavemente el cañón hacia el objetivo
	if is_instance_valid(cannon):
		var target_angle := cannon.global_position.angle_to_point(target.global_position)
		cannon.rotation = lerp_angle(cannon.rotation, target_angle, rotation_speed * delta)

	# Disparo periódico
	_timer -= delta
	if _timer <= 0.0:
		_shoot(target.global_position)
		_timer = fire_cooldown

func _shoot(target_pos: Vector2) -> void:
	if not escena_bala or not is_instance_valid(muzzle):
		return

	var bala := escena_bala.instantiate()
	var dir := (target_pos - muzzle.global_position).normalized()

	bala.global_position = muzzle.global_position
	get_tree().current_scene.add_child(bala)
	if bala.has_method("setup"):
		bala.setup(dir, team_comp)
