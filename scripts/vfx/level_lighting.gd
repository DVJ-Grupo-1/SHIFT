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


## Recorre los TileMapLayer del nivel y crea occluders fusionados por rectángulos
## contiguos en lugar de uno por cada tile individual.
func _build_tile_occluders(root: Node) -> void:
	for node in root.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer == null:
			continue
		# Desactivamos la oclusión por celda del TileSet: usamos nodos LightOccluder2D fusionados.
		layer.occlusion_enabled = false
		if not layer.collision_enabled or layer.tile_set == null:
			continue
		if layer.tile_set.get_physics_layers_count() == 0:
			continue
		if layer.has_node("_MergedOccluders"):
			continue
		_build_merged_layer_occluders(layer)


func _build_merged_layer_occluders(layer: TileMapLayer) -> void:
	var container := Node2D.new()
	container.name = "_MergedOccluders"
	layer.add_child(container)

	var tile_size := Vector2(layer.tile_set.tile_size)
	var half := tile_size * 0.5

	# Celdas sólidas completas (para fusionar en rectángulos 2D)
	var solid_cells: Dictionary = {}
	# Plataformas one-way que cubren el ancho del tile: clave Vector2i(y_celda, roundi(top * 10)) -> Array[int] (xs)
	var one_way_rows: Dictionary = {}

	for cell in layer.get_used_cells():
		var tile_data := layer.get_cell_tile_data(cell)
		if tile_data == null:
			continue
		var count := tile_data.get_collision_polygons_count(0)
		if count == 0:
			continue
		for i in count:
			var points := tile_data.get_collision_polygon_points(0, i)
			if points.is_empty():
				continue
			if tile_data.is_collision_polygon_one_way(0, i):
				var edge := _top_edge(points, half.x + SEAM_OVERLAP)
				var top_y := edge[0].y
				if is_equal_approx(edge[0].x, -(half.x + SEAM_OVERLAP)) and is_equal_approx(edge[1].x, half.x + SEAM_OVERLAP):
					var row_key := Vector2i(cell.y, roundi(top_y * 10.0))
					if not one_way_rows.has(row_key):
						one_way_rows[row_key] = {"top": top_y, "xs": []}
					(one_way_rows[row_key]["xs"] as Array).append(cell.x)
				else:
					var cell_pos := layer.map_to_local(cell)
					_add_occluder_node(container, PackedVector2Array([cell_pos + edge[0], cell_pos + edge[1]]), false, ONE_WAY_CULL_MODE)
			elif _covers_cell(points, half):
				solid_cells[cell] = true
			else:
				var cell_pos := layer.map_to_local(cell)
				var translated := PackedVector2Array()
				translated.resize(points.size())
				for p_idx in points.size():
					translated[p_idx] = cell_pos + points[p_idx]
				_add_occluder_node(container, translated, true, OccluderPolygon2D.CULL_DISABLED)

	_emit_merged_solid_rects(container, layer, solid_cells, half)
	_emit_merged_one_way_rows(container, layer, one_way_rows, half)


func _emit_merged_solid_rects(container: Node2D, layer: TileMapLayer, solid_cells: Dictionary, half: Vector2) -> void:
	if solid_cells.is_empty():
		return

	# 1. Agrupar celdas por fila y fusionar tramos horizontales contiguos: y -> Array[Vector2i(x0, x1)]
	var rows: Dictionary = {}
	for cell: Vector2i in solid_cells.keys():
		if not rows.has(cell.y):
			rows[cell.y] = []
		(rows[cell.y] as Array).append(cell.x)

	var y_keys := rows.keys()
	y_keys.sort()

	var row_runs: Dictionary = {}
	for y: int in y_keys:
		var xs: Array = rows[y]
		xs.sort()
		var runs: Array[Vector2i] = []
		var run_start: int = xs[0]
		var run_end: int = xs[0]
		for idx in range(1, xs.size()):
			var x: int = xs[idx]
			if x == run_end + 1:
				run_end = x
			else:
				runs.append(Vector2i(run_start, run_end))
				run_start = x
				run_end = x
		runs.append(Vector2i(run_start, run_end))
		row_runs[y] = runs

	# 2. Fusionar verticalmente tramos con exactamente el mismo [x0, x1] en filas consecutivas
	var active: Dictionary = {} # Vector2i(x0, x1) -> Rect2i(x0, y0, w, h)
	var rects: Array[Rect2i] = []
	var prev_y: int = -999999

	for y: int in y_keys:
		if y != prev_y + 1:
			for rect: Rect2i in active.values():
				rects.append(rect)
			active.clear()

		var next_active: Dictionary = {}
		for span: Vector2i in row_runs[y]:
			if active.has(span):
				var prev_rect: Rect2i = active[span]
				next_active[span] = Rect2i(prev_rect.position.x, prev_rect.position.y, prev_rect.size.x, prev_rect.size.y + 1)
				active.erase(span)
			else:
				next_active[span] = Rect2i(span.x, y, span.y - span.x + 1, 1)

		for leftover: Rect2i in active.values():
			rects.append(leftover)
		active = next_active
		prev_y = y

	for rect: Rect2i in active.values():
		rects.append(rect)

	# 3. Emitir un LightOccluder2D por cada rectángulo fusionado
	var seam := Vector2(SEAM_OVERLAP, SEAM_OVERLAP)
	for rect in rects:
		var tl := layer.map_to_local(rect.position) - half - seam
		var br := layer.map_to_local(rect.position + rect.size - Vector2i.ONE) + half + seam
		_add_occluder_node(container, PackedVector2Array([
			tl, Vector2(br.x, tl.y), br, Vector2(tl.x, br.y)
		]), true, OccluderPolygon2D.CULL_DISABLED)


func _emit_merged_one_way_rows(container: Node2D, layer: TileMapLayer, one_way_rows: Dictionary, half: Vector2) -> void:
	for row_key: Vector2i in one_way_rows.keys():
		var info: Dictionary = one_way_rows[row_key]
		var top_y: float = info["top"]
		var xs: Array = info["xs"]
		xs.sort()
		var run_start: int = xs[0]
		var run_end: int = xs[0]
		for idx in range(1, xs.size()):
			var x: int = xs[idx]
			if x == run_end + 1:
				run_end = x
			else:
				_emit_one_way_segment(container, layer, row_key.x, run_start, run_end, top_y, half)
				run_start = x
				run_end = x
		_emit_one_way_segment(container, layer, row_key.x, run_start, run_end, top_y, half)


func _emit_one_way_segment(container: Node2D, layer: TileMapLayer, cell_y: int, x0: int, x1: int, top_y: float, half: Vector2) -> void:
	var left := layer.map_to_local(Vector2i(x0, cell_y)).x - half.x - SEAM_OVERLAP
	var right := layer.map_to_local(Vector2i(x1, cell_y)).x + half.x + SEAM_OVERLAP
	var y := layer.map_to_local(Vector2i(x0, cell_y)).y + top_y
	_add_occluder_node(container, PackedVector2Array([Vector2(left, y), Vector2(right, y)]), false, ONE_WAY_CULL_MODE)


func _add_occluder_node(container: Node2D, polygon_points: PackedVector2Array, closed: bool, cull: OccluderPolygon2D.CullMode) -> void:
	var occ := LightOccluder2D.new()
	var poly := OccluderPolygon2D.new()
	poly.closed = closed
	poly.cull_mode = cull
	poly.polygon = polygon_points
	occ.occluder = poly
	container.add_child(occ)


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
