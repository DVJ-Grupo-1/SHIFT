class_name VisionNode
extends Node2D
## Visión de un enemigo y la luz que la representa.
##
## El cono (o círculo, con 360°) que ilumina es exactamente lo que el enemigo
## puede ver: las paredes tapan tanto la luz como la línea de visión. La
## detección no es instantánea: [method update_detection] va llenando una barra
## mientras el objetivo esté a la vista y solo al completarse pasa a ALERT.

signal awareness_changed(level: Awareness)
## La barra de detección se ha llenado (o un compañero ha dado la alarma).
signal player_spotted

enum Awareness { CALM, SUSPICIOUS, ALERT }

const GROUP := &"vision_nodes"

const CALM_COLOR := Color(1.0, 0.95, 0.8)
## Color en reposo cuando la alarma ya ha saltado en el nivel: siguen en guardia.
const ON_GUARD_COLOR := Color(1.0, 0.78, 0.5)
const SUSPICIOUS_COLOR := Color(1.0, 0.7, 0.2)
const ALERT_COLOR := Color(1.0, 0.25, 0.2)
const POSSESSED_COLOR := Color(0.45, 0.95, 1.0)

@export_group("Vision")
@export var vision_range := 170.0
@export_range(1.0, 360.0) var vision_angle := 80.0
@export var ray_step := 2.0
## Atajo para mirar a derecha/izquierda; internamente se usa [member facing_angle].
@export var facing_right := true:
	set(value):
		facing_right = value
		facing_angle = 0.0 if value else PI
## Si se asigna, el cono apunta hacia donde rote ese nodo (el cañón de la torreta).
@export var follow_node: Node2D
## Desplaza el punto desde el que se mira (y la luz) respecto al origen del enemigo.
@export var eye_offset := Vector2.ZERO
## Capas físicas que tapan la visión. Por defecto la 1 (World): las paredes ocultan al jugador.
@export_flags_2d_physics var occluder_mask: int = 1
## Cuerpo del propio enemigo, para que sus rayos no choquen consigo mismo.
@export var robot_body: CollisionObject2D

@export_group("Detection")
## Segundos viendo al jugador en el borde del rango para detectarlo.
@export var detection_time := 0.6
## Velocidad a la que se vacía la barra al dejar de verlo (en múltiplos del tiempo real).
@export var detection_decay := 2.0
## A quemarropa la barra se llena este número de veces más rápido.
@export var close_range_boost := 2.0
## Una vez alertado, ve este número de veces más lejos (las persecuciones no se cortan al instante).
@export var chase_range_multiplier := 1.5

@export_group("Light")
@export var light_enabled := true
@export var light_energy := 1.1
@export var light_shadows := true
## Posición del aviso ("!" / barra) respecto al enemigo.
@export var indicator_offset := Vector2(0.0, -24.0)

@export_group("Debug")
@export var show_vision := false
@export var show_debug := false
@export var vision_color := Color(1.0, 0.1, 0.1, 0.25)

@onready var vision_origin: Marker2D = $VisionOrigin
@onready var vision_polygon: Polygon2D = $VisionPolygon

## Dirección hacia la que mira, en radianes (0 = derecha).
var facing_angle := 0.0

var awareness: Awareness = Awareness.CALM
var detection_progress := 0.0
var player_detected := false
var is_possessed := false
## Aturdido (recién expulsado el jugador): ni ve ni detecta, y su luz parpadea.
var is_stunned := false
## Última posición en la que vio al objetivo.
var last_seen_position := Vector2.ZERO

var debug_rays: Array[Dictionary] = []

var _light: PointLight2D
var _indicator: AlertIndicator
var _is_dead := false
var _was_seeing := false


func _ready() -> void:
	add_to_group(GROUP)
	facing_angle = 0.0 if facing_right else PI
	if eye_offset != Vector2.ZERO:
		vision_origin.position = eye_offset

	vision_polygon.color = vision_color
	vision_polygon.visible = show_vision
	vision_polygon.z_index = 5

	_create_light()
	_indicator = AlertIndicator.new()
	_indicator.position = indicator_offset
	add_child(_indicator)

	# Un enemigo muerto deja de ver y apaga su luz
	var health := get_parent().get_node_or_null("HealthComponent") as HealthComponent
	if health:
		health.died.connect(_on_owner_died)


func _process(delta: float) -> void:
	if is_instance_valid(follow_node):
		facing_angle = follow_node.global_rotation

	_update_light(delta)
	_indicator.alerted = awareness == Awareness.ALERT and can_detect()
	_indicator.progress = get_detection_percentage() if awareness == Awareness.SUSPICIOUS else 0.0

	if show_vision or show_debug:
		update_vision()


# --- Consultas de visión ---------------------------------------------------

## ¿Puede ver a [param target] ahora mismo con su rango y ángulo normales?
func can_see_target(target: Node2D) -> bool:
	return _sees(target, vision_range)


