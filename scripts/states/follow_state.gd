class_name FollowState
extends State
## Persecución terrestre. Mientras ve al jugador va a por él; al perderlo camina
## hasta el último punto donde lo vio y, desde ahí, rastrea despacio un tramo en
## la dirección en la que huía, mirando atrás de vez en cuando. Si no sabe hacia
## dónde huyó, registra la zona mirando a ambos lados. Si no lo encuentra,
## vuelve a vigilar.
##
## Va derecho hacia su objetivo y, si se queda parado contra un muro o un
## desnivel, le pide una ruta al grafo del nivel y la sigue (ver [method _approach]).

@export var velocity_comp: VelocityComponent
@export var jump_sensor: JumpSensorComponent
@export var attack_comp: MeleeAttackComponent
@export var vision_node: VisionNode
@export var sprite: AnimatedSprite2D
@export var arrival_threshold: float = 16.0

@export_group("Ranged")
## Para enemigos que disparan: no se pegan al jugador. Se mantienen entre estas
## dos distancias moviéndose de lado, retroceden si se les echa encima y saltan
## de vez en cuando. Con ambos a 0 se comporta como cuerpo a cuerpo.
@export var keep_distance_min: float = 0.0
@export var keep_distance_max: float = 0.0
## Probabilidad de dar un salto cada vez que cambia de lado.
@export_range(0.0, 1.0) var hop_chance: float = 0.35

@export_group("Search")
## Segundos que registra la zona del último avistamiento antes de rendirse.
@export var search_time: float = 5.0
## Cada cuánto se da la vuelta mientras registra.
@export var look_interval: float = 0.7
## Distancia que se aleja a cada lado del punto mientras registra.
@export var search_pace: float = 28.0
## Si lleva este tiempo bloqueado sin poder llegar al punto, registra donde esté.
@export var stuck_time: float = 0.8
## Distancia que rastrea desde el último avistamiento hacia donde huía el jugador.
@export var pursue_distance: float = 96.0
## Fracción de su velocidad a la que rastrea.
@export_range(0.1, 1.0) var pursue_speed: float = 0.5

@export_group("Climb")
## Altura máxima de una plataforma atravesable a la que sube de un salto para
## seguir al jugador. 0 = no sube.
@export var climb_height: float = 100.0
## Si está activo, no salta desde un borde hacia un objetivo elevado si no hay suelo donde apoyarse.
@export var jump_only_with_landing: bool = false

## El objetivo tiene que estar al menos esto por encima de sus pies para que intente subir.
const CLIMB_MIN_HEIGHT := 30.0
## Tiles que mira a cada lado buscando una plataforma por la que subir.
const CLIMB_SCAN_STEPS := 10

var player: Node2D
var last_known_position: Vector2

var _searching: bool = false
var _search_timer: float = 0.0
var _look_timer: float = 0.0
var _stuck_timer: float = 0.0
var _search_dir: float = 1.0
var _search_origin_x: float = 0.0
## Rastreando hacia donde huyó el jugador (si no, registra a ambos lados).
var _trailing: bool = false
## Parado un instante mirando atrás durante el rastreo.
var _glancing: bool = false
## Saltando para subirse a una plataforma.
var _climbing: bool = false
## x bajo la plataforma por la que ha decidido subir (NAN si no va a ninguna).
var _detour_x: float = NAN
## Ya ha decidido adónde ir tras perder al jugador.
var _retargeted: bool = false
var _strafe_dir: float = 1.0
var _strafe_timer: float = 0.0
var _animation: AnimationComponent

## Segundos parado sin poder avanzar tras los que busca un rodeo.
const BLOCKED_TIME := 0.35
## Cada cuánto rehace la ruta mientras la sigue (el objetivo se mueve).
const ROUTE_REFRESH := 0.6
## Si en este tiempo no alcanza el siguiente punto de la ruta, la abandona.
const ROUTE_STALL := 2.5

## Ruta a pie que está siguiendo (vacía = va derecho al objetivo).
var _route: Array[Vector2] = []
var _blocked_time: float = 0.0
var _route_refresh: float = 0.0
var _route_stall: float = 0.0
## Segundos hasta que puede volver a pedir una ruta tras quedarse sin ella.
var _route_wait: float = 0.0


func enter(_msg: Dictionary = {}) -> void:
	player = get_tree().get_first_node_in_group("player")
	if player:
		last_known_position = player.global_position
	_searching = false
	_stuck_timer = 0.0
	_strafe_timer = 0.0
	_climbing = false
	_detour_x = NAN
	_retargeted = false
	_drop_route()
	if velocity_comp and velocity_comp.body:
		for child in velocity_comp.body.get_children():
			if child is AnimationComponent:
				_animation = child


