class_name AutoDoor
extends StaticBody2D
## Puerta automática (art/tilesets/objects/animetedobjects.png), de 2x4 tiles. Su origen
## es el centro. Se abre sola cuando se acerca alguien (tú o un robot) y se
## cierra al quedarse sola. Cerrada es un muro: tapa la visión, los disparos y
## el láser, así que sirve para cortar una persecución.

const SHEET := preload("res://art/tilesets/objects/animetedobjects.png")
const FRAME_SIZE := Vector2(32, 64)
const FRAMES_ORIGIN := Vector2(0, 32)
## Fotogramas de cerrada a abierta.
const OPENING: Array[int] = [0, 2, 3, 4]
const OPEN_COLOR := Color(0.4, 1.0, 0.5)
const CLOSED_COLOR := Color(1.0, 0.3, 0.25)

## Distancia horizontal a la que detecta a alguien y se abre.
@export var open_distance: float = 36.0
## Segundos que espera sin nadie cerca antes de cerrarse.
@export var close_delay: float = 0.5
## Segundos entre fotogramas al abrir o cerrar.
@export var frame_time: float = 0.06

## 0 = cerrada, OPENING.size() - 1 = abierta del todo.
var _step: int = 0
var _frame_timer: float = 0.0
var _alone_time: float = 0.0
var _atlas: AtlasTexture
var _shape: CollisionShape2D
var _lamp: Polygon2D
var _light: GlowLight


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_atlas = AtlasTexture.new()
	_atlas.atlas = SHEET
	var sprite := Sprite2D.new()
	sprite.texture = _atlas
	add_child(sprite)

	_shape = CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14.0, FRAME_SIZE.y)
	_shape.shape = rect
	add_child(_shape)

	# Piloto encima del marco: rojo cerrada, verde abierta
	_lamp = Polygon2D.new()
	_lamp.polygon = PackedVector2Array([Vector2(-3, -1.5), Vector2(3, -1.5), Vector2(3, 1.5), Vector2(-3, 1.5)])
	_lamp.position = Vector2(0.0, -FRAME_SIZE.y * 0.5 - 3.0)
	add_child(_lamp)
	_light = GlowLight.create(CLOSED_COLOR, 22.0, 0.6)
	_light.position = _lamp.position
	add_child(_light)
	_apply()


func is_open() -> bool:
	return _step == OPENING.size() - 1


func _physics_process(delta: float) -> void:
	var wanted := _someone_near()
	if wanted:
		_alone_time = 0.0
	else:
		_alone_time += delta
	var target := OPENING.size() - 1 if (wanted or _alone_time < close_delay) else 0
	if target == _step:
		return
	_frame_timer -= delta
	if _frame_timer > 0.0:
		return
	_frame_timer = frame_time
	var was_closed := _step == 0
	_step += signi(target - _step)
	_apply()
	if was_closed or _step == 0:
		ParticleFX.burst(self, ParticleFX.Kind.DUST, global_position + Vector2(0.0, FRAME_SIZE.y * 0.5))
		Sfx.play(self, Sfx.Id.DOOR, global_position, 1.0 if was_closed else 0.8)


func _apply() -> void:
	_atlas.region = Rect2(FRAMES_ORIGIN + Vector2(OPENING[_step] * FRAME_SIZE.x, 0.0), FRAME_SIZE)
	# Deja pasar en cuanto las hojas se han separado lo suficiente
	_shape.set_deferred("disabled", _step >= 2)
	var color := OPEN_COLOR if _step >= 2 else CLOSED_COLOR
	_lamp.color = color
	_light.color = color


func _someone_near() -> bool:
	var tree := get_tree()
	for node in tree.get_nodes_in_group("player"):
		if _is_near(node as Node2D):
			return true
	for node in tree.get_nodes_in_group(VisionNode.GROUP):
		var body := node.get_parent() as Node2D
		var health := body.get_node_or_null("HealthComponent") as HealthComponent if body else null
		if health and not health.is_dead and _is_near(body):
			return true
	return false


func _is_near(body: Node2D) -> bool:
	if body == null or not body.visible:
		return false
	var offset := body.global_position - global_position
	return absf(offset.x) <= open_distance and absf(offset.y) <= FRAME_SIZE.y * 0.5 + 8.0
