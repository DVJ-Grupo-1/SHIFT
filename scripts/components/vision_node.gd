class_name VisionNode
extends Node2D
## Visión de un enemigo y la luz que la representa.
##
## El cono (o círculo, con 360°) que ilumina es exactamente lo que el enemigo
## puede ver: las paredes tapan tanto la luz como la línea de visión. La
## detección no es instantánea: [method update_detection] va llenando una barra
## mientras el objetivo esté a la vista y solo al completarse pasa a ALERT.

signal awareness_changed(level: Awareness)
## La barra de detección se ha llenado (o el enemigo detecta al instante en alarma/guardia).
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
## Cono de foco: hacia donde mira ve hasta esta distancia, más lejos que el
## resto de su visión (pensado para la visión de 360° de las torretas, cuyo
## cañón marca hacia dónde mira). 0 = sin foco.
@export var focus_range := 0.0
## Apertura del cono de foco, en grados.
@export_range(1.0, 180.0) var focus_angle := 50.0
## Atajo para mirar a derecha/izquierda; internamente se usa [member facing_angle].
@export var facing_right := true:
	set(value):
		facing_right = value
		facing_angle = 0.0 if value else PI
## Si se asigna, el cono apunta hacia donde rote ese nodo (el cañón de la torreta).
@export var follow_node: Node2D
## Punto desde el que se mira (y del que sale la luz) respecto al origen del enemigo.
## Si se deja a cero se centra solo en el dibujo del robot.
@export var eye_offset := Vector2.ZERO
## Radio del círculo que el enemigo percibe (e ilumina) a su alrededor aunque
## no esté mirando hacia ahí: el cono nace de ese círculo, no de un punto.
@export var near_radius := 14.0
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

@export_group("Alarm Mode")
## Multiplicador aplicado a [member vision_range] durante el modo alarma (visión 360°).
@export var alarm_range_multiplier := 1.25
## Rango fijo opcional (en px) durante el modo alarma. Si es > 0, sustituye a vision_range * alarm_range_multiplier.
@export var alarm_vision_range_override := 0.0
## Activa el círculo exterior de visión condicional en modo alarma (solo da la posición si otro enemigo ve al jugador y hay línea de visión).
@export var alarm_extra_vision_enabled := true
## Multiplicador aplicado a [member vision_range] para el círculo condicional en modo alarma.
@export var alarm_extra_range_multiplier := 1.75
## Rango fijo opcional (en px) para el círculo condicional. Si es > 0, sustituye a vision_range * alarm_extra_range_multiplier.
@export var alarm_extra_range_override := 0.0
## Tinte rojo de la visión principal mientras el modo alarma está activo.
@export var alarm_light_color: Color = ALERT_COLOR
## Tinte más claro para el círculo exterior condicional en modo alarma.
@export var alarm_extra_light_color: Color = Color(1.0, 0.62, 0.58)
## Energía de la luz del círculo condicional (más tenue que la visión principal).
@export_range(0.0, 1.5) var alarm_extra_light_energy: float = 0.4

@export_group("Light")
@export var light_enabled := true
@export var light_energy := 1.1
@export var light_shadows := true
## Si está activo, al poseer a este enemigo su luz se vuelve una circunferencia completa de 360°.
@export var possessed_full_light := false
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
## Verdadero solo mientras este enemigo ve al jugador directamente con su visión principal/persecución (no mediante el círculo condicional).
var is_direct_spotter := false
var is_possessed := false
## Aturdido (recién expulsado el jugador): ni ve ni detecta, y su luz parpadea.
var is_stunned := false
## Última posición en la que vio al objetivo.
var last_seen_position := Vector2.ZERO
## Hacia dónde se movía el objetivo cuando lo perdió de vista (normalizada), o
## cero si estaba quieto. Los estados de persecución la usan para rastrear un
## poco en esa dirección antes de rendirse.
var escape_direction := Vector2.ZERO

## Desplazamiento por fotograma (px) por debajo del cual se da al objetivo por quieto.
const ESCAPE_MIN_MOTION := 0.4
var _track_prev := Vector2.ZERO
var _track_has_prev := false
var _track_motion := Vector2.ZERO

