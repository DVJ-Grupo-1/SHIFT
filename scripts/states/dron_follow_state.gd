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
## Embestida: el dron se para un instante, sale recto hacia donde estaba el
## jugador, recorre [member swoop_distance] y sigue con su vuelo normal.
## Distancia a la que la lanza. 0 = no embiste.
@export var swoop_trigger: float = 110.0
## Segundos que se queda parado antes de embestir (el aviso).
@export var swoop_windup: float = 0.35
## Longitud de la embestida, en píxeles.
@export var swoop_distance: float = 70.0
## Cuánto más rápido va durante la embestida.
@export var swoop_speed: float = 4.0
## Segundos entre embestidas.
@export var swoop_cooldown: float = 2.0

@export_group("Smart")
## Probabilidad de que este dron salga «listo». Uno listo, en vez de la descarga
## corta de siempre, se para a cargarla (el anillo crece a la vista) y entonces
## se lanza encima del jugador para soltarla allí. 0 = ninguno, 1 = todos.
@export_range(0.0, 1.0) var smart_chance: float = 0.35
## Distancia a la que empieza a cargar.
@export var smart_trigger: float = 130.0
## Segundos que carga antes de lanzarse.
@export var smart_charge_time: float = 0.9
## Cuánto de la carga máxima alcanza (1 = el área más grande que puede hacer el jugador).
@export_range(0.0, 1.0) var smart_charge_ratio: float = 0.75
## Longitud máxima del salto encima del jugador, en píxeles.
@export var smart_dash_max: float = 150.0

## ¿Le ha tocado ser listo? Se decide una vez, al nacer.
var smart: bool = false
## Segundos que le quedan cargando (0 = no está cargando).
var _smart_charge_left: float = 0.0
## La embestida en curso acaba en descarga cargada.
var _smart_strike: bool = false

var _lost_time: float = 0.0
## Ya ha salido a rastrear en la dirección de huida (solo lo hace una vez).
var _trailed: bool = false


func _init() -> void:
	# Volando barre más terreno: vigila menos rato y rastrea algo más lejos que los de a pie
	search_time = 3.5
	pursue_distance = 120.0

var _hover_time: float = 0.0
## Segundos que le quedan parado antes de embestir (0 = no está avisando).
var _swoop_windup_left: float = 0.0
## Píxeles que le quedan por recorrer de la embestida (0 = no está embistiendo).
var _swoop_left: float = 0.0
var _swoop_ready_in: float = 0.0
var _swoop_dir: Vector2 = Vector2.ZERO

func _ready() -> void:
	smart = randf() < smart_chance


func enter(msg: Dictionary = {}) -> void:
	_smart_charge_left = 0.0
	_smart_strike = false
	_swoop_windup_left = 0.0
	_swoop_left = 0.0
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

	# Dron listo cargando la descarga: quieto, con el anillo creciendo
	if _smart_charge_left > 0.0:
		_update_smart_charge(delta, body)
		if is_instance_valid(player) and vision_node:
			vision_node.track(player)
		return

	# Embestida en curso: parado avisando, o recto hacia donde estaba el jugador
	if _swoop_windup_left > 0.0 or _swoop_left > 0.0:
		_update_swoop(delta, body)
		if is_instance_valid(player) and vision_node:
			vision_node.track(player)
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

	var drone_attack := attack_comp as DronAttackComponent
	if smart and can_see_player and drone_attack and _swoop_ready_in <= 0.0 \
			and body.global_position.distance_to(last_known_position) <= smart_trigger and drone_attack.ai_charge_begin():
		_smart_charge_left = maxf(smart_charge_time, 0.001)
		velocity_comp.stop()
		return

	# Uno listo se guarda la descarga para el salto: no la gasta de cerca
	var saves_attack := smart and drone_attack != null
	if can_see_player and attack_comp and not saves_attack and attack_comp.is_in_range(body.global_position, last_known_position):
		attack_comp.try_attack(last_known_position - body.global_position)
		if attack_comp.should_lock_movement():
			velocity_comp.stop()
			return

	var dist := body.global_position.distance_to(last_known_position)

	if not smart and can_see_player and swoop_trigger > 0.0 and dist <= swoop_trigger and _swoop_ready_in <= 0.0:
		_swoop_windup_left = maxf(swoop_windup, 0.001)
		Sfx.play(self, Sfx.Id.CHARGE_UP, body.global_position, 1.8, -4.0)
		_swoop_dir = (player.global_position - body.global_position).normalized()
		velocity_comp.stop()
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


func _update_swoop(delta: float, body: CharacterBody2D) -> void:
	if _swoop_windup_left > 0.0:
		# Aviso: quieto un instante, ya encarado hacia donde va a salir
		velocity_comp.stop()
		_swoop_windup_left -= delta
		if _swoop_windup_left <= 0.0:
			_swoop_left = swoop_distance
			Sfx.play(self, Sfx.Id.DRONE_WHOOSH, body.global_position)
			velocity_comp.speed_multiplier = swoop_speed
		return

	velocity_comp.set_direction(_swoop_dir)
	_swoop_left -= body.velocity.length() * delta
	# Termina al recorrer la distancia o si choca con algo
	if _swoop_left <= 0.0 or body.get_slide_collision_count() > 0:
		_swoop_left = 0.0
		if _smart_strike:
			# Ha caído encima: suelta lo que traía cargado
			_smart_strike = false
			var drone_attack := attack_comp as DronAttackComponent
			if drone_attack:
				drone_attack.ai_charge_release(smart_charge_ratio)
		_swoop_ready_in = swoop_cooldown
		velocity_comp.speed_multiplier = 1.0
		velocity_comp.stop()
		current_path.clear()
		recalc_timer = 0.0


## Carga quieto y, al terminar, sale disparado hacia donde esté el jugador en
## ese momento (o hacia donde lo vio por última vez) para descargar encima.
func _update_smart_charge(delta: float, body: CharacterBody2D) -> void:
	velocity_comp.stop()
	_smart_charge_left -= delta
	var drone_attack := attack_comp as DronAttackComponent
	if drone_attack:
		drone_attack.ai_charge_update((1.0 - _smart_charge_left / maxf(smart_charge_time, 0.001)) * smart_charge_ratio)
	if _smart_charge_left > 0.0:
		return
	_smart_charge_left = 0.0
	var target := player.global_position if is_instance_valid(player) else last_known_position
	var offset := target - body.global_position
	_swoop_dir = offset.normalized() if offset.length() > 1.0 else Vector2.DOWN
	_swoop_left = clampf(offset.length(), 8.0, smart_dash_max)
	_smart_strike = true
	velocity_comp.speed_multiplier = swoop_speed
	Sfx.play(self, Sfx.Id.DRONE_WHOOSH, body.global_position)


func _follow_path(body: CharacterBody2D) -> void:
	if current_path.is_empty():
		velocity_comp.stop()
		return
		
	var next_point := current_path[0]
	velocity_comp.set_direction(next_point - body.global_position)
	
	if body.global_position.distance_to(next_point) < 10.0:
		current_path.pop_front()
