class_name Enemies
extends RefCounted
## Recuento de enemigos del nivel. Lo usan la terminal de salida (se abre cuando
## no queda ninguno), la posesión (el último muere al salir de él) y el antivirus.


## Enemigos vivos de la escena. El cuerpo que lleva puesto el jugador también cuenta.
static func alive(context: Node) -> Array[Node2D]:
	var result: Array[Node2D] = []
	if not is_instance_valid(context) or not context.is_inside_tree():
		return result
	for node in context.get_tree().get_nodes_in_group(VisionNode.GROUP):
		var enemy := node.get_parent() as Node2D
		if enemy == null:
			continue
		var health := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if health == null or not health.is_dead:
			result.append(enemy)
	return result