var debug_rays: Array[Dictionary] = []

var _light: PointLight2D
var _normal_light_texture: Texture2D
var _alarm_light_texture: Texture2D
var _alarm_extra_light: PointLight2D
## Luz del cono de foco (solo si hay [member focus_range]); se suma a la otra
## dentro del círculo, por eso va más floja.
const FOCUS_LIGHT_ENERGY := 0.7
var _focus_light: PointLight2D
var _indicator: AlertIndicator
var _is_dead := false
var _was_seeing := false
var _eye := Vector2.ZERO
var _eye_sprite: AnimatedSprite2D


func _ready() -> void:
	add_to_group(GROUP)
	facing_angle = 0.0 if facing_right else PI
	_locate_eye()
	_place_eye()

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

	# Los enemigos del grupo "antivirus" llevan su escudo a la vista
	if PossessionComponent.has_antivirus(get_parent()):
		var shield := AntivirusShield.new()
		shield.position = vision_origin.position
		get_parent().add_child.call_deferred(shield)
	# Y todos, el anillo que avisa de que no admiten al virus que acaba de salir de ellos
	if get_parent().has_node("StateMachine"):
		var lock := AntivirusShield.new()
		lock.repeat_lock = true
		lock.position = vision_origin.position
		get_parent().add_child.call_deferred(lock)


func _process(delta: float) -> void:
	if is_instance_valid(follow_node):
		facing_angle = follow_node.global_rotation
	_place_eye()

	_update_light(delta)
	_indicator.alerted = awareness == Awareness.ALERT and can_detect()
	_indicator.progress = get_detection_percentage() if awareness == Awareness.SUSPICIOUS else 0.0

	if show_vision or show_debug:
		update_vision()


# --- Consultas de visión ---------------------------------------------------

func is_alarm_active() -> bool:
	return AlertDirector.is_alarm_active(self)


func get_alarm_range() -> float:
	if alarm_vision_range_override > 0.0:
		return alarm_vision_range_override
	return vision_range * maxf(alarm_range_multiplier, 0.0)


func get_alarm_extra_range() -> float:
	if not alarm_extra_vision_enabled:
		return 0.0
	if alarm_extra_range_override > 0.0:
		return alarm_extra_range_override
	return vision_range * maxf(alarm_extra_range_multiplier, 0.0)


func get_effective_angle() -> float:
	if is_alarm_active() and can_detect():
		return 360.0
	return vision_angle


func get_base_vision_range() -> float:
	if is_alarm_active() and can_detect():
		return get_alarm_range()
	return vision_range


func get_chase_vision_range() -> float:
	var chase_reach := vision_range * chase_range_multiplier
	if is_alarm_active():
		return maxf(get_alarm_range(), chase_reach)
	return chase_reach


## ¿Puede ver a [param target] ahora mismo (incluye el círculo condicional en modo alarma)?
func can_see_target(target: Node2D) -> bool:
	if _sees(target, get_base_vision_range()):
		return true
	return _sees_in_extra_circle(target)


## Versión para estados de persecución: además de responder si lo ve, mantiene
## el nivel de alerta, la alarma del nivel y la silueta del último avistamiento.
func track(target: Node2D) -> bool:
	var direct_seeing := _sees(target, get_chase_vision_range())
	is_direct_spotter = direct_seeing
	var seeing := direct_seeing or _sees_in_extra_circle(target)
	if seeing:
		# Desplazamiento suavizado entre fotogramas: vale igual a pie, en dash o dentro de un huésped
		if _track_has_prev:
			_track_motion = _track_motion.lerp(target.global_position - _track_prev, 0.3)
		_track_prev = target.global_position
		_track_has_prev = true
		last_seen_position = target.global_position
		_set_awareness(Awareness.ALERT)
		LastSeenGhost.clear(self)
		var director := AlertDirector.get_instance(self)
		if director:
			director.report_sighting()
	elif _was_seeing:
		# Acaba de perderlo: deja la silueta donde lo vio por última vez y pasa a buscar
		escape_direction = _track_motion.normalized() if _track_motion.length() >= ESCAPE_MIN_MOTION else Vector2.ZERO
		_track_motion = Vector2.ZERO
		_track_has_prev = false
		_set_awareness(Awareness.SUSPICIOUS)
		LastSeenGhost.show_at(self, target, last_seen_position, get_instance_id())
	_was_seeing = seeing
	return seeing


