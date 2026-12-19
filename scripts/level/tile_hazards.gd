class_name TileHazards
extends Node
## Trampas hechas con tiles: púas electrificadas (los pinchos del tileset, con
## corriente: son el cortafuegos del sistema y a un virus lo borra la descarga)
## y rayos láser verticales del tileset industrial. Reconoce esos tiles en cualquier TileMapLayer del nivel (da igual
## en qué capa los hayan pintado) y daña a quien los toque, enemigos incluidos.
##
## También sabe decir si hay una trampa delante de un personaje
## ([method danger_ahead]): la IA lo usa para no meterse en ellas al patrullar.
##
## Hay uno por escena y se crea solo cuando aparece el jugador
## ([method ensure]); no hace falta añadirlo a mano a cada nivel.

const GROUP := &"tile_hazards"
## Grupo de las barreras láser hechas con escena (scenes/level/laser_barrier.tscn).
const BARRIER_GROUP := &"laser_barriers"
## Los cuerpos de este grupo no reciben daño de los pinchos (sí de láseres y
## pistones) y la IA los pisa sin rodearlos. Lo lleva el robot de ruedas.
const SPIKE_IMMUNE_GROUP := &"spike_immune"

## Textura del atlas cuyos tiles se consideran trampas.
const HAZARD_TEXTURE := "tileset.png"

enum Kind { NONE, SPIKES, LASER, DRY_SPIKES }

## Los pinchos pintados en una capa cuyo nombre empiece así no llevan corriente:
## al virus suelto no le hacen nada (no tiene cuerpo que pinchar), pero sí al
## cuerpo que posea y a los enemigos. No chisporrotean, y así se distinguen.
const DRY_LAYER := "PinchosSecos"
const DRY_COLOR := Color(0.75, 0.78, 0.85)

## Zona dañina dentro de la celda (16 px, origen en su centro). Algo más
## pequeña que el dibujo para que rozar el tile de al lado no cuente.
const SPIKES_AREA := Rect2(-5.0, -1.0, 10.0, 9.0) # mitad inferior de la celda: ahí está su colisión
const LASER_AREA := Rect2(-2.0, -5.0, 4.0, 10.0)

@export var spikes_damage: float = 25.0
@export var laser_damage: float = 35.0
## Segundos de margen entre dos daños seguidos al mismo cuerpo.
@export var hit_interval: float = 0.7
## Impulso con el que la trampa aparta a quien la toca.
@export var knockback: float = 240.0
## Si es false solo dañan al bando del jugador (a pie o dentro de un huésped).
@export var hurts_enemies: bool = true

const LASER_COLOR := Color(1.0, 0.3, 0.25)
## Corriente de las púas: ámbar, para no confundirla con el rojo del láser.
const SPIKE_COLOR := Color(1.0, 0.55, 0.2)
## Altura de las puntas respecto al centro de la celda.
const SPIKE_TIPS_Y := 1.0
## Segundos entre dos trazados del arco eléctrico.
const ARC_INTERVAL := 0.08

var _layers: Array[TileMapLayer] = []
## Efectos de cada celda de láser: [{layer, cell, nodes}] (para apagarlos con el rayo animado)
var _laser_fx: Array[Dictionary] = []
## Arco eléctrico de cada tramo de púas: [{line, cells}]
var _spike_arcs: Array[Dictionary] = []
var _arc_in: float = 0.0
## instance_id del cuerpo -> instante (s) a partir del cual puede volver a recibir daño
var _next_hit: Dictionary = {}
var _clock: float = 0.0


