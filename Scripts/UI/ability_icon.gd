class_name AbilityIcon
extends Control
## Icono de habilidad del HUD: un cuadrado con la silueta del personaje en pleno
## salto de posesión. Mientras la habilidad se recarga, el cuadrado se va
## llenando de abajo arriba; lleno y brillante, está lista.

enum Mode {
	READY,    ## disponible
	ACTIVE,   ## apuntando o en pleno salto
	COOLDOWN, ## recargándose: [member fill] indica cuánto lleva
	LOCKED,   ## anulada (el jugador cae tras ser expulsado de un huésped)
}

const SIZE := Vector2(44.0, 44.0)
## Inclinación de la silueta y sus estelas: lo que la hace leerse como un salto.
const TILT := 0.42
const TRAIL_STEP := Vector2(-5.0, 3.0)

var mode: Mode = Mode.READY
## Recarga de 0 a 1 (solo se dibuja parcial en COOLDOWN).
var fill: float = 1.0

var _silhouette: ImageTexture


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true


func set_state(new_mode: Mode, new_fill: float) -> void:
	if new_mode == mode and is_equal_approx(new_fill, fill):
		return
	mode = new_mode
	fill = new_fill
	queue_redraw()


func has_silhouette() -> bool:
	return _silhouette != null


## Toma la silueta de un fotograma del sprite del personaje: todo lo que no es
## transparente pasa a blanco liso, para poder teñirlo.
func set_source(texture: Texture2D) -> void:
	var image := texture.get_image() if texture else null
	if image == null or image.is_empty():
		return
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return
	image = image.get_region(used)
	for y in image.get_height():
		for x in image.get_width():
			var solid := image.get_pixel(x, y).a > 0.15
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0 if solid else 0.0))
	_silhouette = ImageTexture.create_from_image(image)
	queue_redraw()


func _draw() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var accent := UITheme.ACCENT
	var border := accent
	var figure := Color.WHITE
	var level := 1.0
	var fill_color := Color(accent, 0.45)
	match mode:
		Mode.ACTIVE:
			fill_color = Color(accent, 0.95)
			border = Color.WHITE
			figure = Color(0.02, 0.08, 0.12)
		Mode.COOLDOWN:
			level = clampf(fill, 0.0, 1.0)
			fill_color = Color(accent, 0.3)
			border = Color(accent, 0.4)
			figure = UITheme.TEXT_DIM
		Mode.LOCKED:
			level = 0.0
			border = UITheme.DANGER
			figure = Color(UITheme.DANGER, 0.8)

	draw_rect(area, Color(0.0, 0.0, 0.02, 0.75))
	if level > 0.0:
		var height := roundf(size.y * level)
		draw_rect(Rect2(0.0, size.y - height, size.x, height), fill_color)
		if mode == Mode.COOLDOWN:
			# Línea de nivel: se ve subir aunque el relleno sea tenue
			draw_rect(Rect2(0.0, size.y - height, size.x, 1.0), Color(accent, 0.9))

	_draw_figure(figure)
	draw_set_transform(Vector2.ZERO)
	draw_rect(area.grow(-1.0), border, false, 2.0)


## La silueta inclinada hacia delante, con dos estelas detrás.
func _draw_figure(color: Color) -> void:
	var center := size * 0.5 + Vector2(3.0, -1.0)
	if _silhouette == null:
		# Sin sprite del que sacarla: una punta de flecha hace de salto
		draw_set_transform(center, TILT)
		draw_colored_polygon(PackedVector2Array([Vector2(0.0, -12.0), Vector2(9.0, 8.0), Vector2(0.0, 3.0), Vector2(-9.0, 8.0)]), color)
		return
	var source := _silhouette.get_size()
	# Que quepa entera con sus estelas; si sobra sitio, a escala entera para no deformar píxeles
	var scale_factor := minf((size.x - 18.0) / source.x, (size.y - 14.0) / source.y)
	if scale_factor >= 1.0:
		scale_factor = floorf(scale_factor)
	var drawn := source * scale_factor
	for i in [2, 1, 0]:
		draw_set_transform(center + TRAIL_STEP * float(i), TILT)
		var alpha: float = [1.0, 0.4, 0.18][i]
		draw_texture_rect(_silhouette, Rect2(-drawn * 0.5, drawn), false, Color(color, color.a * alpha))
