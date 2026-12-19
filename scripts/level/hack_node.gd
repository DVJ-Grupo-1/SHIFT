class_name HackNode
extends Area2D
## Nodo de la red de la zona. El jugador lo activa con el salto de posesión;
## cuando todos están activos se abre el sello de la salida.

signal hacked

const GROUP := &"hack_nodes"
const ATLAS := preload("res://art/tilesets/objects/animetedobjects.png")
## Primer fotograma de la pantalla mural; los demás van a su derecha.
const FRAME_REGION := Rect2(256.0, 192.0, 32.0, 32.0)
const FRAME_COUNT := 4
const ACTIVE_COLOR := Color(0.45, 0.95, 1.0)
const IDLE_COLOR := Color(1.0, 0.35, 0.3)

var is_active: bool = false

var _sprite: AnimatedSprite2D
var _light: GlowLight


## Nodos que hay en la escena de [param context].
static func total(context: Node) -> int:
	return context.get_tree().get_nodes_in_group(GROUP).size() if context.is_inside_tree() else 0


static func active_count(context: Node) -> int:
	if not context.is_inside_tree():
		return 0
	var count := 0
	for node in context.get_tree().get_nodes_in_group(GROUP):
		if (node as HackNode).is_active:
			count += 1
	return count


func _ready() -> void:
	add_to_group(GROUP)
	z_index = -1
	collision_layer = 1
	collision_mask = 0

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(22.0, 18.0)
	shape.shape = rect
	add_child(shape)

	var frames := SpriteFrames.new()
	frames.add_animation(&"on")
	frames.set_animation_speed(&"on", 6.0)
	for i in FRAME_COUNT:
		var frame := AtlasTexture.new()
		frame.atlas = ATLAS
		frame.region = Rect2(FRAME_REGION.position + Vector2(FRAME_REGION.size.x * i, 0.0), FRAME_REGION.size)
		frames.add_frame(&"on", frame)
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.animation = &"on"
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.modulate = Color(0.6, 0.45, 0.45)
	add_child(_sprite)

	_light = GlowLight.create(IDLE_COLOR, 30.0, 0.5)
	add_child(_light)


## El jugador intenta entrar con el salto de posesión. Devuelve true si lo acaba de activar.
func try_hack() -> bool:
	if is_active:
		return false
	activate()
	return true


## Activa el nodo. Con [param silent], sin efectos (al restaurar una partida guardada).
func activate(silent: bool = false) -> void:
	if is_active:
		return
	is_active = true
	_sprite.modulate = Color.WHITE
	_sprite.play("on")
	_light.color = ACTIVE_COLOR
	_light.energy = 1.0
	_light.radius = 60.0
	if silent:
		return
	ParticleFX.burst(self, ParticleFX.Kind.POSSESS, global_position, Vector2.ZERO, ACTIVE_COLOR)
	Sfx.play(self, Sfx.Id.ACTIVATE, global_position)
	ParticleFX.burst(self, ParticleFX.Kind.EJECT, global_position, Vector2.ZERO, ACTIVE_COLOR)
	GlowLight.flash(self, global_position, ACTIVE_COLOR, 120.0, 0.45)
	PixelNumber.pop(self, global_position + Vector2(0.0, -14.0), "%d" % active_count(self), ACTIVE_COLOR)
	hacked.emit()