func exit() -> void:
	_face(0.0)
	if velocity_comp:
		velocity_comp.stop()
		velocity_comp.speed_multiplier = 1.0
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
		if _searching:
			velocity_comp.speed_multiplier = 1.0
		_searching = false
		_retargeted = false
		_stuck_timer = 0.0
		_chase(delta, body)
	elif _searching:
		_face(0.0)
		_search(delta, body)
	else:
		_face(0.0)
		_go_to_last_known(delta, body)


## Lo está viendo: ataca si llega y, si no, se acerca.
func _chase(delta: float, body: CharacterBody2D) -> void:
	if attack_comp and attack_comp.can_attack_target(body, player):
		attack_comp.try_attack(player.global_position - body.global_position)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
			return

	var offset_x := player.global_position.x - body.global_position.x
	var distance := absf(offset_x)
	if keep_distance_max <= 0.0 or distance > keep_distance_max:
		_face(0.0)
		_approach(delta, body, player.global_position)
		return

	# A distancia de tiro: sin dejar de mirar al jugador, retrocede si se le echa
	# encima y, si no, se mueve de lado a lado para no ser un blanco fijo
	_face(signf(offset_x))
	var dir_x := -signf(offset_x) if distance < keep_distance_min else _strafe(delta, body)
	if not _can_step(body, dir_x):
		dir_x = 0.0
	velocity_comp.set_direction(Vector2(dir_x, 0.0))


## Dirección del paso lateral; cambia de lado cada poco y a veces salta al hacerlo.
func _strafe(delta: float, body: CharacterBody2D) -> float:
	_strafe_timer -= delta
	if _strafe_timer <= 0.0 or not _can_step(body, _strafe_dir):
		_strafe_timer = randf_range(0.6, 1.3)
		_strafe_dir = -_strafe_dir
		if body.is_on_floor() and randf() < hop_chance:
			velocity_comp.jump()
	return _strafe_dir


## ¿Puede dar un paso hacia ese lado sin chocar con una pared, caerse de la
## plataforma ni meterse en una trampa?
func _can_step(body: CharacterBody2D, dir_x: float) -> bool:
	if dir_x == 0.0:
		return true
	if body.is_on_wall() and body.get_wall_normal().x * dir_x < 0.0:
		return false
	if TileHazards.danger_ahead(body, dir_x):
		return false
	if not body.is_on_floor():
		return true
	var from := body.global_position + Vector2(dir_x * 14.0, 0.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 48.0), body.collision_mask)
	query.exclude = [body.get_rid()]
	return not body.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _face(direction: float) -> void:
	if _animation:
		_animation.facing_lock = direction


## Lo ha perdido: va al último punto donde lo vio, no a donde esté ahora.
func _go_to_last_known(delta: float, body: CharacterBody2D) -> void:
	if not _retargeted:
		_retargeted = true
		_aim_for_platform(body)
	var arrived := absf(body.global_position.x - last_known_position.x) <= arrival_threshold
	# Debajo del punto, pero el jugador se fue por una plataforma de arriba: sube antes de buscar
	if arrived and _climb_towards(body, last_known_position):
		_stuck_timer = 0.0
		return

	# Bloqueado por una pared o un desnivel que no puede salvar. Mientras sigue
	# una ruta no cuenta: subir a una plataforma es saltar sin moverse del sitio
	if absf(body.velocity.x) < 5.0 and _route.is_empty():
		_stuck_timer += delta
	else:
		_stuck_timer = 0.0

	if arrived or _stuck_timer >= stuck_time:
		_begin_search(body)
	else:
		_approach(delta, body, last_known_position)


## Si el jugador desapareció saltando hacia arriba, lo más probable es que se
## subiera a una plataforma: el punto al que ir pasa a ser la más cercana en esa
## dirección, en vez del punto en el aire donde lo vio por última vez.
func _aim_for_platform(body: CharacterBody2D) -> void:
	if vision_node == null or jump_sensor == null or climb_height <= 0.0:
		return
	var escape := vision_node.escape_direction
	var feet_y := TileHazards.body_rect(body).end.y
	# Iba hacia arriba, o lo perdió en el aire sin que estuviera cayendo
	var airborne := last_known_position.y < feet_y - CLIMB_MIN_HEIGHT
	if escape.y > 0.3 or (escape.y > -0.3 and not airborne):
		return
	var spot := _find_platform(body, last_known_position.x, feet_y, -INF, signf(escape.x))
	if spot != Vector2.INF:
		last_known_position = Vector2(spot.x, spot.y - 10.0)


