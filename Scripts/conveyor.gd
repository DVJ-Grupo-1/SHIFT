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


## Tapa los huecos de las cintas de la escena de [param context]: algún tile de
## cinta no trae colisión en el TileSet y quien lo pisaba se hundía por él (y,
## al no tener tampoco oclusor, la luz lo pintaba distinto). Se hace al vuelo al
## cargar el nivel, sin tocar el TileSet guardado.
static func fill_gaps(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var scene := context.get_tree().current_scene
	if scene == null:
		scene = context.get_parent()
	for node in scene.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer.tile_set == null or layer.tile_set.get_physics_layers_count() == 0:
			continue
		if not (layer.name == RIGHT or layer.name == LEFT or layer.is_in_group(RIGHT) or layer.is_in_group(LEFT)):
			continue
		var half := Vector2(layer.tile_set.tile_size) * 0.5
		var square := PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)])
		for cell in layer.get_used_cells():
			var data := layer.get_cell_tile_data(cell)
			if data == null:
				continue
			if data.get_collision_polygons_count(0) == 0:
				data.add_collision_polygon(0)
				data.set_collision_polygon_points(0, 0, square)
			# La luz saca sus sombras de la colisión del TileSet (LevelLighting):
			# sin su oclusor, ese tile quedaba iluminado distinto que el resto de la cinta
			if layer.tile_set.get_occlusion_layers_count() > 0 and data.get_occluder_polygons_count(0) == 0:
				var occluder := OccluderPolygon2D.new()
				occluder.polygon = square
				data.set_occluder_polygons_count(0, 1)
				data.set_occluder_polygon(0, 0, occluder)
