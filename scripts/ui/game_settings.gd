class_name GameSettings
extends RefCounted
## Ajustes del jugador (sonido, pantalla y accesibilidad). Se guardan en
## [member path] y valen para todas las partidas. En el mismo fichero, en otra
## sección, van los controles reasignados ([KeyBindings]).
##
## Leer: [code]GameSettings.shake_scale()[/code], etc. Cambiar:
## [method set_value], que aplica y guarda. El menú es [SettingsMenu].

## Fichero de ajustes. Es variable para que las pruebas puedan usar otro.
static var path: String = "user://ajustes.cfg"
const SECTION := "ajustes"

## Opciones de [code]aim_time[/code]: cuánto dura el apuntado a cámara lenta.
const AIM_TIME_NAMES: PackedStringArray = ["Normal", "Doble", "Sin límite"]
const AIM_TIME_FACTORS: Array[float] = [1.0, 2.0, INF]

## Opciones de [code]screen_fx[/code]: el efecto de monitor CRT (ver ScreenFX).
const SCREEN_FX_NAMES: PackedStringArray = ["Apagado", "Suave", "Completo"]

const DEFAULTS := {
	"master": 1.0,          # volumen general (0-1)
	"music": 1.0,
	"sfx": 1.0,
	"fullscreen": false,
	"shake": 1.0,           # temblor de cámara (0 = ninguno)
	"reduce_flashes": false, # sin destellos ni parpadeo de alarma
	"aim_time": 0,          # índice de AIM_TIME_NAMES
	"show_timer": false,    # crono a la vista mientras se juega
	"screen_fx": 1,         # índice de SCREEN_FX_NAMES
}

static var _values: Dictionary = {}
static var _loaded: bool = false


static func value(key: String) -> Variant:
	_load()
	return _values.get(key, DEFAULTS.get(key))


## Cambia un ajuste, lo aplica al momento y lo guarda en disco.
static func set_value(key: String, new_value: Variant) -> void:
	_load()
	if not DEFAULTS.has(key) or _values.get(key) == new_value:
		return
	_values[key] = new_value
	apply()
	_save()


static func reset() -> void:
	_values = DEFAULTS.duplicate()
	_loaded = true
	apply()
	_save()


## Multiplicador del temblor de cámara (0-1).
static func shake_scale() -> float:
	return clampf(float(value("shake")), 0.0, 1.0)


static func show_timer() -> bool:
	return bool(value("show_timer"))


static func reduce_flashes() -> bool:
	return bool(value("reduce_flashes"))


## Por cuánto se multiplica el tiempo de apuntado (INF = sin límite).
static func aim_time_factor() -> float:
	return AIM_TIME_FACTORS[clampi(int(value("aim_time")), 0, AIM_TIME_FACTORS.size() - 1)]


## Lleva los ajustes al motor: volumen de los buses y modo de ventana.
static func apply() -> void:
	_load()
	_set_bus(&"Master", float(_values["master"]))
	_set_bus(&"Music", float(_values["music"]))
	_set_bus(&"SFX", float(_values["sfx"]))
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if bool(_values["fullscreen"]) else DisplayServer.WINDOW_MODE_WINDOWED
	var now := DisplayServer.window_get_mode()
	var is_full := now == DisplayServer.WINDOW_MODE_FULLSCREEN or now == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	# Solo se toca si cambia: no se deshace una ventana maximizada a mano
	if is_full != bool(_values["fullscreen"]):
		DisplayServer.window_set_mode(want)


static func _set_bus(bus: StringName, volume: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return
	AudioServer.set_bus_mute(index, volume <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.001)))


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_values = DEFAULTS.duplicate()
	# Los controles reasignados van en el mismo fichero y se aplican a la vez
	KeyBindings.load_saved()
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	for key: String in DEFAULTS:
		var stored: Variant = file.get_value(SECTION, key, DEFAULTS[key])
		# Un fichero tocado a mano con un tipo raro no rompe nada: se ignora
		if typeof(stored) == typeof(DEFAULTS[key]) or (stored is int and DEFAULTS[key] is float):
			_values[key] = stored


static func _save() -> void:
	var file := ConfigFile.new()
	file.load(path) # conserva las demás secciones (los controles)
	for key: String in _values:
		file.set_value(SECTION, key, _values[key])
	file.save(path)
