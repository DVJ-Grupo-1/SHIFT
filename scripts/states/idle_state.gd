class_name IdleState
extends State
## Vigilancia. El enemigo patrulla alrededor de su puesto (el punto donde empezó)
## mientras llena la barra de detección si ve al jugador; al completarse se
## sobresalta un instante y pasa a perseguir. Cuando vuelve aquí después de
## investigar, regresa primero a su puesto y retoma la patrulla.
##
## - Terrestres: caminan a un lado y otro; dan la vuelta en paredes y bordes.
## - Voladores: lo mismo flotando a la altura de su puesto.
## - Fijos (torreta): barren con el cañón a un lado y otro.

@export var velocity_component: VelocityComponent
@export var team: TeamComponent
@export var vision_node: VisionNode
@export var sprite: AnimatedSprite2D
## Segundos que tarda en reaccionar tras detectar al jugador (el sobresalto).
@export var reaction_time: float = 0.35
## Impulso hacia arriba del respingo. 0 lo desactiva.
@export var startle_hop: float = 110.0

@export_group("Patrol")
## Distancia que se aleja de su puesto a cada lado. 0 = se queda quieto en el puesto.
@export var patrol_distance: float = 60.0
## Velocidad de patrulla respecto a la de persecución.
@export_range(0.1, 1.0) var patrol_speed: float = 0.45
## Segundos que se detiene en cada extremo antes de dar la vuelta.
@export var patrol_pause: float = 1.0

@export_group("Turret Sweep")
## Ángulo que barre el cañón a cada lado de su orientación inicial. 0 = no barre.
@export var sweep_angle_degrees: float = 30.0
## Velocidad del barrido (ciclos por segundo aproximados).
@export var sweep_speed: float = 0.15

var player: Node2D

## Tiempo restante de sobresalto; negativo = todavía no ha detectado a nadie.
var _startle_timer: float = -1.0
## Tiempo restante de aturdimiento (reinicio tras expulsar al jugador).
var _stun_timer: float = 0.0
var _spark_timer: float = 0.0

var _has_home: bool = false
var _home: Vector2
var _home_rotation: float = 0.0
var _home_flip: bool = false
var _returning: bool = false
var _patrol_dir: float = 1.0
var _pause_timer: float = 0.0
var _stuck_timer: float = 0.0
var _sweep_time: float = 0.0
var _path: Array[Vector2] = []
var _path_timer: float = 0.0


func enter(msg: Dictionary = {}) -> void:
	player = get_tree().get_first_node_in_group("player") as Node2D
	_startle_timer = -1.0
	_stun_timer = msg.get("stunned", 0.0)
	_spark_timer = 0.0
	_pause_timer = 0.0
	_stuck_timer = 0.0
	_path.clear()
	_path_timer = 0.0

	var body := _body()
	if not _has_home:
		# La primera vez: su puesto es donde lo colocaron en el nivel
		_has_home = true
		_home = body.global_position if body else Vector2.ZERO
		if vision_node and is_instance_valid(vision_node.follow_node):
			# Torreta colocada mirando a la izquierda (`t` en los mapas)
			# (no tiene componente de movimiento: su cuerpo lo da el nodo de visión)
			var placed: Node = body if body else vision_node.robot_body
			# (opción «Faces Left» de la torreta, o el meta que pone el generador)
			if placed and (placed.has_meta(&"faces_left") or placed.get(&"faces_left") == true):
				vision_node.follow_node.rotation = PI
			_home_rotation = vision_node.follow_node.rotation
		if sprite:
			_home_flip = sprite.flip_h
			_patrol_dir = -1.0 if sprite.flip_h else 1.0
	_returning = body != null and _distance_from_home(body) > patrol_distance + 24.0

	if velocity_component:
		velocity_component.stop()
		velocity_component.speed_multiplier = patrol_speed
	if vision_node:
		vision_node.reset_detection()
		# Un enemigo móvil que vuelve a vigilar ya ha registrado el último avistamiento: retira la silueta.
		# Los fijos (torreta) la dejan hasta que el nivel se calma.
		if velocity_component:
			LastSeenGhost.clear(self, vision_node.get_instance_id())
		vision_node.set_stunned(_stun_timer > 0.0)


