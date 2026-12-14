class_name GameProgress
extends RefCounted
## Progreso del jugador: cuántos niveles de la secuencia tiene desbloqueados.
## El primero siempre lo está; ganar un nivel desbloquea el siguiente.
## Se guarda en [member save_path] y sobrevive entre partidas.

const SECTION := "progreso"

## Fichero de guardado. Borrarlo reinicia el progreso.
static var save_path: String = "user://progreso.cfg"
## Último nivel de la secuencia en el que se ha entrado: al volver al lobby, el
## jugador aparece junto a su terminal.
static var last_played: String = ""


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


## Vuelve a dejar desbloqueado solo el primer nivel.
static func reset() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
