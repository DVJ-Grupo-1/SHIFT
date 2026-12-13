class_name IdleState
extends State
## Vigilancia: el enemigo está quieto llenando su barra de detección mientras
## ve al jugador. Al completarse se sobresalta un instante y pasa a perseguir.

@export var velocity_component: VelocityComponent
@export var team: TeamComponent
@export var vision_node: VisionNode
@export var sprite: AnimatedSprite2D
## Segundos que tarda en reaccionar tras detectar al jugador (el sobresalto).
@export var reaction_time: float = 0.35
## Impulso hacia arriba del respingo. 0 lo desactiva.
@export var startle_hop: float = 110.0

var player: Node2D

## Tiempo restante de sobresalto; negativo = todavía no ha detectado a nadie.
var _startle_timer: float = -1.0


func enter(_msg: Dictionary = {}) -> void:
	if velocity_component:
		velocity_component.stop()
	player = get_tree().get_first_node_in_group("player") as Node2D
	_startle_timer = -1.0
	if vision_node:
		vision_node.reset_detection()
		# Un enemigo móvil que vuelve a vigilar ya ha llegado al último avistamiento: retira la silueta.
		# Los fijos (torreta) la dejan hasta que el nivel se calma.
		if velocity_component:
			LastSeenGhost.clear(self, vision_node.get_instance_id())


func physics_update(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D
	if not is_instance_valid(player) or not vision_node:
		return

	# Solo actualiza hacia dónde mira si el enemigo usa AnimatedSprite2D
	if sprite:
		vision_node.facing_right = not sprite.flip_h

	if _startle_timer >= 0.0:
		_startle_timer -= delta
		if _startle_timer <= 0.0:
			state_machine.transition_to(_get_next_state(), {"target": player})
		return

	vision_node.update_detection(player, delta)
	# player_detected también lo activa un compañero que da la alarma
	if vision_node.player_detected:
		_startle()


## Respingo al detectar al jugador: se gira hacia él y da un pequeño salto.
func _startle() -> void:
	_startle_timer = reaction_time
	if sprite:
		sprite.flip_h = player.global_position.x < sprite.global_position.x
		vision_node.facing_right = not sprite.flip_h
	if velocity_component and startle_hop > 0.0:
		velocity_component.stop()
		velocity_component.apply_impulse(Vector2(0.0, -startle_hop))


func _get_next_state() -> String:
	var enemy := state_machine.get_parent()
	if not enemy:
		return "FollowState"

	if enemy.is_in_group("TurretEnemy"):
		return "TurretAttackState"
	elif enemy.is_in_group("FlyingEnemy") and state_machine.has_node("FlyingFollowState"):
		return "FlyingFollowState"

	return "FollowState"
