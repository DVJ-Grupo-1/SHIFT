class_name PixelNumber
extends Node2D
## Número dibujado píxel a píxel (fuente de 3x5) para rótulos dentro del nivel.
## Una fuente normal a tamaño pequeño se ve borrosa al ampliarla la cámara;
## esto se dibuja en la misma rejilla de píxeles que los sprites.

## Cada glifo son 5 filas de 3 bits (el bit alto es la columna izquierda).
const GLYPHS := {
	"0": [7, 5, 5, 5, 7],
	"1": [2, 6, 2, 2, 7],
	"2": [7, 1, 7, 4, 7],
	"3": [7, 1, 7, 1, 7],
	"4": [5, 5, 7, 1, 1],
	"5": [7, 4, 7, 1, 7],
	"6": [7, 4, 7, 5, 7],
	"7": [7, 1, 1, 2, 2],
	"8": [7, 5, 7, 5, 7],
	"9": [7, 5, 7, 1, 7],
	"+": [0, 2, 7, 2, 0],
}
const GLYPH_SIZE := Vector2i(3, 5)

## Número flotante que sube y se desvanece en [param pos] (p. ej. "+20" al curarse).
static func pop(context: Node, pos: Vector2, label: String, tint: Color) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var tree := context.get_tree()
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	var number := PixelNumber.new()
	number.text = label
	number.color = tint
	number.z_index = ParticleFX.Z_INDEX + 2
	host.add_child(number)
	number.global_position = pos
	var tween := number.create_tween()
	tween.tween_property(number, "position:y", number.position.y - 16.0, 0.8).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(number, "modulate:a", 0.0, 0.8).set_ease(Tween.EASE_IN)
	tween.tween_callback(number.queue_free)


## Texto a mostrar (dígitos y "+"; el resto de caracteres se ignoran).
var text: String = "":
	set(value):
		if text != value:
			text = value
			queue_redraw()
var color: Color = Color.WHITE:
	set(value):
		color = value
		queue_redraw()
var outline_color: Color = Color(0.0, 0.0, 0.0, 0.85)
## Tamaño en píxeles del mundo de cada punto del glifo.
var pixel_size: float = 1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Sin iluminación: se tiene que leer aunque el nivel esté a oscuras
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func _draw() -> void:
	var digits := ""
	for character in text:
		if GLYPHS.has(character):
			digits += character
	if digits.is_empty():
		return

	var advance := (GLYPH_SIZE.x + 1) * pixel_size
	var width := digits.length() * advance - pixel_size
	var origin := Vector2(-width * 0.5, -GLYPH_SIZE.y * pixel_size).round()

	# Dos pasadas: primero el borde oscuro de todos los puntos, luego los puntos
	for pass_index in 2:
		for i in digits.length():
			var rows: Array = GLYPHS[digits[i]]
			for y in GLYPH_SIZE.y:
				for x in GLYPH_SIZE.x:
					if not (rows[y] & (1 << (GLYPH_SIZE.x - 1 - x))):
						continue
					var point := origin + Vector2(i * advance + x * pixel_size, y * pixel_size)
					if pass_index == 0:
						draw_rect(Rect2(point - Vector2.ONE * pixel_size, Vector2.ONE * pixel_size * 3.0), outline_color)
					else:
						draw_rect(Rect2(point, Vector2.ONE * pixel_size), color)
