class_name Conveyor
extends RefCounted
## Cintas transportadoras: capas de tiles (TileMapLayer) llamadas, o metidas en
## el grupo, "CorredoraDerecha" / "CorredoraIzquierda". Empujan a cualquier
## personaje que esté de pie sobre ellas, sea el jugador o un robot.

const RIGHT := &"CorredoraDerecha"
const LEFT := &"CorredoraIzquierda"
## Empuje por defecto, en px/s añadidos cada fotograma (el rozamiento del cuerpo lo equilibra).
const DEFAULT_SPEED := 40.0

## Animación: los listones de la cinta ocupan estas filas del tile y se repiten
## cada BELT_PERIOD píxeles, así que basta desplazarlos en bucle.
const BELT_ROWS := Vector2i(4, 12)
const BELT_PERIOD := 4
## Píxeles por segundo a los que se ven correr los listones.
const BELT_FPS := 12.0
const BELT_NODE := &"CintaAnimada"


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
	for layer in _layers(scene):
		if layer.tile_set.get_physics_layers_count() == 0:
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


## Pone en marcha las cintas de la escena de [param context]: sobre cada tramo
## dibuja sus listones corriendo hacia donde empuja. Los remates (los tiles
## cuyos listones no se repiten) se quedan quietos.
static func animate(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var scene := context.get_tree().current_scene
	if scene == null:
		scene = context.get_parent()
	for layer in _layers(scene):
		if layer.has_node(NodePath(BELT_NODE)):
			continue
		var holder := Node2D.new()
		holder.name = BELT_NODE
		layer.add_child(holder)
		var direction := 1 if (layer.name == RIGHT or layer.is_in_group(RIGHT)) else -1
		var frames_by_tile := {}
		for cell in layer.get_used_cells():
			var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
			if source == null or source.texture == null:
				continue
			var coords := layer.get_cell_atlas_coords(cell)
			var key := Vector3i(layer.get_cell_source_id(cell), coords.x, coords.y)
			if not frames_by_tile.has(key):
				frames_by_tile[key] = _belt_frames(source, coords, direction)
			var frames := frames_by_tile[key] as SpriteFrames
			if frames == null:
				continue
			var sprite := AnimatedSprite2D.new()
			sprite.sprite_frames = frames
			sprite.position = layer.map_to_local(cell) + Vector2(0.0, (BELT_ROWS.x + BELT_ROWS.y) * 0.5 - layer.tile_set.tile_size.y * 0.5)
			holder.add_child(sprite)
			sprite.play(&"default")


## Capas de cinta de [param scene] (por nombre o por grupo).
static func _layers(scene: Node) -> Array[TileMapLayer]:
	var result: Array[TileMapLayer] = []
	for node in scene.find_children("*", "TileMapLayer", true, false):
		var layer := node as TileMapLayer
		if layer.tile_set == null:
			continue
		if layer.name == RIGHT or layer.name == LEFT or layer.is_in_group(RIGHT) or layer.is_in_group(LEFT):
			result.append(layer)
	return result


## Fotogramas de los listones del tile [param coords] corriendo en
## [param direction], o null si sus listones no se repiten (un remate).
static func _belt_frames(source: TileSetAtlasSource, coords: Vector2i, direction: int) -> SpriteFrames:
	var atlas := source.texture.get_image()
	if atlas == null:
		return null
	if atlas.is_compressed():
		atlas.decompress()
	var region := source.get_tile_texture_region(coords)
	var strip := atlas.get_region(Rect2i(region.position + Vector2i(0, BELT_ROWS.x), Vector2i(region.size.x, BELT_ROWS.y - BELT_ROWS.x)))
	var width := strip.get_width()
	for y in strip.get_height():
		for x in width:
			if strip.get_pixel(x, y) != strip.get_pixel((x + BELT_PERIOD) % width, y):
				return null
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", BELT_FPS)
	frames.set_animation_loop(&"default", true)
	for step in BELT_PERIOD:
		var image := Image.create(width, strip.get_height(), false, strip.get_format())
		for y in strip.get_height():
			for x in width:
				image.set_pixel(x, y, strip.get_pixel(posmod(x - step * direction, width), y))
		frames.add_frame(&"default", ImageTexture.create_from_image(image))
	return frames