## Versión para estados de persecución: además de responder si lo ve, mantiene
## el nivel de alerta, la alarma del nivel y la silueta del último avistamiento.
func track(target: Node2D) -> bool:
	var seeing := _sees(target, vision_range * chase_range_multiplier)
	if seeing:
		last_seen_position = target.global_position
		_set_awareness(Awareness.ALERT)
		LastSeenGhost.clear(self)
		var director := AlertDirector.get_instance(self)
		if director:
			director.report_sighting()
	elif _was_seeing:
		# Acaba de perderlo: deja la silueta donde lo vio por última vez y pasa a buscar
		_set_awareness(Awareness.SUSPICIOUS)
		LastSeenGhost.show_at(self, target, last_seen_position, get_instance_id())
	_was_seeing = seeing
	return seeing


func can_detect() -> bool:
	return not is_possessed and not is_stunned and not _is_dead


## ¿Tiene a [param target] a la vista ahora mismo, aunque vaya disfrazado de robot?
## Sirve para saber quién presencia algo sospechoso; no cambia el nivel de alerta.
func witnesses(target: Node2D) -> bool:
	var reach := vision_range * (chase_range_multiplier if awareness == Awareness.ALERT else 1.0)
	return _in_sight(target, reach)


func _sees(target: Node2D, max_range: float) -> bool:
	# Un jugador dentro de un huésped sin descubrir pasa por un compañero
	var possession := PossessionComponent.of(target)
	if possession and possession.is_disguised():
		return false
	return _in_sight(target, max_range)


func _in_sight(target: Node2D, max_range: float) -> bool:
	if not is_instance_valid(target) or not can_detect():
		return false

	var origin := vision_origin.global_position
	var to_target := target.global_position - origin

	# 1. Distancia
	if to_target.length() > max_range:
		return false

	# 2. Ángulo (con 360° no hay punto ciego)
	if vision_angle < 360.0:
		var forward := Vector2.RIGHT.rotated(facing_angle)
		if absf(forward.angle_to(to_target)) > deg_to_rad(vision_angle * 0.5):
			return false

	# 3. Línea de visión
	return _has_line_of_sight(origin, target.global_position)


