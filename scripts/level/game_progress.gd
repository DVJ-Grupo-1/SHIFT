class_name GameProgress
extends RefCounted
## Progreso del jugador: qué niveles de la secuencia ha ganado. El primero
## siempre está abierto; ganar uno abre los siguientes hasta el primer obligatorio.
## Se guarda en [member save_path] y sobrevive entre partidas.

const SECTION := "progreso"
## Mejores tiempos por nivel (clave: nombre del archivo de la escena).
const TIMES_SECTION := "tiempos"

## Fichero de guardado. Borrarlo reinicia el progreso.
static var save_path: String = "user://progreso.cfg"

## El guardado ya leído. Las terminales del lobby lo consultan varias veces por
## segundo cada una: leer el fichero en cada consulta daba tirones.
static var _cache: ConfigFile = null
static var _cache_path: String = ""


## Nombres de archivo que tenían los niveles antes de ordenarlos por su puesto
## en el lobby. Un guardado anterior los usa como clave: se traducen al leerlo.
const RENAMED := {
	"nivel_01.tscn": "01_primer_contacto.tscn",
	"Nivelprueba.tscn": "02_paciente_cero.tscn",
	"nivel_02.tscn": "03_galeria_de_tiro.tscn",
	"nivel_14.tscn": "04_fuego_cruzado.tscn",
	"level_1.tscn": "05_visita_guiada.tscn",
	"nivel_03.tscn": "06_el_pozo.tscn",
	"nivel_04.tscn": "07_el_nucleo.tscn",
	"nivelpruebillasanti.tscn": "08_calentamiento.tscn",
	"nivel_06.tscn": "09_prensa_hidraulica.tscn",
	"nivel_09.tscn": "10_que_no_caiga.tscn",
	"nivel_11.tscn": "11_dientes_de_sierra.tscn",
	"NivelH1.tscn": "12_bloque_de_celdas.tscn",
	"nivel_10.tscn": "13_pared_de_cristal.tscn",
	"NivelH2.tscn": "14_cintas_gemelas.tscn",
	"nivel_12.tscn": "15_dolor_de_ruedas.tscn",
	"NivelH4.tscn": "16_nido_de_torretas.tscn",
	"NivelH3.tscn": "17_el_avispero.tscn",
}


## El guardado, leído del disco solo la primera vez (o si cambia [member save_path]).
static func _read() -> ConfigFile:
	if _cache == null or _cache_path != save_path:
		_cache = ConfigFile.new()
		_cache.load(save_path)
		_cache_path = save_path
		_migrate_names(_cache)
	return _cache


## Pasa a los nombres nuevos los niveles ganados y sus tiempos de un guardado
## hecho con los nombres de archivo antiguos (ver [constant RENAMED]).
static func _migrate_names(config: ConfigFile) -> void:
	var changed := false
	if config.has_section_key(SECTION, BEATEN_KEY):
		var won := []
		for file: String in config.get_value(SECTION, BEATEN_KEY, []) as Array:
			var current: String = RENAMED.get(file, file)
			changed = changed or current != file
			if not current in won:
				won.append(current)
		if changed:
			config.set_value(SECTION, BEATEN_KEY, won)
	if config.has_section(TIMES_SECTION):
		for file in config.get_section_keys(TIMES_SECTION):
			if not RENAMED.has(file):
				continue
			var seconds := float(config.get_value(TIMES_SECTION, file, -1.0))
			var kept := float(config.get_value(TIMES_SECTION, RENAMED[file], -1.0))
			if kept <= 0.0 or (seconds > 0.0 and seconds < kept):
				config.set_value(TIMES_SECTION, RENAMED[file], seconds)
			config.erase_section_key(TIMES_SECTION, file)
			changed = true
	if changed:
		config.save(save_path)


## Olvida lo leído: la próxima consulta vuelve al disco. (No se llama `reload`:
## ese nombre ya es de Script y recargaría la clase entera, estáticas incluidas.)
static func forget_cache() -> void:
	_cache = null