## Garantiza que la escena actual tiene su gestor de trampas.
static func ensure(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var tree := context.get_tree()
	if tree.get_first_node_in_group(GROUP):
		return
	var hazards := TileHazards.new()
	hazards.name = "TileHazards"
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(hazards)


## ¿Hay una trampa (pinchos o láser, esté encendido o no) justo delante de
## [param body] si avanza hacia [param direction_x]? Para los que andan se mira
## también por debajo, por si lo que tienen delante es un foso con pinchos.
static func danger_ahead(body: CharacterBody2D, direction_x: float, walks: bool = true) -> bool:
	if direction_x == 0.0 or not is_instance_valid(body) or not body.is_inside_tree():
		return false
	var area := body_rect(body)
	area.position.x += signf(direction_x) * (area.size.x * 0.5 + 8.0)
	area = area.grow_individual(0.0, 2.0, 0.0, 48.0 if walks else 4.0)
	var tree := body.get_tree()
	var hazards := tree.get_first_node_in_group(GROUP) as TileHazards
	if hazards and hazards._has_hazard_in(area, body.is_in_group(SPIKE_IMMUNE_GROUP)):
		return true
	for barrier in tree.get_nodes_in_group(BARRIER_GROUP):
		if barrier.has_method("danger_rect") and area.intersects(barrier.danger_rect()):
			return true
	return false


func _ready() -> void:
	add_to_group(GROUP)
	for layer in get_parent().find_children("*", "TileMapLayer", true, false):
		if _has_hazards(layer):
			_layers.append(layer)
			_decorate_lasers(layer)
			_decorate_spikes(layer)
	set_physics_process(not _layers.is_empty())


func _physics_process(delta: float) -> void:
	_clock += delta
	_sync_laser_fx()
	_arc_in -= delta
	if _arc_in <= 0.0:
		_arc_in = ARC_INTERVAL
		_redraw_arcs()
	for body in _victims():
		if _clock < _next_hit.get(body.get_instance_id(), 0.0):
			continue
		var hit := _find_hazard(body)
		if hit.is_empty():
			continue
		_next_hit[body.get_instance_id()] = _clock + hit_interval
		_hurt(body, hit)


# --- Efectos visuales de los láseres -----------------------------------------

## Da a cada tile de láser su resplandor rojo, un chisporroteo a lo largo del
## rayo y chispas en los emisores de los extremos.
func _decorate_lasers(layer: TileMapLayer) -> void:
	for cell in layer.get_used_cells():
		if _static_kind(layer, cell) != Kind.LASER:
			continue
		var center := layer.to_global(layer.map_to_local(cell))
		var nodes: Array[Node2D] = []

		# Una sola luz para todo el rayo, colocada desde su celda superior
		if _static_kind(layer, cell + Vector2i.UP) != Kind.LASER:
			var cells := 1
			while _static_kind(layer, cell + Vector2i(0, cells)) == Kind.LASER:
				cells += 1
			var tile_height := float(layer.tile_set.tile_size.y)
			var light := GlowLight.create_beam(LASER_COLOR, cells * tile_height + 28.0, 64.0, 1.0)
			light.flicker = 0.2
			light.rotation = PI * 0.5
			light.position = Vector2(0.0, (cells - 1) * tile_height * 0.5)
			nodes.append(light)

		var shimmer := ParticleFX.emitter(ParticleFX.Kind.BEAM, LASER_COLOR)
		nodes.append(shimmer)

		# Extremos del rayo: la celda vecina de arriba/abajo ya no es láser
		for step in [Vector2i.UP, Vector2i.DOWN]:
			if _static_kind(layer, cell + step) == Kind.LASER:
				continue
			var sparks := ParticleFX.emitter(ParticleFX.Kind.SPARKS, LASER_COLOR)
			sparks.amount = 6
			sparks.direction = Vector2(0.0, -step.y) # hacia el interior del rayo
			sparks.position = Vector2(0.0, step.y * 6.0)
			nodes.append(sparks)

		for node in nodes:
			add_child(node)
			node.global_position = center + node.position
		_laser_fx.append({"layer": layer, "cell": cell, "nodes": nodes})


# --- Efectos visuales de las púas --------------------------------------------

## Electrifica cada tramo horizontal de púas: una luz ámbar, chispas en las
## puntas y un arco que salta de una a otra.
func _decorate_spikes(layer: TileMapLayer) -> void:
	var tile := float(layer.tile_set.tile_size.x)
	for cell in layer.get_used_cells():
		if _static_kind(layer, cell) != Kind.SPIKES:
			continue
		var tips := layer.to_global(layer.map_to_local(cell)) + Vector2(0.0, SPIKE_TIPS_Y)
		var sparks := ParticleFX.emitter(ParticleFX.Kind.SPARKS, SPIKE_COLOR)
		sparks.amount = 3
		sparks.direction = Vector2.UP
		add_child(sparks)
		sparks.global_position = tips

		# Luz y arco: uno por tramo, desde su celda de más a la izquierda
		if _static_kind(layer, cell + Vector2i.LEFT) == Kind.SPIKES:
			continue
		var cells := 1
		while _static_kind(layer, cell + Vector2i(cells, 0)) == Kind.SPIKES:
			cells += 1
		var light := GlowLight.create_beam(SPIKE_COLOR, cells * tile + 20.0, 40.0, 0.7)
		light.flicker = 0.35
		add_child(light)
		light.global_position = tips + Vector2((cells - 1) * tile * 0.5, 0.0)

		var arc := Line2D.new()
		arc.width = 1.0
		arc.default_color = Color(1.0, 0.85, 0.55)
		arc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		arc.z_index = 1
		add_child(arc)
		arc.global_position = tips - Vector2(tile * 0.5, 0.0)
		_spike_arcs.append({"line": arc, "length": cells * tile})


## Vuelve a trazar cada arco: un zigzag distinto cada vez, que no siempre
## recorre el tramo entero.
func _redraw_arcs() -> void:
	for entry in _spike_arcs:
		var line: Line2D = entry["line"]
		var length: float = entry["length"]
		var points := PackedVector2Array()
		# A ratos se apaga: la corriente va a chispazos, no es un tubo de neón
		if randf() < 0.75:
			var from := randf_range(0.0, length * 0.4)
			var to := randf_range(length * 0.6, length)
			var x := from
			while x < to:
				points.append(Vector2(roundf(x), roundf(randf_range(-3.0, 2.0))))
				x += randf_range(3.0, 6.0)
		line.points = points


## Apaga los efectos de un láser animado mientras su rayo está apagado.
func _sync_laser_fx() -> void:
	for entry in _laser_fx:
		var active := _kind_at(entry["layer"], entry["cell"]) == Kind.LASER
		for node: Node2D in entry["nodes"]:
			if node is CPUParticles2D:
				node.emitting = active
			else:
				node.visible = active


# --- Quién puede recibir daño ------------------------------------------------

func _victims() -> Array[CharacterBody2D]:
	var result: Array[CharacterBody2D] = []
	for node in get_tree().get_nodes_in_group("player"):
		if _is_vulnerable(node):
			result.append(node)
	# Enemigos (y, sobre todo, el huésped que controla el jugador)
	for node in get_tree().get_nodes_in_group(VisionNode.GROUP):
		var vision := node as VisionNode
		var body := vision.get_parent() as CharacterBody2D
		if body and (hurts_enemies or vision.is_possessed) and _is_vulnerable(body):
			result.append(body)
	return result


## ¿Puede recibir daño de una trampa ahora mismo? (para otras trampas del nivel)
static func can_hurt(node: Node) -> bool:
	var health := node.get_node_or_null("HealthComponent") as HealthComponent
	if not (node is CharacterBody2D) or health == null or health.is_dead:
		return false
	for child in node.get_children():
		if child is HurtboxComponent:
			return child.monitoring
	return true


func _is_vulnerable(node: Node) -> bool:
	var health := node.get_node_or_null("HealthComponent") as HealthComponent
	if not (node is CharacterBody2D) or health == null or health.is_dead:
		return false
	# El jugador es intocable durante el dash de posesión y mientras va dentro de un huésped
	for child in node.get_children():
		if child is HurtboxComponent:
			return child.monitoring
	return true


# --- Detección ---------------------------------------------------------------

## Busca una trampa que toque a [param body]. Devuelve {kind, position} o {}.
func _find_hazard(body: CharacterBody2D) -> Dictionary:
	# 2 px de holgura: los pinchos tienen colisión y el cuerpo se queda apoyado encima sin solaparse
	var body_area := body_rect(body).grow(2.0)
	var spike_immune := body.is_in_group(SPIKE_IMMUNE_GROUP)
	var is_virus := body.is_in_group("player")
	for layer in _layers:
		var from := layer.local_to_map(layer.to_local(body_area.position))
		var to := layer.local_to_map(layer.to_local(body_area.end))
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				var cell := Vector2i(x, y)
				var kind := _kind_at(layer, cell)
				if kind == Kind.NONE or (_is_spikes(kind) and spike_immune):
					continue
				if kind == Kind.DRY_SPIKES and is_virus:
					continue
				var center := layer.to_global(layer.map_to_local(cell))
				var area: Rect2 = SPIKES_AREA if _is_spikes(kind) else LASER_AREA
				if body_area.intersects(Rect2(center + area.position, area.size)):
					return {"kind": kind, "position": center}
	return {}


## ¿Hay algún tile de trampa dentro de [param area]? Cuenta la celda entera y
## los láseres aunque estén apagados: es para esquivarlos, no para dañar.
func _has_hazard_in(area: Rect2, ignore_spikes: bool = false) -> bool:
	for layer in _layers:
		var from := layer.local_to_map(layer.to_local(area.position))
		var to := layer.local_to_map(layer.to_local(area.end))
		for x in range(from.x, to.x + 1):
			for y in range(from.y, to.y + 1):
				var kind := _static_kind(layer, Vector2i(x, y))
				if kind != Kind.NONE and not (ignore_spikes and _is_spikes(kind)):
					return true
	return false


static func body_rect(body: CharacterBody2D) -> Rect2:
	for child in body.get_children():
		var collision := child as CollisionShape2D
		if collision == null or collision.shape == null:
			continue
		var size := Vector2.ZERO
		if collision.shape is RectangleShape2D:
			size = (collision.shape as RectangleShape2D).size
		elif collision.shape is CircleShape2D:
			# Los drones: sin esto contaban como una caja de 12 px y el grande
			# podía hundir medio cuerpo en una trampa sin que le hiciera nada
			size = Vector2.ONE * (collision.shape as CircleShape2D).radius * 2.0
		elif collision.shape is CapsuleShape2D:
			var capsule := collision.shape as CapsuleShape2D
			size = Vector2(capsule.radius * 2.0, capsule.height)
		if size != Vector2.ZERO:
			size *= collision.global_scale.abs()
			return Rect2(collision.global_position - size * 0.5, size)
	return Rect2(body.global_position - Vector2(6.0, 6.0), Vector2(12.0, 12.0))


func _has_hazards(layer: TileMapLayer) -> bool:
	for cell in layer.get_used_cells():
		if _static_kind(layer, cell) != Kind.NONE:
			return true
	return false


## Tipo de trampa de la celda ahora mismo (un láser animado apagado no cuenta).
func _kind_at(layer: TileMapLayer, cell: Vector2i) -> Kind:
	var kind := _static_kind(layer, cell)
	if kind != Kind.LASER:
		return kind
	# Columnas del atlas: 12 = emisores sin rayo, 13-15 = rayo cada vez más grueso
	var column := layer.get_cell_atlas_coords(cell).x + _animation_frame(layer, cell)
	return Kind.LASER if column >= 13 else Kind.NONE


static func _is_spikes(kind: Kind) -> bool:
	return kind == Kind.SPIKES or kind == Kind.DRY_SPIKES


## Tipo de trampa según el tile pintado, sin tener en cuenta la animación.
func _static_kind(layer: TileMapLayer, cell: Vector2i) -> Kind:
	if layer.tile_set == null:
		return Kind.NONE
	var source_id := layer.get_cell_source_id(cell)
	if source_id == -1:
		return Kind.NONE
	var source := layer.tile_set.get_source(source_id) as TileSetAtlasSource
	if source == null or source.texture == null or source.texture.resource_path.get_file() != HAZARD_TEXTURE:
		return Kind.NONE
	var coords := layer.get_cell_atlas_coords(cell)
	if coords.y == 3 and coords.x >= 12:
		return Kind.DRY_SPIKES if String(layer.name).begins_with(DRY_LAYER) else Kind.SPIKES
	if coords.x >= 12 and coords.x <= 15 and coords.y >= 5 and coords.y <= 7:
		return Kind.LASER
	return Kind.NONE


## Fotograma actual de un tile animado (0 si no lo está). Aproxima el reloj con
## el que el motor anima los tiles, que arranca con el juego.
func _animation_frame(layer: TileMapLayer, cell: Vector2i) -> int:
	var source := layer.tile_set.get_source(layer.get_cell_source_id(cell)) as TileSetAtlasSource
	var coords := layer.get_cell_atlas_coords(cell)
	var frames := source.get_tile_animation_frames_count(coords)
	if frames <= 1:
		return 0
	var total := source.get_tile_animation_total_duration(coords)
	var time := fmod(Time.get_ticks_msec() / 1000.0 * source.get_tile_animation_speed(coords), total)
	for frame in frames:
		time -= source.get_tile_animation_frame_duration(coords, frame)
		if time < 0.0:
			return frame
	return frames - 1


# --- Daño --------------------------------------------------------------------

func _hurt(body: CharacterBody2D, hit: Dictionary) -> void:
	var kind: Kind = hit["kind"]
	var hazard_position: Vector2 = hit["position"]
	var health := body.get_node("HealthComponent") as HealthComponent
	health.take_damage(spikes_damage if _is_spikes(kind) else laser_damage)

	# Aparta al cuerpo: los pinchos lo lanzan hacia arriba, el láser hacia el lado por el que venía
	if _is_spikes(kind):
		# Hacia arriba y hacia el lado por el que venía, para no volver a caer encima
		var side := signf(body.global_position.x - hazard_position.x)
		Knockback.apply(body, Vector2(side * knockback * 0.5, -knockback))
	else:
		Knockback.apply(body, Knockback.away_from(body, hazard_position, knockback))

	var color := SPIKE_COLOR if kind == Kind.SPIKES else (DRY_COLOR if kind == Kind.DRY_SPIKES else LASER_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.HIT, body.global_position, Vector2.UP, color)
	if kind == Kind.SPIKES:
		# Descarga: destello y chasquido eléctrico
		GlowLight.flash(self, body.global_position, SPIKE_COLOR, 60.0, 0.2)
		Sfx.play(self, Sfx.Id.ZAP, body.global_position)
	AlertDirector.shake_camera(self, 3.0)