func _begin_search(body: CharacterBody2D) -> void:
	_drop_route()
	_searching = true
	_search_timer = search_time
	_look_timer = look_interval
	_search_origin_x = body.global_position.x
	_search_dir = -1.0 if (sprite and sprite.flip_h) else 1.0
	_glancing = false
	# Si sabe hacia qué lado huía, rastrea hacia allí en vez de pasearse
	var escape_x := vision_node.escape_direction.x if vision_node else 0.0
	_trailing = absf(escape_x) > 0.3 and pursue_distance > 0.0
	if _trailing:
		_search_dir = signf(escape_x)
		_look_timer = look_interval * 2.0
	velocity_comp.stop()


## Registra la zona: pasea unos pasos a cada lado y se va girando para barrer con el cono.
func _search(delta: float, body: CharacterBody2D) -> void:
	_search_timer -= delta
	if _search_timer <= 0.0:
		state_machine.transition_to("IdleState")
		return

	if _trailing:
		_trail(delta, body)
		return

	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = look_interval
		_search_dir = -_search_dir

	# Al buscar tampoco se mete en una trampa: se queda mirando desde el borde
	var offset := body.global_position.x - _search_origin_x
	if offset * _search_dir < search_pace and not TileHazards.danger_ahead(body, _search_dir):
		velocity_comp.set_direction(Vector2(_search_dir, 0.0))
	else:
		velocity_comp.stop()

	# Parado no hay velocidad que oriente el sprite: se gira a mano
	if sprite:
		sprite.flip_h = _search_dir < 0.0


## Rastreo: avanza despacio hacia donde huía el jugador, hasta pursue_distance,
## parándose cada poco a mirar atrás. No se mete en trampas ni se sale de la plataforma.
func _trail(delta: float, body: CharacterBody2D) -> void:
	_look_timer -= delta
	if _look_timer <= 0.0:
		_glancing = not _glancing
		_look_timer = 0.45 if _glancing else look_interval * 2.0

	var facing := -_search_dir if _glancing else _search_dir
	var walked := (body.global_position.x - _search_origin_x) * _search_dir
	var blocked_by_wall := body.is_on_wall() and body.get_wall_normal().x * _search_dir < 0.0
	# Una pared no lo frena del todo: si es baja, la salta
	var can_go := _can_step(body, _search_dir) or (blocked_by_wall and not TileHazards.danger_ahead(body, _search_dir))
	if _glancing or walked >= pursue_distance or not can_go:
		velocity_comp.stop()
	else:
		velocity_comp.speed_multiplier = pursue_speed
		velocity_comp.set_direction(Vector2(_search_dir, 0.0))
		if jump_sensor and body.is_on_floor():
			jump_sensor.set_facing_direction(_search_dir)
			if jump_sensor.can_jump_wall():
				velocity_comp.jump()

	if sprite:
		sprite.flip_h = facing < 0.0


# --- Rodeos ------------------------------------------------------------------

## Va hacia [param target]: derecho mientras avanza y, si se queda parado sin
## haber llegado (un muro, un hueco, una trampa), por la ruta a pie que le dé el
## grafo del nivel. Sin ruta posible se comporta como siempre.
func _approach(delta: float, body: CharacterBody2D, target: Vector2) -> void:
	# Un guardia atado a su plataforma no la deja para dar un rodeo
	if velocity_comp.has_method("is_bound") and velocity_comp.is_bound():
		_move_towards(body, target)
		return

	_route_wait -= delta
	if _route.is_empty():
		if body.is_on_floor() and absf(body.velocity.x) < 5.0:
			_blocked_time += delta
		else:
			_blocked_time = 0.0
		if _blocked_time >= BLOCKED_TIME and _route_wait <= 0.0:
			_find_route(body, target)
		if _route.is_empty():
			_move_towards(body, target)
			return

	_route_refresh -= delta
	if _route_refresh <= 0.0 and body.is_on_floor():
		_find_route(body, target)
	_route_stall += delta
	var feet_y := TileHazards.body_rect(body).end.y
	# Los puntos son centros de celda: los pies quedan media celda por debajo
	while not _route.is_empty() and absf(_route[0].x - body.global_position.x) < 7.0 and absf(_route[0].y + 8.0 - feet_y) < 10.0:
		_route.pop_front()
		_route_stall = 0.0
	if _route.is_empty() or _route_stall >= ROUTE_STALL:
		# Ha llegado al final, o no consigue seguirla: vuelve a ir derecho un rato
		_drop_route()
		_route_wait = 1.5
		_move_towards(body, target)
		return

	var waypoint := _route[0]
	var aim := waypoint
	if waypoint.y + 8.0 > feet_y + 6.0:
		# Toca dejarse caer: apunta algo más allá del borde para no quedarse en el canto
		aim.x += signf(waypoint.x - body.global_position.x) * 12.0
	_move_towards(body, aim)
	# El sensor de salto no ve todos los escalones: contra uno que la ruta dice que se sube, salta
	if body.is_on_floor() and body.is_on_wall() and waypoint.y + 8.0 < feet_y - 6.0 \
			and body.get_wall_normal().x * (waypoint.x - body.global_position.x) < 0.0:
		velocity_comp.jump()