## Rayo hasta [param to]. Las plataformas atravesables (one-way) no tapan la
## vista cuando se mira desde abajo, igual que el jugador puede subir a través de ellas.
func _has_line_of_sight(from: Vector2, to: Vector2) -> bool:
	var space := get_world_2d().direct_space_state
	var looking_up := to.y < from.y
	var start := from
	# Límite de plataformas seguidas que puede atravesar un mismo rayo
	for i in 6:
		var query := PhysicsRayQueryParameters2D.create(start, to, occluder_mask)
		if robot_body:
			query.exclude = [robot_body.get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return true
		if not (looking_up and _is_one_way_tile(hit)):
			return false
		# Continúa el rayo desde el otro lado de la plataforma
		start = hit.position + (to - from).normalized() * 12.0
		if (to - start).dot(to - from) <= 0.0:
			return true
	return false


func _is_one_way_tile(hit: Dictionary) -> bool:
	var layer := hit.get("collider") as TileMapLayer
	if layer == null:
		return false
	# La celda se deduce del punto de impacto (un paso hacia dentro del tile): los
	# tiles vecinos comparten cuerpo físico, así que el RID no identifica la celda.
	var inside: Vector2 = hit["position"] - hit["normal"] * 2.0
	var tile_data := layer.get_cell_tile_data(layer.local_to_map(layer.to_local(inside)))
	if tile_data == null:
		return false
	for i in tile_data.get_collision_polygons_count(0):
		if tile_data.is_collision_polygon_one_way(0, i):
			return true
	return false


# --- Detección gradual -----------------------------------------------------

## Llamar cada frame de física mientras el enemigo vigila: llena o vacía la barra.
func update_detection(target: Node2D, delta: float) -> void:
	if player_detected or not can_detect():
		return

	if can_see_target(target):
		last_seen_position = target.global_position
		var closeness := 1.0 - clampf(vision_origin.global_position.distance_to(target.global_position) / vision_range, 0.0, 1.0)
		detection_progress += delta * lerpf(1.0, close_range_boost, closeness)
		_set_awareness(Awareness.SUSPICIOUS)
	else:
		detection_progress = maxf(detection_progress - delta * detection_decay, 0.0)
		if detection_progress == 0.0:
			_set_awareness(Awareness.CALM)

	if detection_progress >= detection_time:
		alert()


## Da al jugador por detectado. Con [param propagate] avisa al director, que
## pone el nivel en alarma y llama a los enemigos cercanos.
func alert(propagate: bool = true) -> void:
	if player_detected or not can_detect():
		return
	player_detected = true
	detection_progress = detection_time
	_was_seeing = true
	# Avisado por un compañero o por un golpe: sabe dónde está el jugador en este momento
	var target := get_tree().get_first_node_in_group("player") as Node2D
	if target:
		last_seen_position = target.global_position
	_set_awareness(Awareness.ALERT)
	player_spotted.emit()
	if propagate:
		var director := AlertDirector.get_instance(self)
		if director:
			director.report_alert(self)


func reset_detection() -> void:
	detection_progress = 0.0
	player_detected = false
	_was_seeing = false
	_set_awareness(Awareness.CALM)


func get_detection_percentage() -> float:
	if detection_time <= 0.0:
		return 1.0 if player_detected else 0.0
	return clampf(detection_progress / detection_time, 0.0, 1.0)


## Mientras el jugador controla a este enemigo no detecta a nadie y su luz es cian.
func set_possessed(value: bool) -> void:
	is_possessed = value
	if value:
		detection_progress = 0.0
		player_detected = false
		_was_seeing = false
		_set_awareness(Awareness.CALM)


## Aturdido tras expulsar al jugador: pierde lo que sabía y no detecta hasta recuperarse.
func set_stunned(value: bool) -> void:
	is_stunned = value
	if value:
		detection_progress = 0.0
		player_detected = false
		_was_seeing = false
		_set_awareness(Awareness.CALM)


func _set_awareness(level: Awareness) -> void:
	if awareness == level:
		return
	awareness = level
	awareness_changed.emit(level)


func _on_owner_died() -> void:
	_is_dead = true
	_set_awareness(Awareness.CALM)
	_indicator.visible = false
	if _light:
		var tween := create_tween()
		tween.tween_property(_light, "energy", 0.0, 0.3)
		tween.tween_callback(_light.hide)


# --- Luz -------------------------------------------------------------------

func _create_light() -> void:
	if not light_enabled:
		return
	_light = PointLight2D.new()
	_light.texture = LightTextures.cone(vision_angle)
	_light.texture_scale = LightTextures.scale_for(vision_range)
	_light.color = CALM_COLOR
	_light.energy = light_energy
	_light.shadow_enabled = light_shadows
	_light.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	_light.position = vision_origin.position
	add_child(_light)


func _update_light(delta: float) -> void:
	if _light == null or _is_dead:
		return

	_light.global_rotation = facing_angle
	# Aturdido: la luz parpadea débil mientras se reinicia
	_light.energy = light_energy * (randf_range(0.0, 0.35) if is_stunned else 1.0)

	var target_color := ON_GUARD_COLOR if AlertDirector.alarm_was_raised(self) else CALM_COLOR
	if is_possessed:
		target_color = POSSESSED_COLOR
	elif awareness == Awareness.ALERT:
		target_color = ALERT_COLOR
	elif awareness == Awareness.SUSPICIOUS:
		target_color = target_color.lerp(SUSPICIOUS_COLOR, 0.5 + 0.5 * get_detection_percentage())

	var blend := clampf(10.0 * delta, 0.0, 1.0)
	_light.color = _light.color.lerp(target_color, blend)

	# En alerta la luz crece igual que el rango de persecución
	var reach := vision_range * (chase_range_multiplier if awareness == Awareness.ALERT else 1.0)
	_light.texture_scale = lerpf(_light.texture_scale, LightTextures.scale_for(reach), blend)


# --- Depuración ------------------------------------------------------------

func calculate_visibility() -> PackedVector2Array:
	var points := PackedVector2Array()
	debug_rays.clear()

	var space := get_world_2d().direct_space_state
	var origin := vision_origin.global_position
	var half_angle := deg_to_rad(vision_angle / 2.0)

	points.append(vision_polygon.to_local(origin))

	var angle := -half_angle
	while angle <= half_angle + 0.001:
		var direction := Vector2.RIGHT.rotated(facing_angle + angle)
		var endpoint := origin + direction * vision_range

		var query := PhysicsRayQueryParameters2D.create(origin, endpoint, occluder_mask)
		if robot_body:
			query.exclude = [robot_body.get_rid()]

		var hit := space.intersect_ray(query)
		var blocked := not hit.is_empty()
		if blocked:
			endpoint = hit.position

		points.append(vision_polygon.to_local(endpoint))
		debug_rays.append({"endpoint": endpoint, "blocked": blocked})

		angle += deg_to_rad(ray_step)

	return points


func update_vision() -> void:
	if not is_instance_valid(vision_origin):
		return
	vision_polygon.visible = show_vision
	vision_polygon.polygon = calculate_visibility()
	queue_redraw()


func _draw() -> void:
	if not show_debug:
		return

	var origin := to_local(vision_origin.global_position)
	for ray in debug_rays:
		var endpoint: Vector2 = to_local(ray["endpoint"])
		var blocked: bool = ray["blocked"]
		draw_line(origin, endpoint, Color.RED if blocked else Color.LIME_GREEN, 1.0)
		if blocked:
			draw_circle(endpoint, 3.0, Color.YELLOW)
	draw_circle(origin, 4.0, Color.CYAN)