func exit() -> void:
	if vision_node:
		vision_node.set_stunned(false)
	if velocity_component:
		velocity_component.stop()
		velocity_component.speed_multiplier = 1.0


func physics_update(delta: float) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D

	if _stun_timer > 0.0:
		_reboot(delta)
		return

	# Solo actualiza hacia dónde mira si el enemigo usa AnimatedSprite2D
	if sprite and vision_node:
		vision_node.facing_right = not sprite.flip_h

	if _startle_timer >= 0.0:
		_startle_timer -= delta
		if _startle_timer <= 0.0:
			state_machine.transition_to(_get_next_state(), {"target": player})
		return

	if vision_node and is_instance_valid(player):
		# Con la alarma ya dada en el nivel saben que el jugador está ahí: nada de
		# barra ni sobresalto, en cuanto lo ven van a por él.
		var on_guard := AlertDirector.alarm_was_raised(self)
		if not on_guard:
			vision_node.update_detection(player, delta)
		elif vision_node.can_see_target(player):
			vision_node.alert()
		# player_detected también lo activa un compañero que da la alarma
		if vision_node.player_detected:
			if on_guard:
				state_machine.transition_to(_get_next_state(), {"target": player})
			else:
				_startle()
			return

	_patrol(delta)


# --- Patrulla --------------------------------------------------------------

func _patrol(delta: float) -> void:
	var body := _body()
	if body == null:
		_sweep(delta)
		return

	if _returning:
		_return_home(delta, body)
	elif patrol_distance <= 0.0:
		# Guardia fijo: en su puesto vuelve a mirar hacia donde miraba al principio
		velocity_component.stop()
		if sprite and absf(body.velocity.x) < 5.0:
			sprite.flip_h = _home_flip
	elif _pause_timer > 0.0:
		_pause_timer -= delta
		velocity_component.stop()
	elif _should_turn(body):
		_patrol_dir = -_patrol_dir
		_pause_timer = patrol_pause
		velocity_component.stop()
	elif velocity_component.use_gravity:
		velocity_component.set_direction(Vector2(_patrol_dir, 0.0))
	else:
		# Volador: avanza corrigiendo la altura hacia la de su puesto
		var lift := clampf((_home.y - body.global_position.y) / 24.0, -1.0, 1.0)
		velocity_component.set_direction(Vector2(_patrol_dir, lift * 0.6))


## Da la vuelta al llegar al extremo de su zona, ante una pared, al borde de un
## hueco o si lo siguiente que pisaría es una trampa (pinchos o láser).
func _should_turn(body: CharacterBody2D) -> bool:
	if (body.global_position.x - _home.x) * _patrol_dir >= patrol_distance:
		return true
	if body.is_on_wall() and body.get_wall_normal().x * _patrol_dir < 0.0:
		return true
	if velocity_component.use_gravity and body.is_on_floor() and not _has_floor_ahead(body):
		return true
	if TileHazards.danger_ahead(body, _patrol_dir, velocity_component.use_gravity):
		return true
	return false


func _has_floor_ahead(body: CharacterBody2D) -> bool:
	var from := body.global_position + Vector2(_patrol_dir * 14.0, 0.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 48.0), body.collision_mask)
	query.exclude = [body.get_rid()]
	return not body.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## Tras investigar: vuelve a su puesto antes de retomar la patrulla.
