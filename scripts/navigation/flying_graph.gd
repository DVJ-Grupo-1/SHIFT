class_name FlyingGraph
extends Node
## Rejilla de celdas de aire del nivel por la que los enemigos voladores buscan
## camino (A*), para rodear los muros en vez de chocar contra ellos.
##
## También da rutas a los que van a pie ([method get_ground_path]): andar,
## dejarse caer, saltar un escalón y subir a una plataforma atravesable.
##
## Cuenta como muro cualquier tile con colisión de cualquier capa del nivel
## (suelo, cintas, barreras invisibles…), no solo los de [member tilemap].
## Si un nivel no trae este nodo, [method for_level] crea uno solo.

const GROUP := &"flying_graph"

## Capa que da la rejilla (tamaño y posición de las celdas). Si se deja vacía se
## usa la capa con colisión que más celdas tenga.
@export var tilemap: TileMapLayer
@export var allow_diagonals: bool = true
@export var wall_penalty: float = 3.0 # Mayor coste cerca de muros para que no roce paredes

var astar := AStar2D.new()
var cell_to_id: Dictionary = {}

## Celdas de la rejilla tapadas por un tile con colisión de alguna capa.
var _solid: Dictionary = {}
## De ellas, las que son plataformas atravesables (se suben desde abajo).
var _one_way: Dictionary = {}
var _used_rect: Rect2i

## Tiles que un enemigo a pie sube de un salto contra un escalón.
const GROUND_STEP := 4
## Tiles hasta la plataforma atravesable a la que sube saltando desde debajo.
const GROUND_CLIMB := 6
## Tiles que se deja caer como mucho desde un borde.
const GROUND_DROP := 24

## Grafo de los que van a pie; se monta la primera vez que alguien pide una ruta.
var _ground := AStar2D.new()
var _ground_ids: Dictionary = {}
var _ground_built: bool = false


## El grafo del nivel en curso. Si el nivel no tiene ninguno (uno hecho a mano
## al que se le olvidó), lo crea a partir de sus capas de tiles. Devuelve null
## solo donde no hay tiles (el menú).
static func for_level(context: Node) -> FlyingGraph:
	var tree := context.get_tree()
	var graph := tree.get_first_node_in_group(GROUP) as FlyingGraph
	if graph or tree.current_scene == null:
		return graph
	if _collision_layers(tree.current_scene).is_empty():
		return null
	graph = FlyingGraph.new()
	graph.name = "FlyingGraph"
	tree.current_scene.add_child(graph)
	return graph


func _ready() -> void:
	add_to_group(GROUP)
	build_graph()


func build_graph() -> void:
	astar.clear()
	cell_to_id.clear()
	_solid.clear()
	_one_way.clear()
	_ground.clear()
	_ground_ids.clear()
	_ground_built = false
	var layers := _collision_layers(_level_root())
	if tilemap == null:
		for layer in layers:
			if tilemap == null or layer.get_used_cells().size() > tilemap.get_used_cells().size():
				tilemap = layer
	if not tilemap:
		push_warning("FlyingGraph: No hay TileMapLayer asignado.")
		return
	if not layers.has(tilemap):
		layers.append(tilemap)

	var used_rect := _mark_solid_cells(layers)
	_used_rect = used_rect
	var next_id := 0

	# 1. Registrar todas las celdas de aire (transitables)
	for x in range(used_rect.position.x, used_rect.end.x):
		for y in range(used_rect.position.y, used_rect.end.y):
			var cell := Vector2i(x, y)
			if _is_walkable(cell):
				var world_pos := tilemap.to_global(tilemap.map_to_local(cell))
				var weight := wall_penalty if _is_near_wall(cell) else 1.0
				astar.add_point(next_id, world_pos, weight)
				cell_to_id[cell] = next_id
				next_id += 1

	# 2. Conectar celdas vecinas
	var ortho_dirs: Array[Vector2i] = [
		Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP
	]
	var diag_dirs: Array[Vector2i] = [
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)
	]

	for cell: Vector2i in cell_to_id.keys():
		var id: int = cell_to_id[cell]

		# Conexiones ortogonales (arriba, abajo, izquierda, derecha)
		for dir in ortho_dirs:
			var neighbor := cell + dir
			if cell_to_id.has(neighbor):
				astar.connect_points(id, cell_to_id[neighbor])

		# Conexiones diagonales (solo si ambos lados ortogonales están libres para no atascarse en esquinas)
		if allow_diagonals:
			for dir in diag_dirs:
				var neighbor := cell + dir
				if cell_to_id.has(neighbor):
					if cell_to_id.has(cell + Vector2i(dir.x, 0)) and cell_to_id.has(cell + Vector2i(0, dir.y)):
						astar.connect_points(id, cell_to_id[neighbor])


func get_astar_path(from_pos: Vector2, to_pos: Vector2) -> Array[Vector2]:
	var path: Array[Vector2] = []
	if astar.get_point_count() == 0:
		return path

	var start_id := _point_at(from_pos)
	var end_id := _point_at(to_pos)
	if start_id == -1 or end_id == -1:
		return path

	for point in astar.get_point_path(start_id, end_id):
		path.append(point)

	# Descarta el primer nodo si el enemigo ya está prácticamente encima para evitar tirones al recalcular
	if path.size() > 1 and from_pos.distance_to(path[0]) < 16.0:
		path.pop_front()

	return path


## Punto del grafo de la celda en la que cae [param position]. El más cercano
## en línea recta puede estar al otro lado de un muro fino, así que solo se
## recurre a él si esa celda no es de aire (el cuerpo asoma dentro de un muro).
func _point_at(point: Vector2) -> int:
	var cell := tilemap.local_to_map(tilemap.to_local(point))
	if cell_to_id.has(cell):
		return cell_to_id[cell]
	return astar.get_closest_point(point)


