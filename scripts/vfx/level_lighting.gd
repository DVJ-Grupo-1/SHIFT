class_name LevelLighting
extends Node
## Iluminación del nivel: lo deja a oscuras, hace que los tiles sólidos proyecten
## sombra y le da al jugador una luz propia. Añade un nodo con este script a la
## raíz de cada nivel.
##
## Los oclusores se generan en tiempo de ejecución copiando los polígonos de
## colisión de cada tile, así no hay que mantenerlos a mano en los TileSet.

const GROUP := &"level_lighting"
## Sentido de descarte con el que un borde dibujado de izquierda a derecha solo
## proyecta sombra cuando la luz está por encima de él.
const ONE_WAY_CULL_MODE := OccluderPolygon2D.CULL_CLOCKWISE
## Píxeles que cada oclusor sobresale de su celda para solaparse con los vecinos sin dejar rendijas.
const SEAM_OVERLAP := 0.5

## Color por el que se multiplica todo lo que no recibe luz.
@export var darkness: Color = Color(0.2, 0.22, 0.34)
## Tono al que vira la oscuridad en modo alarma (lo anima AlertDirector).
@export var alarm_tint: Color = Color(0.42, 0.13, 0.16)
## Los tiles con colisión tapan la luz.
@export var cast_shadows: bool = true

@export_group("Player Light")
@export var player_light_radius: float = 70.0
@export var player_light_energy: float = 0.75
@export var player_light_color: Color = Color(0.75, 0.9, 1.0)

## 0 = calma, 1 = alarma total. Lo escribe AlertDirector.
var alarm_intensity: float = 0.0

var _modulate: CanvasModulate
var _pulse_time: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)

	_modulate = CanvasModulate.new()
	_modulate.color = darkness
	add_child(_modulate)

	if cast_shadows:
		_build_tile_occluders(get_parent())
	_attach_player_light.call_deferred()


func _process(delta: float) -> void:
	if alarm_intensity <= 0.0:
		_modulate.color = darkness
		return
	# Latido de alarma: la oscuridad oscila hacia el tono rojizo
	_pulse_time += delta
	var pulse := 0.65 + 0.35 * sin(_pulse_time * 9.0)
	if GameSettings.reduce_flashes():
		pulse = 0.8 # alarma fija, sin parpadeo
	_modulate.color = darkness.lerp(alarm_tint, alarm_intensity * pulse)


func _attach_player_light() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or player_light_radius <= 0.0:
		return
	var light := GlowLight.create(player_light_color, player_light_radius, player_light_energy)
	light.shadow_enabled = cast_shadows
	player.add_child(light)


## Recorre los TileMapLayer del nivel y da oclusores a sus TileSet.
func _build_tile_occluders(root: Node) -> void:
	var done: Array[TileSet] = []
	for layer in root.find_children("*", "TileMapLayer", true, false):
		var tile_set := (layer as TileMapLayer).tile_set
		# Los oclusores van en el TileSet, que comparten suelo y fondo: una capa
		# sin colisión (decorado) no debe tapar la luz aunque use tiles macizos
		if not (layer as TileMapLayer).collision_enabled:
			(layer as TileMapLayer).occlusion_enabled = false
		if tile_set == null or tile_set in done:
			continue
		done.append(tile_set)
		_add_occluders(tile_set)


func _add_occluders(tile_set: TileSet) -> void:
	# Solo los TileSet con físicas (suelo y paredes); los fondos no proyectan sombra.
	if tile_set.get_physics_layers_count() == 0 or tile_set.get_occlusion_layers_count() > 0:
		return
	tile_set.add_occlusion_layer()
	var half := Vector2(tile_set.tile_size) * 0.5

	for source_index in tile_set.get_source_count():
		var source := tile_set.get_source(tile_set.get_source_id(source_index)) as TileSetAtlasSource
		if source == null:
			continue
		for tile_index in source.get_tiles_count():
			var coords := source.get_tile_id(tile_index)
			for alt_index in source.get_alternative_tiles_count(coords):
				var alt_id := source.get_alternative_tile_id(coords, alt_index)
				_copy_collision_to_occluders(source.get_tile_data(coords, alt_id), half)


func _copy_collision_to_occluders(tile_data: TileData, half: Vector2) -> void:
	if tile_data == null:
		return
	var count := tile_data.get_collision_polygons_count(0)
	if count == 0:
		return
	tile_data.set_occluder_polygons_count(0, count)
	for i in count:
		var points := tile_data.get_collision_polygon_points(0, i)
		var occluder := OccluderPolygon2D.new()
		if tile_data.is_collision_polygon_one_way(0, i):
			# Plataforma atravesable: solo su borde superior, y solo tapa la luz que
			# viene de arriba. Desde abajo la luz (y la visión) la atraviesan.
			occluder.closed = false
			occluder.cull_mode = ONE_WAY_CULL_MODE
			occluder.polygon = _top_edge(points, half.x + SEAM_OVERLAP)
		elif _covers_cell(points, half):
			# Bloque macizo: se usa la celda entera y un pelo más. Las colisiones
			# dibujadas a mano no llegan al borde del tile (les falta 1 px) y por
			# esas rendijas entre tiles vecinos se colaba la luz.
			var reach := half + Vector2(SEAM_OVERLAP, SEAM_OVERLAP)
			occluder.polygon = PackedVector2Array([
				Vector2(-reach.x, -reach.y), Vector2(reach.x, -reach.y),
				Vector2(reach.x, reach.y), Vector2(-reach.x, reach.y)])
		else:
			occluder.polygon = points
		tile_data.set_occluder_polygon(0, i, occluder)


## ¿Ocupa el polígono prácticamente toda la celda?
func _covers_cell(points: PackedVector2Array, half: Vector2) -> bool:
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	var size := high - low
	return size.x >= half.x * 2.0 * 0.8 and size.y >= half.y * 2.0 * 0.8


## Borde superior de un polígono, de izquierda a derecha.
## Si el polígono llega casi a los lados de la celda, el borde se alarga hasta
## [param reach] para solaparse con el de la plataforma vecina.
func _top_edge(points: PackedVector2Array, reach: float) -> PackedVector2Array:
	var top := points[0].y
	var left := points[0].x
	var right := points[0].x
	for point in points:
		top = minf(top, point.y)
		left = minf(left, point.x)
		right = maxf(right, point.x)
	if left <= -reach + 2.0:
		left = -reach
	if right >= reach - 2.0:
		right = reach
	return PackedVector2Array([Vector2(left, top), Vector2(right, top)])
