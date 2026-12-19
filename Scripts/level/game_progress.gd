class_name GameProgress
extends RefCounted
## Progreso del jugador: cuántos niveles de la secuencia tiene desbloqueados.
## El primero siempre lo está; ganar un nivel desbloquea el siguiente.
## Se guarda en [member save_path] y sobrevive entre partidas.

const SECTION := "progreso"
## Mejores tiempos por nivel (clave: nombre del archivo de la escena).
const TIMES_SECTION := "tiempos"

## Fichero de guardado. Borrarlo reinicia el progreso.
static var save_path: String = "user://progreso.cfg"


## Niveles a los que se puede entrar (como mínimo, el primero).
static func unlocked_count() -> int:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return 1
	return maxi(int(config.get_value(SECTION, "desbloqueados", 1)), 1)


## ¿Se puede entrar ya al nivel número [param index] (empezando en 0) de la secuencia?
static func is_unlocked(index: int) -> bool:
	return index >= 0 and index < unlocked_count()


## Anota que se ha ganado [param scene_path]: desbloquea el nivel que va detrás.
static func complete(scene_path: String) -> void:
	var sequence := LevelSequence.load_default()
	var index := sequence.index_of(scene_path) if sequence else -1
	if index < 0 or index + 2 <= unlocked_count():
		return
	var config := ConfigFile.new()
	config.load(save_path)
	config.set_value(SECTION, "desbloqueados", index + 2)
	config.save(save_path)


## Mejor tiempo guardado de [param scene_path] en segundos (-1 si aún no hay).
static func best_time(scene_path: String) -> float:
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return -1.0
	return float(config.get_value(TIMES_SECTION, scene_path.get_file(), -1.0))


## Guarda [param seconds] si mejora la marca del nivel. Devuelve true si es récord.
static func record_time(scene_path: String, seconds: float) -> bool:
	var best := best_time(scene_path)
	if seconds <= 0.0 or (best > 0.0 and seconds >= best):
		return false
	var config := ConfigFile.new()
	config.load(save_path)
	config.set_value(TIMES_SECTION, scene_path.get_file(), seconds)
	config.save(save_path)
	return true


## Vuelve a dejar desbloqueado solo el primer nivel.
static func reset() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
