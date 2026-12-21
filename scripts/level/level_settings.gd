class_name LevelSettings
extends Node
## Ajustes de un nivel concreto, editables en el inspector desde la escena del
## nivel: añade un nodo de este tipo (Añadir nodo > LevelSettings) como hijo de
## la raíz. Sin él, el nivel usa los valores por defecto.

const GROUP := &"level_settings"

## Los enemigos vuelven a su puesto cuando algo los saca de él (una cinta, un
## empujón, una persecución). Desactivado, todos los del nivel se quedan a
## patrullar donde vieron al jugador por última vez. Para un solo enemigo, mételo
## en el grupo "stay_in_zone" en vez de tocar esto.
@export var enemies_return_home: bool = true


func _enter_tree() -> void:
	add_to_group(GROUP)


## Ajustes del nivel en el que está [param context], o null si no los tiene.
static func of(context: Node) -> LevelSettings:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	return context.get_tree().get_first_node_in_group(GROUP) as LevelSettings
