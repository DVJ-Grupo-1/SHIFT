class_name LevelSequence
extends Resource
## Orden de los niveles del juego.
##
## Para añadir, quitar o reordenar niveles basta con editar la lista [member levels]
## del recurso [constant DEFAULT_PATH] en el inspector: cada terminal de salida
## lleva al nivel que va detrás del suyo en esta lista. No hay que tocar las
## escenas de los niveles.

const DEFAULT_PATH := "res://Niveles/secuencia_niveles.tres"

## Escenas de nivel, en el orden en que se juegan.
@export_file("*.tscn") var levels: Array[String] = []
## Al terminar el último nivel se vuelve al primero. Si es false, se repite el último.
@export var loop: bool = true


## La secuencia del juego, o null si el recurso no existe.
static func load_default() -> LevelSequence:
	if not ResourceLoader.exists(DEFAULT_PATH):
		return null
	return load(DEFAULT_PATH) as LevelSequence


## Escena que va después de [param scene_path]. Devuelve "" si ese nivel no está
## en la lista o si es el último y [member loop] está desactivado.
func next_after(scene_path: String) -> String:
	var index := index_of(scene_path)
	if index == -1:
		return ""
	if index + 1 < levels.size():
		return _normalize(levels[index + 1])
	return _normalize(levels[0]) if loop and not levels.is_empty() else ""


func index_of(scene_path: String) -> int:
	var wanted := _normalize(scene_path)
	for i in levels.size():
		if _normalize(levels[i]) == wanted:
			return i
	return -1


## El inspector puede guardar las rutas como uid://; se comparan siempre como res://.
static func _normalize(path: String) -> String:
	if path.begins_with("uid://"):
		var id := ResourceUID.text_to_id(path)
		if ResourceUID.has_id(id):
			return ResourceUID.get_id_path(id)
	return path
