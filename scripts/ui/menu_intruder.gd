class_name MenuIntruder
extends Node2D
## El «nivel» del menú principal. Cuando el jugador hackea el rótulo, aquí
## aparece el prota de verdad ([code]Prota.tscn[/code]) y el menú se juega como
## cualquier nivel: los rótulos y botones son plataformas atravesables, los
## bordes de la pantalla son paredes y entran drones reales por los lados. Los
## botones se siguen pulsando con el ratón: el salto de infección no los activa.
##
## Aquí no hay mecánicas propias: solo el escenario. Movimiento, salto de
## infección, posesión, daño y muerte son los del juego.
##
## Vive en el mismo lienzo de baja resolución que el menú. Si el menú estuviera
## a otra escala, [member ui_scale] dice cuántos píxeles de menú hay por cada
## píxel suyo.

## Cambia el control sobre el que está de pie (null = ninguno o el suelo).
signal stood_on(control: Control)
## Lo han matado: empieza la animación de muerte.
signal died
## Ha terminado de morir y ya no está en el menú.
signal gone

const PROTA := preload("res://scenes/characters/player.tscn")
const DRONE := preload("res://scenes/characters/small_drone.tscn")
## Capa de las plataformas del menú (la que pisa el prota), y capa extra de los
## bordes de la pantalla.
const LAYER_SOLID := 1
const LAYER_EDGE := 2
## Drones que entran por los lados mientras el virus anda suelto: pocos y espaciados.
const DRONE_FIRST := 7.0
const DRONE_EVERY := 10.0
const DRONE_LIMIT := 3
## Lo que dura la animación de muerte antes de que el menú se recomponga.
const DEATH_TIME := 1.4
## Retirada de los drones al morir el virus.
const RETREAT_SPEED := 110.0
const RETREAT_ACCEL := 160.0
## Cono de visión de los drones, a la vista: aquí no hay oscuridad que lo marque.
const VISION_COLOR := Color(1.0, 0.2, 0.2, 0.2)

## Píxeles de menú por cada píxel de este mundo.
var ui_scale: float = 1.0

var _platforms: Dictionary = {}
## Franja vertical con color (inicio y fin, de 0 a 1) del sprite de cada botón.
var _opaque_rows: Dictionary = {}
var _edges: Array[StaticBody2D] = []
var _prota: Prota
var _drones: Array[Node2D] = []
## Drones que se están retirando tras la muerte del virus.
var _leaving: Array[Node2D] = []
var _standing: Control
var _drone_in: float = DRONE_FIRST
var _dying: float = 0.0
## Hasta que toca el suelo por primera vez no pisa las plataformas del menú.
var _landed: bool = true
var _prota_mask: int = 1


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in 3:
		_edges.append(_solid(LAYER_SOLID | LAYER_EDGE, false))
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()


## ¿Ya ha entrado en el menú?
func is_inside() -> bool:
	return is_instance_valid(_prota)


## El prota que anda por el menú (null si no ha entrado).
func prota() -> Prota:
	return _prota if is_instance_valid(_prota) else null


## ¿Está dentro y vivo?
func is_alive() -> bool:
	return is_inside() and _dying <= 0.0


## Controles (rótulos y botones) que hacen de plataforma. Sustituye a los anteriores.
func track(controls: Array[Control]) -> void:
	for control: Control in _platforms.keys():
		if not controls.has(control):
			(_platforms[control] as StaticBody2D).queue_free()
			_platforms.erase(control)
	for control in controls:
		if not _platforms.has(control):
			var platform := _solid(LAYER_SOLID, true)
			platform.set_meta(&"control", control)
			platform.set_meta(&"one_way", true)
			_platforms[control] = platform
	_sync_platforms()


## El prota sale por [param ui_point] (coordenadas del menú) y cae hasta el suelo.
func breach(ui_point: Vector2) -> void:
	if is_inside():
		return
	var from := ui_point / ui_scale
	_prota = PROTA.instantiate() as Prota
	_prota.standalone = true
	_prota.position = from
	add_child(_prota)
	# Cae hasta el suelo de la pantalla atravesando rótulos y botones: sobre el
	# rótulo quedaría muy arriba y encima del tutorial
	_landed = false
	_prota_mask = _prota.collision_mask
	_prota.collision_mask = LAYER_EDGE
	_prota.velocity = Vector2(0.0, -120.0)
	_prota.health_comp.died.connect(_on_prota_died)
	_prota.swarm.gather_from(from)
	_drone_in = DRONE_FIRST
	_dying = 0.0
	Sfx.play(self, Sfx.Id.SPAWN)
	sparks(ui_point, ParticleFX.Kind.EJECT, ParticleFX.PLAYER_COLOR)


