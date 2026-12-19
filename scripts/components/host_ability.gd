class_name HostAbility
extends Node
## Habilidad secundaria de un enemigo, que el jugador usa con el clic derecho
## (acción "habilidad") mientras lo posee. El HUD la muestra con su propio icono.
##
## Para dar una habilidad a un enemigo, añade a su escena un nodo hijo con un
## script que herede de este y sobrescriba [method _activate] (ver DashAbility).

## Nombre que muestra el HUD bajo el icono.
@export var ability_name: String = "HABILIDAD"
## Segundos entre usos.
@export var cooldown: float = 1.5
## Segundos que dura el efecto (el HUD la marca como activa mientras tanto).
@export var duration: float = 0.35

var _ready_in: float = 0.0
var _active_left: float = 0.0


## Habilidad de [param body], o null si ese enemigo no tiene ninguna.
static func of(body: Node) -> HostAbility:
	if not is_instance_valid(body):
		return null
	for child in body.get_children():
		if child is HostAbility:
			return child
	return null


func can_use() -> bool:
	return _ready_in <= 0.0 and _active_left <= 0.0


func is_active() -> bool:
	return _active_left > 0.0


## Recarga de 0 (recién usada) a 1 (lista).
func ready_ratio() -> float:
	if cooldown <= 0.0:
		return 1.0
	return 1.0 - clampf(_ready_in / cooldown, 0.0, 1.0)


## Usa la habilidad hacia [param direction]. Devuelve false si aún se está recargando.
func use(direction: Vector2) -> bool:
	if not can_use():
		return false
	_active_left = duration
	_ready_in = cooldown
	_activate(direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT)
	return true


func _physics_process(delta: float) -> void:
	if _active_left > 0.0:
		_active_left -= delta
		if _active_left <= 0.0:
			_finish()
	else:
		_ready_in = maxf(_ready_in - delta, 0.0)


## Lo que hace la habilidad. [param _direction] viene normalizada.
func _activate(_direction: Vector2) -> void:
	pass


## Se llama al acabar [member duration].
func _finish() -> void:
	pass
