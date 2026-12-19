class_name FoamExplosion
extends AnimatedSprite2D
## Explosión de burbuja de espuma (art/vfx/foam_bubble_explosion.png, 10
## fotogramas de 64x64): un destello que se hincha, revienta en trozos y se
## deshace en chispas. Se usa al destruirse una torreta.
##
## Se crea con [method spawn], cuelga de la escena (no del cuerpo que explota)
## y se borra sola al terminar.

const SHEET := "res://art/vfx/foam_bubble_explosion.png"
const FRAME := 64
const FRAMES := 10
const FPS := 18.0
## Fotograma en el que la burbuja ya tapa del todo lo que hay debajo.
const COVER_FRAME := 3

static var _frames: SpriteFrames


## Lanza la explosión en [param at]. [param covered] es lo que desaparece
## cuando la burbuja lo tapa (el cuerpo que explota), si se quiere.
static func spawn(context: Node, at: Vector2, tint: Color = Color.WHITE, size: float = 1.0, covered: CanvasItem = null) -> FoamExplosion:
	if not is_instance_valid(context) or not context.is_inside_tree() or not ResourceLoader.exists(SHEET):
		return null
	var scene := context.get_tree().current_scene
	if scene == null:
		return null
	var boom := FoamExplosion.new()
	boom.sprite_frames = _get_frames()
	boom.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	boom.z_index = 20
	boom.scale = Vector2.ONE * size
	# El dibujo es blanco con borde cian: el tinte lo lleva al color del bando
	boom.modulate = Color.WHITE.lerp(tint, 0.55)
	var unlit := CanvasItemMaterial.new()
	unlit.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	boom.material = unlit
	boom._covered = covered
	scene.add_child(boom)
	boom.global_position = at
	boom.play(&"default")
	return boom


static func _get_frames() -> SpriteFrames:
	if _frames:
		return _frames
	var sheet := load(SHEET) as Texture2D
	_frames = SpriteFrames.new()
	_frames.set_animation_speed(&"default", FPS)
	_frames.set_animation_loop(&"default", false)
	for i in FRAMES:
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		frame.region = Rect2(i * FRAME, 0, FRAME, FRAME)
		_frames.add_frame(&"default", frame)
	return _frames


var _covered: CanvasItem


func _ready() -> void:
	animation_finished.connect(queue_free)
	frame_changed.connect(_on_frame_changed)


func _on_frame_changed() -> void:
	if frame >= COVER_FRAME and is_instance_valid(_covered):
		_covered.visible = false
		_covered = null
