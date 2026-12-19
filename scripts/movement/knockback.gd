class_name Knockback
extends RefCounted
## Retroceso: empuja a un personaje y le quita el control un instante para que
## el empujón se note (el movimiento normal frena la velocidad casi al momento).

## Segundos durante los que el cuerpo no obedece a su dirección de movimiento.
const DEFAULT_DURATION := 0.22


## Empuja a [param body] con [param impulse]. Usa su componente de velocidad si lo tiene.
static func apply(body: CharacterBody2D, impulse: Vector2, duration: float = DEFAULT_DURATION) -> void:
	if not is_instance_valid(body):
		return
	for child in body.get_children():
		if child is VelocityComponent or child is VelocityComponentProta:
			child.apply_knockback(impulse, duration)
			return
	body.velocity = impulse


## Impulso que aparta a [param victim] de [param source_position]: hacia el lado
## contrario y un poco hacia arriba.
static func away_from(victim: Node2D, source_position: Vector2, strength: float) -> Vector2:
	var side := signf(victim.global_position.x - source_position.x)
	if side == 0.0:
		side = 1.0
	return Vector2(side * strength, -strength * 0.45)