func _find_route(body: CharacterBody2D, target: Vector2) -> void:
	_route_refresh = ROUTE_REFRESH
	_route.clear()
	var graph := FlyingGraph.for_level(self)
	if graph == null:
		_route_wait = 1.5
		return
	var feet := Vector2(body.global_position.x, TileHazards.body_rect(body).end.y - 4.0)
	_route = graph.get_ground_path(feet, target)
	# El primer punto es la celda que ya pisa
	if not _route.is_empty():
		_route.pop_front()
	if _route.is_empty():
		_route_wait = 1.5
	_route_stall = 0.0


func _drop_route() -> void:
	_route.clear()
	_blocked_time = 0.0
	_route_stall = 0.0
	_route_wait = 0.0


func _move_towards(body: CharacterBody2D, target: Vector2) -> void:
	var delta_x := target.x - body.global_position.x
	# Con el objetivo justo encima o debajo no hay hacia dónde andar: se queda quieto en vez de temblar
	var dir_x := signf(delta_x) if absf(delta_x) > 4.0 else 0.0
	# Ni persiguiendo se mete en una trampa: se planta al borde y espera
	if dir_x != 0.0 and body.is_on_floor() and TileHazards.danger_ahead(body, dir_x):
		dir_x = 0.0
	if jump_only_with_landing and dir_x != 0.0 and body.is_on_floor():
		var feet_y := TileHazards.body_rect(body).end.y
		if target.y < feet_y - CLIMB_MIN_HEIGHT and not _floor_ahead(body, dir_x) and not _has_landing_ahead(body, dir_x):
			dir_x = 0.0
	velocity_comp.set_direction(Vector2(dir_x, 0.0))

	if jump_sensor and dir_x != 0.0:
		jump_sensor.set_facing_direction(dir_x)
		if body.is_on_floor():
			if jump_sensor.can_jump_wall() or jump_sensor.can_jump_one_way(target.y):
				velocity_comp.jump()

	if jump_sensor and _climb_towards(body, target, dir_x):
		return


# --- Subir a por un objetivo que está más alto -------------------------------

## Si el objetivo está por encima, intenta alcanzarlo saltando: a la plataforma
## atravesable que tenga encima, hacia la más cercana si justo aquí no hay
## ninguna, o de un salto desde el borde en el que se acaba su suelo.
## Devuelve true si ha decidido el movimiento de este fotograma.
func _climb_towards(body: CharacterBody2D, target: Vector2, dir_x: float = 0.0) -> bool:
	if jump_sensor == null or climb_height <= 0.0:
		return false
	if not body.is_on_floor():
		# Subiendo a una plataforma: sube recto para no salirse de debajo de ella
		if _climbing and body.velocity.y < 0.0:
			velocity_comp.stop()
			return true
		return false
	_climbing = false

	var feet_y := TileHazards.body_rect(body).end.y
	if target.y > feet_y - CLIMB_MIN_HEIGHT:
		_detour_x = NAN
		return false

	# Tiene encima una plataforma a la que llega y que no queda más alta que el objetivo
	var top := _platform_top(body, body.global_position.x, feet_y, target.y)
	if not is_nan(top) and (is_nan(_detour_x) or absf(_detour_x - body.global_position.x) < 4.0):
		_detour_x = NAN
		_climbing = true
		velocity_comp.stop()
		_jump_onto(body, top, feet_y)
		return true

	# Va de camino a la plataforma que eligió para subir
	if not is_nan(_detour_x):
		var side := signf(_detour_x - body.global_position.x)
		if absf(_detour_x - body.global_position.x) < 3.0 or not _can_step(body, side):
			_detour_x = NAN
			return false
		velocity_comp.set_direction(Vector2(side, 0.0))
		return true

	# Su suelo se acaba hacia el objetivo y este está más arriba: salta desde el borde solo si hay suelo donde apoyarse
	if dir_x != 0.0 and not _floor_ahead(body, dir_x) and not TileHazards.danger_ahead(body, dir_x):
		if not jump_only_with_landing or _has_landing_ahead(body, dir_x):
			velocity_comp.jump()
			return true

	# Está debajo del objetivo sin nada encima: va a la plataforma más cercana por la que subir
	if dir_x == 0.0:
		var spot := _find_platform(body, body.global_position.x, feet_y, target.y, signf(target.x - body.global_position.x))
		if spot != Vector2.INF and _can_step(body, signf(spot.x - body.global_position.x)):
			_detour_x = spot.x
			velocity_comp.set_direction(Vector2(signf(spot.x - body.global_position.x), 0.0))
			return true
	return false


