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

var _target: Node2D


func _ready() -> void:
	if level_bounds.size == Vector2.ZERO:
		level_bounds = _measure_level()
	_apply_limits()
	_target = get_tree().get_first_node_in_group("player") as Node2D
	if _target:
		global_position = _target.global_position
	reset_smoothing()
	make_current()


func _process(delta: float) -> void:
	if not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player") as Node2D
		if _target == null:
			return
	# Mientras posee a alguien, el jugador (oculto) viaja pegado al huésped
	var goal := _target.global_position
	if look_ahead > 0.0:
		var to_mouse := get_global_mouse_position() - goal
		goal += to_mouse.limit_length(look_ahead)
	global_position = global_position.lerp(goal, clampf(follow_speed * delta, 0.0, 1.0))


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
