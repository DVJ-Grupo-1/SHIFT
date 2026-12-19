class_name StepClimb
extends RefCounted
## Sube escalones de un par de píxeles. Los tilesets no tienen todos el suelo a
## la misma altura (el de la base queda 1,1 px por debajo de los demás), así que
## donde se juntan dos estilos queda un bordillo que frenaba en seco a quien
## llegaba andando: solo se pasaba saltando.

## Altura máxima, en píxeles, que se sube sin saltar.
const MAX_STEP := 3.0


## Mueve [param body] como [code]move_and_slide()[/code] y, si un bordillo lo ha
## frenado, lo sube. Devuelve lo mismo que [code]move_and_slide()[/code].
static func move(body: CharacterBody2D) -> bool:
	var wanted := body.velocity.x
	var collided := body.move_and_slide()
	if absf(wanted) < 1.0 or not body.is_on_floor() or not body.is_on_wall():
		return collided
	var side := signf(wanted)
	# Solo si lo que frena está delante, hay sitio encima y, más arriba, paso libre
	if body.get_wall_normal().x * side > -0.7:
		return collided
	var here := body.global_transform
	if body.test_move(here, Vector2(0.0, -MAX_STEP)):
		return collided
	var raised := here.translated(Vector2(0.0, -MAX_STEP))
	if body.test_move(raised, Vector2(side * 2.0, 0.0)):
		return collided # es una pared de verdad
	body.global_position += Vector2(side * 2.0, -MAX_STEP)
	body.move_and_collide(Vector2(0.0, MAX_STEP)) # se posa sobre el bordillo
	body.velocity.x = wanted
	return collided