## Punto hasta el que rastrear: [param distance] px desde el último avistamiento
## en la dirección de huida, acortado si hay un muro por medio.
func escape_point(distance: float) -> Vector2:
	var to := last_seen_position + escape_direction * distance
	if escape_direction == Vector2.ZERO or not is_inside_tree():
		return last_seen_position
	var query := PhysicsRayQueryParameters2D.create(last_seen_position, to, 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	var reach := maxf(last_seen_position.distance_to(hit["position"]) - 14.0, 0.0)
	return last_seen_position + escape_direction * reach


func can_detect() -> bool:
	return not is_possessed and not is_stunned and not _is_dead


## ¿Tiene a [param target] a la vista ahora mismo, aunque vaya disfrazado de robot?
## Sirve para saber quién presencia algo sospechoso; no cambia el nivel de alerta.
func witnesses(target: Node2D) -> bool:
	var reach := vision_range * (chase_range_multiplier if awareness == Awareness.ALERT else 1.0)
	return _in_sight(target, reach)


func _sees(target: Node2D, max_range: float) -> bool:
	var possession := PossessionComponent.of(target)
	if possession and possession.is_in_inactive_host():
		return false
	return _in_sight(target, max_range)


## Círculo condicional de alarma: 360°, mayor alcance, solo detecta si otro enemigo
## ve directamente al jugador ahora mismo y si este enemigo tiene línea de visión libre.
func _sees_in_extra_circle(target: Node2D) -> bool:
	if not is_alarm_active() or not alarm_extra_vision_enabled:
		return false
	if not is_instance_valid(target) or not can_detect():
		return false
	var extra_range := get_alarm_extra_range()
	if extra_range <= 0.0:
		return false
	var possession := PossessionComponent.of(target)
	if possession and possession.is_in_inactive_host():
		return false
	if not _has_other_spotter():
		return false
	var origin := vision_origin.global_position
	if origin.distance_to(target.global_position) > extra_range:
		return false
	return _has_line_of_sight(origin, target.global_position)


func _has_other_spotter() -> bool:
	if not is_inside_tree():
		return false
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as VisionNode
		if other == null or other == self or not other.can_detect():
			continue
		if other.is_direct_spotter:
			return true
	return false


func _in_sight(target: Node2D, max_range: float) -> bool:
	if not is_instance_valid(target) or not can_detect():
		return false

	var origin := vision_origin.global_position
	var to_target := target.global_position - origin

	# 1. Distancia (dentro del cono de foco llega más lejos, en la misma proporción)
	if to_target.length() > max_range * _reach_at(to_target.angle()) / maxf(vision_range, 1.0):
		return false

	# 2. Ángulo (con 360° o en modo alarma no hay punto ciego; pegado al enemigo tampoco)
	var effective_angle := get_effective_angle()
	if effective_angle < 360.0 and to_target.length() > near_radius:
		var forward := Vector2.RIGHT.rotated(facing_angle)
		if absf(forward.angle_to(to_target)) > deg_to_rad(effective_angle * 0.5):
			return false

	# 3. Línea de visión
	return _has_line_of_sight(origin, target.global_position)


## Alcance de la visión en la dirección [param angle] (global): el del cono de
## foco si cae dentro de él, el normal si no.
func _reach_at(angle: float) -> float:
	if focus_range > vision_range and absf(angle_difference(facing_angle, angle)) <= deg_to_rad(focus_angle * 0.5):
		return focus_range
	return vision_range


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
	# Plataformas sueltas (las del menú) se marcan con el meta «one_way»
	var collider := hit.get("collider") as Object
	if collider and collider.has_meta(&"one_way"):
		return true
	return OneWayPlatforms.is_one_way_at(hit.get("collider") as TileMapLayer, hit["position"], hit["normal"])


# --- Detección gradual -----------------------------------------------------

## Llamar cada frame de física mientras el enemigo vigila: llena o vacía la barra.
func update_detection(target: Node2D, delta: float) -> void:
	if player_detected or not can_detect():
		return

	if can_see_target(target):
		last_seen_position = target.global_position
		var to_target := target.global_position - vision_origin.global_position
		# Al fondo del cono de foco tarda lo mismo que en el borde del círculo
		var closeness := 1.0 - clampf(to_target.length() / _reach_at(to_target.angle()), 0.0, 1.0)
		detection_progress += delta * lerpf(1.0, close_range_boost, closeness)
		_set_awareness(Awareness.SUSPICIOUS)
	else:
		detection_progress = maxf(detection_progress - delta * detection_decay, 0.0)
		if detection_progress == 0.0:
			_set_awareness(Awareness.CALM)

	if detection_progress >= detection_time:
		alert()


## Da al jugador por detectado. Con [param propagate] activa el modo alarma del nivel
## (sin avisar ni revelar la posición a otros enemigos).
func alert(propagate: bool = true) -> void:
	if player_detected or not can_detect():
		return
	player_detected = true
	detection_progress = detection_time
	_was_seeing = true
	var target := get_tree().get_first_node_in_group("player") as Node2D
	if target:
		last_seen_position = target.global_position
		is_direct_spotter = _sees(target, get_chase_vision_range())
	else:
		is_direct_spotter = false
	_set_awareness(Awareness.ALERT)
	player_spotted.emit()
	if propagate:
		var director := AlertDirector.get_instance(self)
		if director:
			director.report_alert(self)


func reset_detection() -> void:
	detection_progress = 0.0
	player_detected = false
	is_direct_spotter = false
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
		is_direct_spotter = false
		_was_seeing = false
		_set_awareness(Awareness.CALM)


## Aturdido tras expulsar al jugador: pierde lo que sabía y no detecta hasta recuperarse.
func set_stunned(value: bool) -> void:
	is_stunned = value
	if value:
		detection_progress = 0.0
		player_detected = false
		is_direct_spotter = false
		_was_seeing = false
		_set_awareness(Awareness.CALM)


func _set_awareness(level: Awareness) -> void:
	if awareness == level:
		return
	awareness = level
	awareness_changed.emit(level)


func _on_owner_died() -> void:
	_is_dead = true
	is_direct_spotter = false
	_set_awareness(Awareness.CALM)
	_indicator.visible = false
	for light: PointLight2D in [_light, _focus_light, _alarm_extra_light]:
		if light:
			var tween := create_tween()
			tween.tween_property(light, "energy", 0.0, 0.3)
			tween.tween_callback(light.hide)


# --- Origen de la visión -----------------------------------------------------

## Calcula dónde está el "ojo": el centro del dibujo del robot, no el origen del
## nodo (que en muchos sprites cae en un borde o fuera del cuerpo).
func _locate_eye() -> void:
	_eye = eye_offset
	_eye_sprite = null
	if eye_offset != Vector2.ZERO:
		return

	for child in get_parent().get_children():
		var animated := child as AnimatedSprite2D
		if animated == null or animated.sprite_frames == null:
			continue
		var frames := animated.sprite_frames
		var animation: StringName = animated.animation
		if not frames.has_animation(animation):
			animation = frames.get_animation_names()[0]
		var texture := frames.get_frame_texture(animation, 0)
		var image := texture.get_image() if texture else null
		if image == null or image.is_empty():
			break
		# Centro de la parte dibujada del fotograma, en coordenadas del sprite
		var used := image.get_used_rect()
		var center := Vector2(used.position) + Vector2(used.size) * 0.5
		if animated.centered:
			center -= Vector2(image.get_size()) * 0.5
		_eye = (center + animated.offset) * animated.scale
		_eye_sprite = animated
		return

	# Sin sprite legible: el centro de su colisión
	for child in get_parent().get_children():
		var collision := child as CollisionShape2D
		if collision:
			_eye = collision.position
			return


## Coloca el origen de la visión y la luz; se refleja cuando el sprite se voltea.
func _place_eye() -> void:
	var eye := _eye
	if is_instance_valid(_eye_sprite):
		if _eye_sprite.flip_h:
			eye.x = -eye.x
		eye += _eye_sprite.position
	if vision_origin.position != eye:
		vision_origin.position = eye
		if _light:
			_light.position = eye
		if _focus_light:
			_focus_light.position = eye
		if _alarm_extra_light:
			_alarm_extra_light.position = eye


# --- Luz -------------------------------------------------------------------

func _create_light() -> void:
	if not light_enabled:
		return
	_normal_light_texture = LightTextures.cone(vision_angle, vision_range, near_radius)
	_alarm_light_texture = LightTextures.cone(360.0, vision_range, near_radius)

	_light = PointLight2D.new()
	# Textura a tamaño real (un texel por píxel del mundo) y sin suavizado: pixel art
	_light.texture = _normal_light_texture
	_light.texture_scale = 1.0 / maxf(absf(global_scale.x), 0.001)
	_light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_light.color = CALM_COLOR
	_light.energy = light_energy
	_light.shadow_enabled = light_shadows
	_light.shadow_filter = Light2D.SHADOW_FILTER_NONE # sombras de borde nítido
	_light.position = vision_origin.position
	add_child(_light)

	_alarm_extra_light = PointLight2D.new()
	_alarm_extra_light.texture = _alarm_light_texture
	_alarm_extra_light.texture_scale = 1.0
	_alarm_extra_light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_alarm_extra_light.color = alarm_extra_light_color
	_alarm_extra_light.energy = 0.0
	_alarm_extra_light.shadow_enabled = light_shadows
	_alarm_extra_light.shadow_filter = Light2D.SHADOW_FILTER_NONE
	_alarm_extra_light.position = vision_origin.position
	_alarm_extra_light.visible = false
	add_child(_alarm_extra_light)

	if focus_range > vision_range:
		# El cono de foco se ve: una segunda luz, más larga, hacia donde mira
		_focus_light = PointLight2D.new()
		_focus_light.texture = LightTextures.cone(focus_angle, focus_range, near_radius)
		_focus_light.texture_scale = 1.0
		_focus_light.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_focus_light.color = CALM_COLOR
		_focus_light.energy = light_energy * FOCUS_LIGHT_ENERGY
		_focus_light.shadow_enabled = light_shadows
		_focus_light.shadow_filter = Light2D.SHADOW_FILTER_NONE
		_focus_light.position = vision_origin.position
		add_child(_focus_light)


func _update_light(delta: float) -> void:
	if _light == null or _is_dead:
		return

	var alarm_active := is_alarm_active() and can_detect()
	var full_circle_light := alarm_active or (is_possessed and possessed_full_light)
	var desired_texture := _alarm_light_texture if full_circle_light else _normal_light_texture
	if desired_texture and _light.texture != desired_texture:
		_light.texture = desired_texture

	_light.global_rotation = facing_angle
	# Aturdido: la luz parpadea débil mientras se reinicia
	_light.energy = light_energy * (randf_range(0.0, 0.35) if is_stunned else 1.0)

	var target_color := ON_GUARD_COLOR if AlertDirector.alarm_was_raised(self) else CALM_COLOR
	if is_possessed:
		target_color = POSSESSED_COLOR
	elif alarm_active:
		target_color = alarm_light_color
	elif awareness == Awareness.ALERT:
		target_color = ALERT_COLOR
	elif awareness == Awareness.SUSPICIOUS:
		target_color = target_color.lerp(SUSPICIOUS_COLOR, 0.5 + 0.5 * get_detection_percentage())

	var blend := clampf(10.0 * delta, 0.0, 1.0)
	_light.color = _light.color.lerp(target_color, blend)

	# En alarma o persecución la luz crece igual que el rango efectivo, compensando la escala del padre (ej. BigDron a 0.5)
	var parent_scale := maxf(absf(global_scale.x), 0.001)
	var reach := vision_range
	if not is_possessed:
		if awareness == Awareness.ALERT:
			reach = get_chase_vision_range()
		elif alarm_active:
			reach = get_alarm_range()
	_light.texture_scale = lerpf(_light.texture_scale, (reach / maxf(vision_range, 1.0)) / parent_scale, blend)

	if _focus_light:
		_focus_light.global_rotation = facing_angle
		_focus_light.energy = _light.energy * FOCUS_LIGHT_ENERGY
		_focus_light.color = _light.color
		_focus_light.texture_scale = _light.texture_scale

	if _alarm_extra_light:
		var extra_range := get_alarm_extra_range()
		var show_extra := alarm_active and alarm_extra_vision_enabled and extra_range > reach
		var target_extra_energy := alarm_extra_light_energy if show_extra else 0.0
		_alarm_extra_light.energy = lerpf(_alarm_extra_light.energy, target_extra_energy, blend)
		_alarm_extra_light.visible = _alarm_extra_light.energy > 0.01
		if show_extra:
			_alarm_extra_light.color = alarm_extra_light_color
			_alarm_extra_light.texture_scale = lerpf(
				_alarm_extra_light.texture_scale,
				(extra_range / maxf(vision_range, 1.0)) / parent_scale,
				blend
			)


# --- Depuración ------------------------------------------------------------

func calculate_visibility() -> PackedVector2Array:
	var points := PackedVector2Array()
	debug_rays.clear()

	var space := get_world_2d().direct_space_state
	var origin := vision_origin.global_position
	var effective_angle := get_effective_angle()
	var half_angle := deg_to_rad(effective_angle / 2.0)
	var range_scale := get_base_vision_range() / maxf(vision_range, 1.0)
	if awareness == Awareness.ALERT and can_detect():
		range_scale = get_chase_vision_range() / maxf(vision_range, 1.0)

	# Con visión de 360° el contorno es un círculo cerrado: sin el vértice del
	# ojo y sin repetir el último rayo sobre el primero. Si no, el polígono se
	# pisa a sí mismo, no se puede triangular y parpadea.
	var full_circle := effective_angle >= 359.5
	if not full_circle:
		points.append(vision_polygon.to_local(origin))
	var last_angle := half_angle - deg_to_rad(ray_step) * 0.5 if full_circle else half_angle + 0.001

	var angle := -half_angle
	while angle <= last_angle:
		var direction := Vector2.RIGHT.rotated(facing_angle + angle)
		var endpoint := origin + direction * (_reach_at(facing_angle + angle) * range_scale)

		# Igual que al detectar (_has_line_of_sight): mirando hacia arriba, las
		# plataformas atravesables no tapan, así lo pintado es lo que de verdad ve
		var blocked := false
		var start := origin
		for i in 6:
			var query := PhysicsRayQueryParameters2D.create(start, endpoint, occluder_mask)
			if robot_body:
				query.exclude = [robot_body.get_rid()]
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			if not (direction.y < 0.0 and _is_one_way_tile(hit)):
				blocked = true
				endpoint = hit.position
				break
			start = hit.position + direction * 12.0
			if (endpoint - start).dot(direction) <= 0.0:
				break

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
	if is_alarm_active() and alarm_extra_vision_enabled and can_detect():
		var extra_r := get_alarm_extra_range()
		if extra_r > 0.0:
			draw_arc(origin, extra_r, 0.0, TAU, 64, Color(alarm_extra_light_color, 0.35), 1.0)
	for ray in debug_rays:
		var endpoint: Vector2 = to_local(ray["endpoint"])
		var blocked: bool = ray["blocked"]
		draw_line(origin, endpoint, Color.RED if blocked else Color.LIME_GREEN, 1.0)
		if blocked:
			draw_circle(endpoint, 3.0, Color.YELLOW)
	draw_circle(origin, 4.0, Color.CYAN)