func _return_home(delta: float, body: CharacterBody2D) -> void:
	if _distance_from_home(body) <= 10.0:
		_returning = false
		velocity_component.stop()
		return

	# Si no consigue volver (cayó a otro nivel, camino cortado), adopta este sitio como puesto
	if body.velocity.length() < 5.0:
		_stuck_timer += delta
		if _stuck_timer >= 1.5:
			_home = body.global_position
			_returning = false
			velocity_component.stop()
			return
	else:
		_stuck_timer = 0.0

	if velocity_component.use_gravity:
		var dir_x := signf(_home.x - body.global_position.x)
		# Si entre él y su puesto hay una trampa, no la cruza: se queda a patrullar aquí
		if body.is_on_floor() and TileHazards.danger_ahead(body, dir_x):
			_home = body.global_position
			_returning = false
			velocity_component.stop()
			return
		velocity_component.set_direction(Vector2(dir_x, 0.0))
		var jump_sensor := _find_jump_sensor(body)
		if jump_sensor:
			jump_sensor.set_facing_direction(dir_x)
			if body.is_on_floor() and (jump_sensor.can_jump_wall() or jump_sensor.can_jump_one_way(_home.y)):
				velocity_component.jump()
	else:
		velocity_component.set_direction(_next_flight_point(delta, body) - body.global_position)


## Siguiente punto hacia el puesto: por el grafo de vuelo si existe, o en línea recta.
func _next_flight_point(delta: float, body: CharacterBody2D) -> Vector2:
	var pathfinder := body.get_node_or_null("FlyingPathfindingComponent") as FlyingPathfindComponent
	if pathfinder == null:
		return _home

	_path_timer -= delta
	if _path_timer <= 0.0:
		_path_timer = 0.5
		_path = pathfinder.get_path_astar(body.global_position, _home)
	while not _path.is_empty() and body.global_position.distance_to(_path[0]) < 10.0:
		_path.pop_front()
	return _path[0] if not _path.is_empty() else _home


## Enemigo fijo: barre con el cañón alrededor de su orientación inicial.
func _sweep(delta: float) -> void:
	if vision_node == null or sweep_angle_degrees <= 0.0:
		return
	var cannon := vision_node.follow_node
	if not is_instance_valid(cannon):
		return
	_sweep_time += delta
	var target := _home_rotation + sin(_sweep_time * sweep_speed * TAU) * deg_to_rad(sweep_angle_degrees)
	# lerp_angle: tras un ataque vuelve suavemente a la zona de barrido
	cannon.rotation = lerp_angle(cannon.rotation, target, clampf(4.0 * delta, 0.0, 1.0))


func _body() -> CharacterBody2D:
	return velocity_component.body if velocity_component else null


## Distancia al puesto: solo horizontal para los terrestres (no pueden corregir la altura).
func _distance_from_home(body: CharacterBody2D) -> float:
	if velocity_component.use_gravity:
		return absf(body.global_position.x - _home.x)
	return body.global_position.distance_to(_home)


func _find_jump_sensor(body: Node) -> JumpSensorComponent:
	for child in body.get_children():
		if child is JumpSensorComponent:
			return child
	return null


# --- Aturdimiento ----------------------------------------------------------

## Reinicio tras expulsar al jugador: quieto, sin ver, soltando chispas.
func _reboot(delta: float) -> void:
	_stun_timer -= delta
	if velocity_component:
		velocity_component.stop()

	_spark_timer -= delta
	if _spark_timer <= 0.0:
		_spark_timer = 0.25
		var origin := state_machine.get_parent() as Node2D
		if origin:
			ParticleFX.burst(self, ParticleFX.Kind.HIT, origin.global_position, Vector2.UP, ParticleFX.PLAYER_COLOR)

	if _stun_timer <= 0.0 and vision_node:
		vision_node.set_stunned(false)


# --- Detección -------------------------------------------------------------

## Respingo al detectar al jugador: se gira hacia él y da un pequeño salto.
func _startle() -> void:
	_startle_timer = reaction_time
	if sprite:
		sprite.flip_h = player.global_position.x < sprite.global_position.x
		if vision_node:
			vision_node.facing_right = not sprite.flip_h
	if velocity_component:
		velocity_component.stop()
		if startle_hop > 0.0:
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
