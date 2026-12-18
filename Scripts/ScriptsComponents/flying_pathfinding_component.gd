class_name FlyingPathfindComponent
extends Node

var flying_graph: FlyingGraph

func _ready() -> void:
	_connect_to_level_graph()

func _connect_to_level_graph() -> void:
	await get_tree().process_frame
	flying_graph = get_tree().get_first_node_in_group("flying_graph") as FlyingGraph

func get_path_astar(start_pos: Vector2, target_pos: Vector2) -> Array[Vector2]:
	if not is_instance_valid(flying_graph):
		flying_graph = get_tree().get_first_node_in_group("flying_graph") as FlyingGraph
	if not flying_graph:
		# Sin grafo de vuelo (el menú no tiene tiles): en línea recta
		return [target_pos]
	return flying_graph.get_astar_path(start_pos, target_pos)