# --- A pie -----------------------------------------------------------------------

## Ruta a pie desde [param from_pos] (un punto del cuerpo, cerca de los pies)
## hasta el suelo que hay bajo [param to_pos]: el centro de cada celda que hay
## que pisar, en orden. Vacía si no hay forma de llegar andando y saltando.
func get_ground_path(from_pos: Vector2, to_pos: Vector2) -> Array[Vector2]:
	var path: Array[Vector2] = []
	if tilemap == null:
		return path
	if not _ground_built:
		_build_ground()
	var start := _standing_cell(from_pos, 3)
	var goal := _standing_cell(to_pos, GROUND_DROP)
	if not _ground_ids.has(start) or not _ground_ids.has(goal):
		return path
	for point in _ground.get_point_path(_ground_ids[start], _ground_ids[goal]):
		path.append(point)
	return path


## Celda en la que se está de pie en la vertical de [param point]: la primera
## con suelo debajo, mirando hasta [param reach] celdas hacia abajo.
func _standing_cell(point: Vector2, reach: int) -> Vector2i:
	var cell := tilemap.local_to_map(tilemap.to_local(point))
	for i in reach + 1:
		if _can_stand(cell):
			return cell
		cell += Vector2i.DOWN
	return cell


## De pie se está en una celda de aire con un tile (macizo o plataforma) debajo.
func _can_stand(cell: Vector2i) -> bool:
	return not _solid.has(cell) and _solid.has(cell + Vector2i.DOWN)


func _build_ground() -> void:
	_ground_built = true
	var next_id := 0
	for x in range(_used_rect.position.x, _used_rect.end.x):
		for y in range(_used_rect.position.y, _used_rect.end.y):
			var cell := Vector2i(x, y)
			if _can_stand(cell):
				_ground.add_point(next_id, tilemap.to_global(tilemap.map_to_local(cell)))
				_ground_ids[cell] = next_id
				next_id += 1

	for cell: Vector2i in _ground_ids.keys():
		for side: int in [-1, 1]:
			var beside := cell + Vector2i(side, 0)
			if not _solid.has(beside):
				# Andar, o dejarse caer desde el borde hasta el suelo que haya debajo
				_link(cell, beside if _can_stand(beside) else _landing_below(beside))
			else:
				# Un escalón (o el canto de una plataforma): lo salta si le cabe la cabeza
				for height in range(1, GROUND_STEP + 1):
					if _solid.has(cell + Vector2i(0, -height)) and not _one_way.has(cell + Vector2i(0, -height)):
						break
					if _can_stand(cell + Vector2i(side, -height)):
						_link(cell, cell + Vector2i(side, -height))
						break
		# Plataforma atravesable encima: sube a ella de un salto
		for height in range(1, GROUND_CLIMB + 1):
			var above := cell + Vector2i(0, -height)
			if _one_way.has(above):
				_link(cell, above + Vector2i.UP)
				break
			if _solid.has(above):
				break


## Celda en la que aterriza quien se deja caer por [param cell], o una que no
## existe en el grafo si la caída es demasiado larga o se sale del nivel.
func _landing_below(cell: Vector2i) -> Vector2i:
	for i in GROUND_DROP:
		if _can_stand(cell):
			return cell
		cell += Vector2i.DOWN
	return Vector2i(-99999, -99999)


## Paso de ida (no de vuelta: de un borde se baja, pero no siempre se sube).
func _link(from: Vector2i, to: Vector2i) -> void:
	if _ground_ids.has(from) and _ground_ids.has(to) and from != to:
		_ground.connect_points(_ground_ids[from], _ground_ids[to], false)


func _level_root() -> Node:
	return get_parent() if get_parent() else get_tree().current_scene


## Capas de tiles con colisión que hay bajo [param root].
static func _collision_layers(root: Node) -> Array[TileMapLayer]:
	var layers: Array[TileMapLayer] = []
	if root == null:
		return layers
	for node in root.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer.collision_enabled and layer.tile_set and layer.tile_set.get_physics_layers_count() > 0:
			layers.append(layer)
	return layers


## Apunta en [member _solid] las celdas de la rejilla tapadas por un tile con
## colisión de cualquiera de las capas, y devuelve el rectángulo que ocupan todas.
func _mark_solid_cells(layers: Array[TileMapLayer]) -> Rect2i:
	var used_rect := tilemap.get_used_rect()
	var first := used_rect.position
	var last := used_rect.end - Vector2i.ONE
	for layer in layers:
		for cell in layer.get_used_cells():
			# La celda de la rejilla en la que cae este tile (las capas pueden estar desplazadas)
			var grid_cell := cell if layer == tilemap else tilemap.local_to_map(tilemap.to_local(layer.to_global(layer.map_to_local(cell))))
			first = first.min(grid_cell)
			last = last.max(grid_cell)
			var tile_data := layer.get_cell_tile_data(cell)
			# Un tile decorativo sin colisiones se puede atravesar
			if tile_data and tile_data.get_collision_polygons_count(0) > 0:
				_solid[grid_cell] = true
				for i in tile_data.get_collision_polygons_count(0):
					if tile_data.is_collision_polygon_one_way(0, i):
						_one_way[grid_cell] = true
	return Rect2i(first, last - first + Vector2i.ONE)


func _is_walkable(cell: Vector2i) -> bool:
	return not _solid.has(cell)


func _is_near_wall(cell: Vector2i) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			if not _is_walkable(cell + Vector2i(dx, dy)):
				return true
	return false
