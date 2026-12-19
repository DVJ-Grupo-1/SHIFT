class_name LevelSequence
extends Resource
## Orden de los niveles del juego.
##
## Para añadir, quitar o reordenar niveles basta con editar la lista [member levels]
## del recurso [constant DEFAULT_PATH] en el inspector: cada terminal de salida
## lleva al nivel que va detrás del suyo en esta lista. No hay que tocar las
## escenas de los niveles.

const DEFAULT_PATH := "res://levels/secuencia_niveles.tres"

## Escenas de nivel, en el orden en que se juegan.
@export_file("*.tscn") var levels: Array[String] = []
## Niveles que se pueden saltar: ganar un nivel abre todos los que van detrás
## hasta el primer obligatorio (incluido), así que un opcional nunca corta el paso.
@export_file("*.tscn") var optional: Array[String] = []
## Al terminar el último nivel se vuelve al primero. Si es false, se repite el último.
@export var loop: bool = true

## La secuencia del juego ya cargada (ver [method load_default]).
static var _default: LevelSequence = null
## Títulos ya averiguados, por ruta de escena.
static var _titles: Dictionary = {}


## La secuencia del juego, o null si el recurso no existe.
static func load_default() -> LevelSequence:
	# Se guarda: nadie más la retiene y, sin esto, cada consulta volvía a leer y
	# analizar el recurso. Las 16 terminales del lobby preguntan a la vez varias
	# veces por segundo, y eso era un tirón periódico.
	if _default == null and ResourceLoader.exists(DEFAULT_PATH):
		_default = load(DEFAULT_PATH) as LevelSequence
	return _default


## Escena que va después de [param scene_path]. Devuelve "" si ese nivel no está
## en la lista o si es el último y [member loop] está desactivado.
func next_after(scene_path: String) -> String:
	var index := index_of(scene_path)
	if index == -1:
		return ""
	if index + 1 < levels.size():
		return normalize(levels[index + 1])
	return normalize(levels[0]) if loop and not levels.is_empty() else ""


## ¿Se puede saltar el nivel número [param index]?
func is_optional(index: int) -> bool:
	if index < 0 or index >= levels.size():
		return false
	var wanted := normalize(levels[index])
	for path in optional:
		if normalize(path) == wanted:
			return true
	return false


func index_of(scene_path: String) -> int:
	var wanted := normalize(scene_path)
	for i in levels.size():
		if normalize(levels[i]) == wanted:
			return i
	return -1


## El inspector puede guardar las rutas como uid://; se comparan siempre como res://.
static func normalize(path: String) -> String:
	if path.begins_with("uid://"):
		var id := ResourceUID.text_to_id(path)
		if ResourceUID.has_id(id):
			return ResourceUID.get_id_path(id)
	return path


## Nombre legible de un nivel: el de su nodo raíz ("ElPozo" -> "El Pozo") o, si
## la raíz conserva un nombre genérico, el del fichero.
##
## El resultado se guarda: averiguarlo carga la escena entera del nivel, y el
## HUD del lobby lo pregunta en cada fotograma (era lo que lo hacía ir a tirones).
static func title_of(scene_path: String) -> String:
	var path := normalize(scene_path)
	if _titles.has(path):
		return _titles[path]
	var title := _read_title(path)
	_titles[path] = title
	return title


static func _read_title(path: String) -> String:
	var title := path.get_file().get_basename()
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed and packed.get_state().get_node_count() > 0:
			var root_name := String(packed.get_state().get_node_name(0))
			if not root_name in ["Node2D", "Node", "Control"]:
				title = root_name
	return title.capitalize()