## Busca, alrededor de [param from_x], la plataforma atravesable más cercana a
## la que pueda subir. Devuelve un punto bajo ella (x) con su altura (y), o
## Vector2.INF. [param prefer] es el lado por el que empieza a mirar.
func _find_platform(body: CharacterBody2D, from_x: float, feet_y: float, target_y: float, prefer: float) -> Vector2:
	var first := prefer if prefer != 0.0 else 1.0
	for step in range(0, CLIMB_SCAN_STEPS + 1):
		for side: float in [first, -first]:
			var x := from_x + side * step * 16.0
			var top := _platform_top(body, x, feet_y, target_y)
			if is_nan(top):
				continue
			# Un tile más adentro si la plataforma sigue, para no saltar justo en su borde
			if not is_nan(_platform_top(body, x + side * 12.0, feet_y, target_y)):
				x += side * 12.0
			return Vector2(x, top)
	return Vector2.INF


## Altura (y global) de la plataforma atravesable que hay sobre el punto
## [param x], si llega a ella de un salto y no queda por encima de
## [param target_y]. NAN si no hay ninguna.
func _platform_top(body: CharacterBody2D, x: float, feet_y: float, target_y: float) -> float:
	var query := PhysicsRayQueryParameters2D.create(Vector2(x, feet_y - 6.0), Vector2(x, feet_y - climb_height), 1)
	query.exclude = [body.get_rid()]
	var hit := body.get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var layer := hit["collider"] as TileMapLayer
	var hit_position: Vector2 = hit["position"]
	var normal: Vector2 = hit["normal"]
	if not OneWayPlatforms.is_one_way_at(layer, hit_position, normal):
		return NAN
	var cell := layer.local_to_map(layer.to_local(hit_position - normal * 2.0))
	var top := layer.to_global(layer.map_to_local(cell)).y - layer.tile_set.tile_size.y * 0.5
	if top < target_y - 4.0 or feet_y - top > climb_height:
		return NAN
	return top


## Salta con la fuerza justa para quedar por encima de [param top].
func _jump_onto(body: CharacterBody2D, top: float, feet_y: float) -> void:
	# Un guardia atado a su plataforma no la deja para subir a otra
	if velocity_comp.has_method("is_bound") and velocity_comp.is_bound():
		return
	var needed := sqrt(2.0 * velocity_comp.gravity * (feet_y - top + 12.0))
	body.velocity.y = -maxf(needed, absf(velocity_comp.jump_velocity))


func _floor_ahead(body: CharacterBody2D, dir_x: float) -> bool:
	var from := body.global_position + Vector2(dir_x * 14.0, 0.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 48.0), body.collision_mask)
	query.exclude = [body.get_rid()]
	return not body.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## Comprueba si delante del robot hay suelo sólido o plataforma alcanzable donde aterrizar.
func _has_landing_ahead(body: CharacterBody2D, dir_x: float) -> bool:
	if dir_x == 0.0:
		return false
	var feet_y := TileHazards.body_rect(body).end.y
	var probe_x := body.global_position.x + dir_x * 24.0
	var top_y := feet_y - maxf(climb_height, 48.0)
	var query := PhysicsRayQueryParameters2D.create(Vector2(probe_x, top_y), Vector2(probe_x, feet_y + 48.0), 1)
	query.exclude = [body.get_rid()]
	return not body.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
