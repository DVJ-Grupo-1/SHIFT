class_name ZoneState
extends RefCounted
## Progreso guardado de cada zona: dónde reaparece el jugador y qué nodos,
## interruptores y compuertas estaban ya activados. Vive en memoria mientras
## dura la partida (no se escribe en disco).

## scene_path -> {position, nodes, switches, doors}
static var _saves: Dictionary = {}


## Guarda el estado actual de la escena de [param context] con el jugador en [param position].
static func save(context: Node, position: Vector2) -> void:
	var scene := context.get_tree().current_scene
	if scene == null or scene.scene_file_path.is_empty():
		return
	_saves[scene.scene_file_path] = {
		"position": position,
		"nodes": _names(context, HackNode.GROUP, func(n: Node) -> bool: return (n as HackNode).is_active),
		"switches": _names(context, LevelSwitch.GROUP, func(n: Node) -> bool: return (n as LevelSwitch).is_activated),
		"doors": _names(context, LevelDoor.GROUP, func(n: Node) -> bool: return (n as LevelDoor).is_open),
	}


static func has_save(scene_path: String) -> bool:
	return _saves.has(scene_path)


## Olvida lo guardado de una zona (al empezarla de cero o al completarla).
static func clear(scene_path: String) -> void:
	_saves.erase(scene_path)


## Devuelve la escena al estado guardado y coloca a [param player] en el punto de guardado.
static func restore(player: Node2D) -> void:
	var scene := player.get_tree().current_scene
	if scene == null or not _saves.has(scene.scene_file_path):
		return
	var data: Dictionary = _saves[scene.scene_file_path]
	for path: NodePath in data["nodes"]:
		var node := scene.get_node_or_null(path) as HackNode
		if node:
			node.activate(true)
	for path: NodePath in data["switches"]:
		var switch := scene.get_node_or_null(path) as LevelSwitch
		if switch:
			switch.activate(true)
	for path: NodePath in data["doors"]:
		var door := scene.get_node_or_null(path) as LevelDoor
		if door:
			door.open(true)
	player.global_position = data["position"]
	# El punto de guardado más cercano queda marcado como el activo
	var nearest: Checkpoint = null
	for node in player.get_tree().get_nodes_in_group(Checkpoint.GROUP):
		var checkpoint := node as Checkpoint
		if nearest == null or checkpoint.global_position.distance_to(player.global_position) < nearest.global_position.distance_to(player.global_position):
			nearest = checkpoint
	if nearest:
		nearest.set_active(true)


static func _names(context: Node, group: StringName, filter: Callable) -> Array[NodePath]:
	var scene := context.get_tree().current_scene
	var result: Array[NodePath] = []
	for node in context.get_tree().get_nodes_in_group(group):
		if filter.call(node):
			result.append(scene.get_path_to(node))
	return result
