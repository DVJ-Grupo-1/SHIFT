class_name Conveyor
extends RefCounted
## Cintas transportadoras: capas de tiles (TileMapLayer) llamadas, o metidas en
## el grupo, "CorredoraDerecha" / "CorredoraIzquierda". Empujan a cualquier
## personaje que esté de pie sobre ellas, sea el jugador o un robot.

const RIGHT := &"CorredoraDerecha"
const LEFT := &"CorredoraIzquierda"
## Empuje por defecto. La cinta lleva a quien la pisa a CARRY_FACTOR veces esto, en px/s.
const DEFAULT_SPEED := 40.0

## Animación: lo que corre es la goma, no los rodillos de dentro. La goma son
## las filas BELT_TOP (cara de arriba, la que arrastra) y BELT_BOTTOM (la de
## abajo, que vuelve en sentido contrario); su dibujo se repite cada
## BELT_PERIOD píxeles, así que basta desplazarlo en bucle.
const BELT_TOP: Array[int] = [1, 2]
const BELT_BOTTOM: Array[int] = [13, 14]
const BELT_PERIOD := 8
## Columna desde la que se lee el dibujo de la goma: ahí la tienen todos los
## tiles, también los remates de los extremos.
const BELT_SAMPLE := 4
## Píxeles por segundo a los que se ve correr la goma.
const BELT_FPS := 24.0
const BELT_NODE := &"CintaAnimada"


## Capas de cinta de la escena en curso, para no buscarlas en cada fotograma.
static var _cached_scene: int = 0
static var _cached_layers: Array[TileMapLayer] = []


## Sentido de la cinta que pisa [param body]: 1 derecha, -1 izquierda, 0 si no pisa ninguna.
##
## Se mira qué tile hay justo bajo los pies, no con qué ha chocado el cuerpo en
## este fotograma: parado sobre la cinta hay fotogramas sin ningún choque, y en
## ellos la cinta «soltaba» al cuerpo y el empuje iba a tirones.
static func direction_under(body: CharacterBody2D) -> float:
	if body == null or not body.is_on_floor():
		return 0.0
	var layers := _scene_layers(body)
	if layers.is_empty():
		return 0.0
	var rect := TileHazards.body_rect(body)
	var below := rect.end.y + 3.0
	var inset := minf(2.0, rect.size.x * 0.25)
	# Manda lo que hay bajo el centro; con el centro en el aire (asomado al
	# borde), lo que pise cualquiera de los dos lados
	var total := 0.0
	for x: float in [rect.get_center().x, rect.position.x + inset, rect.end.x - inset]:
		var side := _direction_at(layers, Vector2(x, below))
		if side != 0.0 and total == 0.0:
			total = side
	return total


## Sentido de la cinta que ocupa el punto [param point] del mundo (0 = ninguna).
static func _direction_at(layers: Array[TileMapLayer], point: Vector2) -> float:
	for layer in layers:
		if not is_instance_valid(layer) or not layer.enabled:
			continue
		if layer.get_cell_source_id(layer.local_to_map(layer.to_local(point))) == -1:
			continue
		return 1.0 if (layer.name == RIGHT or layer.is_in_group(RIGHT)) else -1.0
	return 0.0


static func _scene_layers(context: Node) -> Array[TileMapLayer]:
	var scene := context.get_tree().current_scene
	if scene == null:
		scene = context.get_parent()
	if scene.get_instance_id() != _cached_scene or _cached_layers.any(func(layer: TileMapLayer) -> bool: return not is_instance_valid(layer)):
		_cached_scene = scene.get_instance_id()
		_cached_layers = _layers(scene)
	return _cached_layers


## Velocidad a la que una cinta lleva a quien la pisa, por cada px/s de empuje
## (con el empuje por defecto, 120 px/s).
const CARRY_FACTOR := 3.0
## Aceleración (px/s²) con la que la cinta te pone a su velocidad, y con la que
## el suelo normal te frena al salir de ella.
const CARRY_GRIP := 900.0
## En el aire el arrastre se conserva casi entero (s^-1): saltar sobre una cinta
## no te frena en seco para volver a acelerarte al caer.
const CARRY_AIR_DECAY := 0.4


## Nueva velocidad de arrastre de [param body], que llevaba [param current]:
## sobre una cinta tiende a la de la cinta, en el aire se conserva y en suelo
## normal se pierde enseguida.
static func carry(body: CharacterBody2D, current: float, speed: float, delta: float) -> float:
	if body == null:
		return 0.0
	if not body.is_on_floor():
		return current * maxf(1.0 - CARRY_AIR_DECAY * delta, 0.0)
	return move_toward(current, direction_under(body) * speed * CARRY_FACTOR, CARRY_GRIP * delta)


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
## dibuja la goma corriendo hacia donde empuja (la cara de abajo, de vuelta).
## Los rodillos de dentro se quedan quietos.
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
			# Un tile puede ir volteado de dos maneras que se anulan entre sí: al
			# pintarlo (el bit de la celda) y por ser una alternativa volteada del
			# TileSet. Mirar solo la primera dibujaba al revés los remates de las
			# cintas hechas a mano
			var data := layer.get_cell_tile_data(cell)
			var flipped := ((layer.get_cell_alternative_tile(cell) & TileSetAtlasSource.TRANSFORM_FLIP_H) != 0) != (data != null and data.flip_h)
			var key := [layer.get_cell_source_id(cell), coords, flipped]
			if not frames_by_tile.has(key):
				frames_by_tile[key] = _belt_frames(source, coords, direction, flipped)
			var frames := frames_by_tile[key] as SpriteFrames
			if frames == null:
				continue
			var sprite := AnimatedSprite2D.new()
			sprite.sprite_frames = frames
			sprite.position = layer.map_to_local(cell)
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


## Fotogramas del tile [param coords] con la goma corriendo en
## [param direction] (la cara de abajo, al revés), o null si el tile no tiene
## el dibujo de goma esperado. Los rodillos de dentro no se tocan.
static func _belt_frames(source: TileSetAtlasSource, coords: Vector2i, direction: int, flipped: bool) -> SpriteFrames:
	var atlas := source.texture.get_image()
	if atlas == null:
		return null
	if atlas.is_compressed():
		atlas.decompress()
	var original := atlas.get_region(source.get_tile_texture_region(coords))
	var width := original.get_width()
	if width < BELT_SAMPLE + BELT_PERIOD or original.get_height() <= BELT_BOTTOM[-1]:
		return null
	var tile := original.duplicate() as Image
	if flipped:
		tile.flip_x()
	# Dibujo de la goma en cada fila (del tile sin voltear, para que case con
	# los vecinos) y qué píxeles del tile son goma: los de esos mismos colores
	var rows := {}
	for y: int in BELT_TOP + BELT_BOTTOM:
		var pattern: Array[Color] = []
		for i in BELT_PERIOD:
			pattern.append(original.get_pixel(BELT_SAMPLE + i, y))
		rows[y] = pattern
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", BELT_FPS)
	frames.set_animation_loop(&"default", true)
	for step in BELT_PERIOD:
		var image := tile.duplicate() as Image
		for y: int in rows:
			var pattern: Array[Color] = rows[y]
			var way := direction if y in BELT_TOP else -direction
			for x in width:
				if tile.get_pixel(x, y) in pattern:
					image.set_pixel(x, y, pattern[posmod(x - BELT_SAMPLE - step * way, BELT_PERIOD)])
		frames.add_frame(&"default", ImageTexture.create_from_image(image))
	return frames
