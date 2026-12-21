class_name FlyingPathfindComponent
extends Node
## Busca el camino de un enemigo volador por el grafo de vuelo del nivel.

var flying_graph: FlyingGraph

func _ready() -> void:
	_connect_to_level_graph()

func _connect_to_level_graph() -> void:
	await get_tree().process_frame
	flying_graph = FlyingGraph.for_level(self)

func get_path_astar(start_pos: Vector2, target_pos: Vector2) -> Array[Vector2]:
	if not is_instance_valid(flying_graph):
		# Un nivel sin nodo FlyingGraph: se crea a partir de sus tiles
		flying_graph = FlyingGraph.for_level(self)
	if not flying_graph:
		# Sin grafo de vuelo (el menú no tiene tiles): en línea recta
		return [target_pos]
	return flying_graph.get_astar_path(start_pos, target_pos)
