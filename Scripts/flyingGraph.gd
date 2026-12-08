class_name FlyingGraph
extends Node

@export var tilemap: TileMapLayer
@export var allow_diagonals: bool = true
@export var wall_penalty: float = 3.0 # Mayor coste cerca de muros para que no roce paredes

var astar := AStar2D.new()
var cell_to_id: Dictionary = {}

func _ready() -> void:
	add_to_group("flying_graph")
	build_graph()

func build_graph() -> void:
	astar.clear()
	cell_to_id.clear()
	if not tilemap:
		push_warning("FlyingGraph: No hay TileMapLayer asignado.")
		return

	var used_rect := tilemap.get_used_rect()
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

	var start_id := astar.get_closest_point(from_pos)
	var end_id := astar.get_closest_point(to_pos)
	if start_id == -1 or end_id == -1:
		return path

	for point in astar.get_point_path(start_id, end_id):
		path.append(point)

	# Descarta el primer nodo si el enemigo ya está prácticamente encima para evitar tirones al recalcular
	if path.size() > 1 and from_pos.distance_to(path[0]) < 16.0:
		path.pop_front()

	return path

func _is_walkable(cell: Vector2i) -> bool:
	var tile_data := tilemap.get_cell_tile_data(cell)
	if tile_data == null:
		return true # Celda vacía = aire
	# Si tiene tile decorativo sin colisiones en la capa 0, también puede atravesarlo
	return tile_data.get_collision_polygons_count(0) == 0

func _is_near_wall(cell: Vector2i) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			if not _is_walkable(cell + Vector2i(dx, dy)):
				return true
	return false