## Saca al prota del menú, que queda como antes de la brecha. Los drones se
## retiran por su cuenta (ver [method _retreat]).
func clear() -> void:
	if is_instance_valid(_prota):
		_prota.queue_free()
	_prota = null
	_retreat()
	_dying = 0.0
	Engine.time_scale = 1.0
	_set_standing(null)


## Ráfaga de partículas en [param ui_point] (coordenadas del menú).
func sparks(ui_point: Vector2, kind: ParticleFX.Kind, color: Color, direction: Vector2 = Vector2.ZERO) -> void:
	ParticleFX.burst(self, kind, ui_point / ui_scale, direction, color)


func _physics_process(delta: float) -> void:
	_sync_platforms()
	_fly_away(delta)
	if not is_inside():
		return
	if _dying > 0.0:
		_dying -= delta
		if _dying <= 0.0:
			clear()
			gone.emit()
		return
	if not _landed and _prota.is_on_floor():
		_landed = true
		_prota.collision_mask = _prota_mask
	_update_standing()
	_rally_drones()
	_drone_in -= delta
	if _drone_in <= 0.0:
		_drone_in = DRONE_EVERY
		if Enemies.alive(self).size() < DRONE_LIMIT:
			_spawn_drone()


## Un dron real entra volando por un lado de la pantalla.
func _spawn_drone() -> void:
	var size := get_viewport_rect().size
	var drone := DRONE.instantiate() as CharacterBody2D
	var left := randf() < 0.5
	drone.position = Vector2(-16.0 if left else size.x + 16.0, randf_range(size.y * 0.2, size.y * 0.6))
	drone.set_meta(&"from_left", left)
	# En el menú entran drones sin parar: los muertos no se quedan, o se amontonarían
	var health := drone.get_node_or_null("HealthComponent") as HealthComponent
	if health:
		health.leave_corpse = false
	add_child(drone)
	var vision := drone.get_node_or_null("VisionNode") as VisionNode
	if vision:
		vision.vision_color = VISION_COLOR
		vision.vision_polygon.color = VISION_COLOR
		vision.show_vision = true
	# Entra por fuera de las paredes de la pantalla: no chocan con él
	for edge in _edges:
		drone.add_collision_exception_with(edge)
	_drones.append(drone)
	# filter() devuelve un Array sin tipo: se vuelca con assign() en el tipado.
	# El parámetro va sin tipo porque puede llegar un dron ya liberado.
	_drones.assign(_drones.filter(func(d: Variant) -> bool: return is_instance_valid(d)))


## La alarma del menú está siempre encendida: los drones que entran ya saben
## dónde está el virus, como los refuerzos que acuden a una alarma en un nivel.
func _rally_drones() -> void:
	for drone in _drones:
		if not is_instance_valid(drone):
			continue
		var vision := drone.get_node_or_null("VisionNode") as VisionNode
		if vision == null:
			continue
		# El cono se dibuja mientras el dron pueda ver (no poseído ni muerto)
		vision.show_vision = vision.can_detect()
		vision.vision_polygon.visible = vision.show_vision
		if _prota.visible and not vision.player_detected and vision.can_detect():
			vision.alert(false)


func _update_standing() -> void:
	var control: Control = null
	if _prota.visible and _prota.is_on_floor():
		for i in _prota.get_slide_collision_count():
			var collider := _prota.get_slide_collision(i).get_collider() as Object
			if collider and collider.has_meta(&"control"):
				control = collider.get_meta(&"control") as Control
	_set_standing(control)


func _set_standing(control: Control) -> void:
	if control != _standing:
		_standing = control
		stood_on.emit(control)


## Muerto el virus, los drones dejan de atacar y se van por donde entraron.
## Se les apaga la IA (y con ella la colisión y el cono de visión) y los lleva
## este nodo; el sprite sigue animado.
func _retreat() -> void:
	for drone in _drones:
		if not is_instance_valid(drone):
			continue
		var health := drone.get_node_or_null("HealthComponent") as HealthComponent
		if health and health.is_dead:
			drone.queue_free()
			continue
		drone.process_mode = Node.PROCESS_MODE_DISABLED
		var vision := drone.get_node_or_null("VisionNode") as Node2D
		if vision:
			vision.visible = false
		var sprite := drone.get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
		if sprite:
			sprite.process_mode = Node.PROCESS_MODE_ALWAYS
			sprite.rotation = 0.0
			sprite.flip_h = drone.get_meta(&"from_left", true)
			sprite.play(&"idle")
		_leaving.append(drone)
	_drones.clear()


