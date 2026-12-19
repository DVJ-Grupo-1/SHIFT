class_name OneWayPlatforms
extends RefCounted
## Utilidades para las plataformas atravesables (tiles con colisión one-way):
## se pueden pisar desde arriba y atravesar desde abajo.

## Margen one-way que se da a las plataformas al cargar el nivel. Con el de
## serie (1 px) un cuerpo que llega andando desde un suelo algo más bajo que la
## plataforma (el del tileset base lo está 1,1 px) entra en ella de lado y cae.
const MARGIN := 5.0
## Píxeles que se hunde el cuerpo para soltarse de la plataforma. Tiene que
## superar el margen one-way del tile y ser menor que su grosor (11 px).
const DROP_DISTANCE := 7.0


## Amplía el margen one-way de todas las plataformas atravesables de la escena
## de [param context]. Se hace al vuelo, sin tocar los TileSet guardados.
static func widen_margins(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var scene := context.get_tree().current_scene
	if scene == null:
		scene = context.get_parent()
	var done := {}
	for node in scene.find_children("*", "TileMapLayer", true, false):
		var tile_set := (node as TileMapLayer).tile_set
		if tile_set == null or done.has(tile_set) or tile_set.get_physics_layers_count() == 0:
			continue
		done[tile_set] = true
		for i in tile_set.get_source_count():
			var source := tile_set.get_source(tile_set.get_source_id(i)) as TileSetAtlasSource
			if source == null:
				continue
			for t in source.get_tiles_count():
				var data := source.get_tile_data(source.get_tile_id(t), 0)
				for polygon in data.get_collision_polygons_count(0):
					if data.is_collision_polygon_one_way(0, polygon) and data.get_collision_polygon_one_way_margin(0, polygon) < MARGIN:
						data.set_collision_polygon_one_way_margin(0, polygon, MARGIN)


## ¿Es atravesable el tile de [param layer] que hay justo detrás del punto de
## impacto? [param normal] es la normal de la superficie golpeada.
static func is_one_way_at(layer: TileMapLayer, hit_position: Vector2, normal: Vector2) -> bool:
	if layer == null:
		return false
	# Un paso hacia dentro del tile: los tiles vecinos comparten cuerpo físico,
	# así que la celda se deduce de la posición y no del RID del impacto.
	var inside := hit_position - normal * 2.0
	var tile_data := layer.get_cell_tile_data(layer.local_to_map(layer.to_local(inside)))
	if tile_data == null:
		return false
	for i in tile_data.get_collision_polygons_count(0):
		if tile_data.is_collision_polygon_one_way(0, i):
			return true
	return false


## ¿Está [param body] apoyado únicamente sobre plataformas atravesables?
static func is_standing_on(body: CharacterBody2D) -> bool:
	if body == null or not body.is_on_floor():
		return false
	var found := false
	for i in body.get_slide_collision_count():
		var collision := body.get_slide_collision(i)
		if collision.get_normal().y > -0.7:
			continue # No es suelo (pared o techo)
		var collider := collision.get_collider()
		# Plataformas sueltas (las del menú) se marcan con el meta «one_way»
		if collider is Object and (collider as Object).has_meta(&"one_way"):
			found = true
			continue
		if not is_one_way_at(collider as TileMapLayer, collision.get_position(), collision.get_normal()):
			return false # También pisa suelo macizo: no puede bajar por ahí
		found = true
	return found


## Hace que [param body] se deje caer a través de la plataforma que pisa.
## Devuelve false (y no hace nada) si no está sobre una plataforma atravesable.
static func drop_through(body: CharacterBody2D) -> bool:
	if not is_standing_on(body):
		return false
	# Una vez por debajo de la superficie, la colisión one-way deja de sostenerlo
	body.global_position.y += DROP_DISTANCE
	body.velocity.y = maxf(body.velocity.y, 40.0)
	return true


## ¿Choca contra los tiles un proyectil ([param area]) que viaja en [param direction]?
## Los tiles macizos lo paran siempre; las plataformas atravesables solo cuando
## cae sobre ellas, igual que hacen con los personajes: desde abajo (o de lado)
## las atraviesa.
static func projectile_hits_tiles(area: Area2D, direction: Vector2) -> bool:
	for body in area.get_overlapping_bodies():
		var layer := body as TileMapLayer
		if layer == null:
			continue
		var tile_data := layer.get_cell_tile_data(layer.local_to_map(layer.to_local(area.global_position)))
		if tile_data == null or tile_data.get_collision_polygons_count(0) == 0:
			continue # Roza el cuerpo del tilemap, pero su centro aún no está dentro de un tile sólido
		var one_way := false
		for i in tile_data.get_collision_polygons_count(0):
			if tile_data.is_collision_polygon_one_way(0, i):
				one_way = true
		if not one_way or direction.y > 0.1:
			return true
	return false
