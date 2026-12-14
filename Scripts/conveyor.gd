class_name Conveyor
extends RefCounted
## Cintas transportadoras: capas de tiles (TileMapLayer) llamadas, o metidas en
## el grupo, "CorredoraDerecha" / "CorredoraIzquierda". Empujan a cualquier
## personaje que esté de pie sobre ellas, sea el jugador o un robot.

const RIGHT := &"CorredoraDerecha"
const LEFT := &"CorredoraIzquierda"
## Empuje por defecto, en px/s añadidos cada fotograma (el rozamiento del cuerpo lo equilibra).
const DEFAULT_SPEED := 40.0


## Sentido de la cinta que pisa [param body]: 1 derecha, -1 izquierda, 0 si no pisa ninguna.
static func direction_under(body: CharacterBody2D) -> float:
	if body == null or not body.is_on_floor():
		return 0.0
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		# Solo cuenta lo que pisa, no una cinta contra la que choca de lado
		if collision.get_normal().y > -0.7:
			continue
		var layer := collision.get_collider() as TileMapLayer
		if layer == null:
			continue
		if layer.name == RIGHT or layer.is_in_group(RIGHT):
			return 1.0
		if layer.name == LEFT or layer.is_in_group(LEFT):
			return -1.0
	return 0.0


## Añade a la velocidad de [param body] el empuje de la cinta que pisa.
static func push(body: CharacterBody2D, speed: float = DEFAULT_SPEED) -> void:
	var direction := direction_under(body)
	if direction != 0.0:
		body.velocity.x += direction * speed
