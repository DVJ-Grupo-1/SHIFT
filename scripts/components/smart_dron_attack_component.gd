class_name SmartDronAttackComponent
extends DronAttackComponent
## Variante del ataque eléctrico del dron para enemigos que cargan en IA un
## círculo creciente antes de lanzarse a descargar (igual que el jugador).


## Empieza a cargar. Devuelve false si el ataque no está listo.
func ai_charge_begin() -> bool:
	if not can_attack or not hitbox_shape:
		return false
	_attack_token += 1
	can_attack = false
	_show_ring(ELECTRIC_COLOR)
	_set_charging_animation(true)
	Sfx.play(self, Sfx.Id.CHARGE_UP, global_position, 1.1)
	return true


## Tamaño del anillo según lo cargado (0 a 1).
func ai_charge_update(ratio: float) -> void:
	if _ring:
		_ring.radius = _charged_radius(clampf(ratio, 0.0, 1.0))


## Suelta la descarga con lo cargado hasta ahora.
func ai_charge_release(ratio: float) -> void:
	if _ring:
		_ring.visible = false
	_set_charging_animation(false)
	_discharge(Vector2.ZERO, _charged_radius(clampf(ratio, 0.0, 1.0)), charged_duration)
