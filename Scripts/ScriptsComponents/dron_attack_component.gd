class_name DronAttackComponent
extends MeleeAttackComponent
## Descarga eléctrica en área del dron: mismo flujo que el ataque base, pero con
## el indicador parpadeando y partículas radiales en lugar de un tajo.


func _ready() -> void:
	# La descarga es un área centrada en el dron: no se orienta hacia el objetivo
	# (girarla sacaba el hitbox de encima del dron y el golpe fallaba)
	rotate_to_direction = false
	super._ready()


func _set_hitbox_active(active: bool) -> void:
	super._set_hitbox_active(active)
	if not visual_indicator:
		return
	if active and visual_indicator.has_method("transpaco"):
		visual_indicator.transpaco()
	elif not active and visual_indicator.has_method("stop"):
		visual_indicator.stop()


func _spawn_attack_fx(_direction: Vector2) -> void:
	ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, global_position, Vector2.ZERO, Color(0.6, 0.85, 1.0))