func _fly_away(delta: float) -> void:
	if _leaving.is_empty():
		return
	var width := get_viewport_rect().size.x
	for drone: Node2D in _leaving.duplicate():
		var left: bool = drone.get_meta(&"from_left", true)
		# Arranca despacio y coge velocidad; sube un poco, como quien se aparta
		var speed: float = minf(float(drone.get_meta(&"leave_speed", 20.0)) + RETREAT_ACCEL * delta, RETREAT_SPEED)
		drone.set_meta(&"leave_speed", speed)
		drone.position += Vector2(-speed if left else speed, -speed * 0.15) * delta
		# Se desvanece en el último tramo antes del borde
		var to_edge := drone.position.x if left else width - drone.position.x
		drone.modulate.a = clampf((to_edge + 16.0) / 40.0, 0.0, 1.0)
		if to_edge < -16.0:
			_leaving.erase(drone)
			drone.queue_free()


func _on_prota_died() -> void:
	_retreat()
	_dying = DEATH_TIME
	_set_standing(null)
	died.emit()


# --- Plataformas ---------------------------------------------------------------

func _solid(layers: int, one_way: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = layers
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.one_way_collision = one_way
	shape.one_way_collision_margin = 4.0
	body.add_child(shape)
	add_child(body)
	return body


func _place(body: StaticBody2D, rect: Rect2, enabled: bool = true) -> void:
	var shape := body.get_child(0) as CollisionShape2D
	shape.disabled = not enabled
	if not enabled:
		return
	body.position = rect.get_center()
	(shape.shape as RectangleShape2D).size = rect.size


## Cada plataforma sigue a su control: el menú se mueve, se abre y cambia de panel.
func _sync_platforms() -> void:
	for control: Control in _platforms.keys():
		if not is_instance_valid(control):
			(_platforms[control] as StaticBody2D).queue_free()
			_platforms.erase(control)
			continue
		var rect := control.get_global_rect()
		var platform := _platforms[control] as StaticBody2D
		var shown := control.is_visible_in_tree()
		rect = _visible_rect(control, rect)
		_place(platform, Rect2(rect.position / ui_scale, rect.size / ui_scale), shown)


## Parte de [param rect] que se ve como cuerpo del botón. Su sprite lleva un
## contorno negro arriba y abajo que sobre el fondo oscuro no se distingue: sin
## descontarlo, el virus parece posarse en el aire, un píxel por encima.
func _visible_rect(control: Control, rect: Rect2) -> Rect2:
	if not control is Button:
		return rect
	var style := control.get_theme_stylebox("normal") as StyleBoxTexture
	if style == null or style.texture == null:
		return rect
	if not _opaque_rows.has(style.texture):
		_opaque_rows[style.texture] = _lit_rows(style.texture.get_image())
	var rows: Vector2 = _opaque_rows[style.texture]
	return Rect2(rect.position.x, rect.position.y + roundf(rect.size.y * rows.x), rect.size.x, roundf(rect.size.y * (rows.y - rows.x)))


## Franja vertical (inicio y fin, de 0 a 1) en la que la columna central de
## [param image] tiene color: ni transparente ni contorno negro.
func _lit_rows(image: Image) -> Vector2:
	if image == null or image.is_empty():
		return Vector2(0.0, 1.0)
	var x := image.get_width() / 2
	var first := -1
	var last := -1
	for y in image.get_height():
		var pixel := image.get_pixel(x, y)
		if pixel.a > 0.5 and pixel.get_luminance() > 0.08:
			if first < 0:
				first = y
			last = y
	if first < 0:
		return Vector2(0.0, 1.0)
	return Vector2(first, last + 1) / float(image.get_height())


## Suelo y paredes: los bordes de la pantalla.
func _layout() -> void:
	var size := get_viewport_rect().size
	_place(_edges[0], Rect2(-40.0, size.y, size.x + 80.0, 40.0))
	_place(_edges[1], Rect2(-40.0, -400.0, 40.0, size.y + 800.0))
	_place(_edges[2], Rect2(size.x, -400.0, 40.0, size.y + 800.0))
