class_name TurretAttackState
extends State

@export var cannon: Node2D
@export var muzzle: Marker2D
@export var team_comp: TeamComponent
@export var vision_node: VisionNode
@export var escena_bala: PackedScene
## Pausa entre ráfagas.
@export var fire_cooldown: float = 1.0
@export var rotation_speed: float = 6.0
## Disparos por ráfaga y segundos entre ellos.
@export var burst_size: int = 3
@export var burst_interval: float = 0.16
## Velocidad de las bolas que dispara la IA.
@export var bullet_speed: float = 170.0

var target: Node2D = null
var _timer: float = 0.0
var _burst_left: int = 0

func enter(msg: Dictionary = {}) -> void:
	_timer = fire_cooldown * 0.5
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

	# Si pierde de vista al jugador con el cono, vuelve a IdleState
	if vision_node and not vision_node.track(target):
		state_machine.transition_to("IdleState")
		return

	if is_instance_valid(cannon):
		# En global: el ángulo al objetivo lo es, y una torreta colgada del techo o
		# de una pared tiene la base girada. Con la rotación local el cañón quedaba
		# apuntando al lado contrario y disparaba por la culata.
		var target_angle := cannon.global_position.angle_to_point(target.global_position)
		cannon.global_rotation = lerp_angle(cannon.global_rotation, target_angle, rotation_speed * delta)

	_timer -= delta
	if _timer <= 0.0:
		if _burst_left <= 0:
			_burst_left = maxi(burst_size, 1)
		_shoot(target.global_position)
		_burst_left -= 1
		_timer = burst_interval if _burst_left > 0 else fire_cooldown

func _shoot(target_pos: Vector2) -> void:
	if not escena_bala or not is_instance_valid(muzzle):
		return

	var bala := escena_bala.instantiate()
	var dir := (target_pos - muzzle.global_position).normalized()

	bala.global_position = muzzle.global_position
	get_tree().current_scene.add_child(bala)
	if bala.has_method("setup"):
		bala.setup(dir, team_comp)
	if "speed" in bala:
		bala.speed = bullet_speed
	ParticleFX.burst(self, ParticleFX.Kind.MUZZLE, muzzle.global_position, dir, ParticleFX.team_color(team_comp))
	# La ráfaga sube un poco de tono con cada bala
	Sfx.play(self, Sfx.Id.TURRET, muzzle.global_position, 1.0 + 0.07 * (maxi(burst_size, 1) - _burst_left))
