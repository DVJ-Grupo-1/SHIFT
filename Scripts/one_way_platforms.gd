class_name OneWayPlatforms
extends RefCounted
## Utilidades para las plataformas atravesables (tiles con colisión one-way):
## se pueden pisar desde arriba y atravesar desde abajo.

## Píxeles que se hunde el cuerpo para soltarse de la plataforma. Tiene que
## superar el margen one-way del tile (1 px por defecto) y ser menor que su grosor.
const DROP_DISTANCE := 3.0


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
		if not is_one_way_at(collision.get_collider() as TileMapLayer, collision.get_position(), collision.get_normal()):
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
