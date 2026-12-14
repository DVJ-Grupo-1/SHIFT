class_name LevelCamera
extends Camera2D
## Cámara de nivel: sigue al jugador (o al huésped que controla) con suavizado y
## no se sale de los límites del nivel. Si el nivel cabe entero en pantalla se
## queda centrada, así sirve igual para salas pequeñas y niveles grandes.

## Rectángulo del nivel en píxeles. Si se deja vacío se calcula a partir de los TileMapLayer.
@export var level_bounds: Rect2 = Rect2()
## Rapidez con la que alcanza al jugador (mayor = más pegada).
@export var follow_speed: float = 6.0
## Adelanta la vista hacia donde apunta el ratón, en píxeles (0 = desactivado).
@export var look_ahead: float = 24.0
## Cuánto se puede acercar con la rueda del ratón, respecto al zoom normal (1 = sin zoom).
@export var max_zoom_in: float = 3.0
## Rapidez con la que el zoom alcanza el valor pedido.
@export var zoom_speed: float = 10.0

var _target: Node2D
## Zoom normal de la cámara (el de la escena) y factor pedido con la rueda.
var _base_zoom: Vector2 = Vector2.ONE
var _zoom_factor: float = 1.0
## Posición de seguimiento sin ajustar; la cámara se coloca en el píxel de pantalla más cercano.
var _follow: Vector2


func _ready() -> void:
	if level_bounds.size == Vector2.ZERO:
		level_bounds = _measure_level()
	_apply_limits()
	_base_zoom = zoom
	_target = get_tree().get_first_node_in_group("player") as Node2D
	if _target:
		global_position = _target.global_position
	_follow = global_position
	reset_smoothing()
	make_current()


## Rueda arriba acerca (primer plano del personaje); rueda abajo vuelve a
## alejar, nunca más allá de la vista normal del nivel. Cada paso salta a la
## siguiente escala entera (x3, x4, x5…) para que todos los píxeles del arte
## midan lo mismo en pantalla.
func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed:
		return
	var base := _pixel_scale()
	var wanted := base * _zoom_factor
	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		wanted = floorf(wanted + 0.001) + 1.0
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		wanted = ceilf(wanted - 0.001) - 1.0
	else:
		return
	# El tope también cae en escala entera
	var top := maxf(floorf(base * max_zoom_in + 0.001), base)
	_zoom_factor = clampf(wanted, base, top) / base


## Píxeles de pantalla que ocupa cada píxel del arte en la vista normal: el
## zoom de la cámara por lo que la ventana estira el juego.
func _pixel_scale() -> float:
	return _base_zoom.x * get_viewport().get_stretch_transform().get_scale().x


func _process(delta: float) -> void:
	var wanted := _base_zoom * _zoom_factor
	if not zoom.is_equal_approx(wanted):
		zoom = zoom.lerp(wanted, clampf(zoom_speed * delta, 0.0, 1.0))
		if zoom.distance_to(wanted) < 0.005:
			zoom = wanted
		# De cerca se ve menos nivel: los límites dependen de lo que cabe en pantalla
		_apply_limits()
	if not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player") as Node2D
		if _target == null:
			return
	# Mientras posee a alguien, el jugador (oculto) viaja pegado al huésped
	var goal := _target.global_position
	if look_ahead > 0.0:
		var to_mouse := get_global_mouse_position() - goal
		# En primer plano la vista apenas se adelanta: el personaje queda centrado
		goal += to_mouse.limit_length(look_ahead / (_zoom_factor * _zoom_factor))
	_follow = _follow.lerp(goal, clampf(follow_speed * delta, 0.0, 1.0))
	# La cámara solo se para en píxeles enteros de pantalla: si no, al desplazarse
	# los tiles caen entre dos píxeles y salen con anchos desiguales
	var pixels := zoom.x * get_viewport().get_stretch_transform().get_scale().x
	global_position = (_follow * pixels).round() / pixels


func _measure_level() -> Rect2:
	var bounds := Rect2()
	var first := true
	for node in get_parent().find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer.tile_set == null or layer.get_used_cells().is_empty():
			continue
		var used := layer.get_used_rect()
		var tile := Vector2(layer.tile_set.tile_size)
		var rect := Rect2(layer.to_global(Vector2(used.position) * tile), Vector2(used.size) * tile)
		bounds = rect if first else bounds.merge(rect)
		first = false
	return bounds


func _apply_limits() -> void:
	if level_bounds.size == Vector2.ZERO:
		return
	var view := get_viewport_rect().size / zoom
	var center := level_bounds.get_center()
	# En el eje en que el nivel es más pequeño que la pantalla, se centra
	var half := Vector2(maxf(level_bounds.size.x, view.x), maxf(level_bounds.size.y, view.y)) * 0.5
	limit_left = int(center.x - half.x)
	limit_right = int(center.x + half.x)
	limit_top = int(center.y - half.y)
	limit_bottom = int(center.y + half.y)