## Clave con la lista de niveles ganados (nombres de archivo de sus escenas).
const BEATEN_KEY := "ganados"


## Nombres de archivo de los niveles ya ganados. Un guardado antiguo solo traía
## un contador ("desbloqueados"): equivale a haber ganado todos los anteriores.
static func beaten() -> Array:
	var config := _read()
	if config.has_section_key(SECTION, BEATEN_KEY):
		return (config.get_value(SECTION, BEATEN_KEY, []) as Array).duplicate()
	var result := []
	var sequence := LevelSequence.load_default()
	var count := int(config.get_value(SECTION, "desbloqueados", 1))
	if sequence:
		for i in mini(count - 1, sequence.levels.size()):
			result.append(LevelSequence.normalize(sequence.levels[i]).get_file())
	return result


## ¿Se ha ganado ya el nivel número [param index] de la secuencia?
static func is_beaten(index: int) -> bool:
	return _is_beaten(index, LevelSequence.load_default(), beaten())


static func _is_beaten(index: int, sequence: LevelSequence, won: Array) -> bool:
	if sequence == null or index < 0 or index >= sequence.levels.size():
		return false
	return LevelSequence.normalize(sequence.levels[index]).get_file() in won


## Niveles a los que se puede entrar (como mínimo, el primero).
static func unlocked_count() -> int:
	var sequence := LevelSequence.load_default()
	if sequence == null:
		return 1
	var won := beaten()
	var count := 0
	for i in sequence.levels.size():
		if _is_unlocked(i, sequence, won):
			count += 1
	return maxi(count, 1)


## ¿Se puede entrar ya al nivel número [param index] (empezando en 0)? El primero
## siempre; los demás, si se ha ganado alguno anterior sin dejar entre medias un
## nivel obligatorio sin ganar (los opcionales se pueden saltar).
static func is_unlocked(index: int) -> bool:
	return _is_unlocked(index, LevelSequence.load_default(), beaten())


static func _is_unlocked(index: int, sequence: LevelSequence, won: Array) -> bool:
	if index == 0:
		return true
	if sequence == null or index < 0 or index >= sequence.levels.size():
		return false
	for previous in range(index - 1, -1, -1):
		if _is_beaten(previous, sequence, won):
			return true
		if not sequence.is_optional(previous):
			return false
	return true


## Anota que se ha ganado [param scene_path]: abre lo que va detrás.
static func complete(scene_path: String) -> void:
	var sequence := LevelSequence.load_default()
	var index := sequence.index_of(scene_path) if sequence else -1
	if index < 0:
		return
	var won := beaten()
	var file := LevelSequence.normalize(scene_path).get_file()
	if file in won:
		return
	won.append(file)
	var config := _read()
	config.set_value(SECTION, BEATEN_KEY, won)
	config.save(save_path)


## Mejor tiempo guardado de [param scene_path] en segundos (-1 si aún no hay).
static func best_time(scene_path: String) -> float:
	var config := _read()
	return float(config.get_value(TIMES_SECTION, scene_path.get_file(), -1.0))


## Guarda [param seconds] si mejora la marca del nivel. Devuelve true si es récord.
static func record_time(scene_path: String, seconds: float) -> bool:
	var best := best_time(scene_path)
	if seconds <= 0.0 or (best > 0.0 and seconds >= best):
		return false
	var config := _read()
	config.set_value(TIMES_SECTION, scene_path.get_file(), seconds)
	config.save(save_path)
	return true


## Vuelve a dejar desbloqueado solo el primer nivel.
const SOCKETS_SECTION := "enchufes"


## ¿Está ya reparado el enchufe averiado [param key]?
static func is_repaired(key: String) -> bool:
	var config := _read()
	return bool(config.get_value(SOCKETS_SECTION, key, false))


## Apunta que el enchufe averiado [param key] ya funciona.
static func repair(key: String) -> void:
	var config := _read()
	config.set_value(SOCKETS_SECTION, key, true)
	config.save(save_path)


static func reset() -> void:
	_cache = null
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
