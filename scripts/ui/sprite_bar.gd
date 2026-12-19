class_name SpriteBar
extends Range
## Barra del HUD dibujada con los sprites de [UISprites]: fondo vacío, relleno
## del color pedido y, si se quiere, marco. Se usa como un ProgressBar
## ([member value] de 0 a [member max_value]).
##
## El sprite mide 34 px; para barras más largas se estira solo el centro, así
## los extremos en punta conservan su forma.

## Ampliación del pixel art (3 = el zoom del juego).
var pixel_scale: float = 3.0:
	set(v):
		pixel_scale = v
		_resize()
## Largo de la barra en píxeles del sprite (sin contar el marco).
var length: float = 34.0:
	set(v):
		length = maxf(v, UISprites.BAR_CAP * 2.0 + 1.0)
		_resize()
var framed: bool = true:
	set(v):
		framed = v
		_resize()
## Estilo de barra inclinada con degradado (las del HUD) en vez de la hexagonal.
## Trae su propio contorno, así que no usa marco.
var slanted: bool = false:
	set(v):
		slanted = v
		_resize()
## Color del relleno: se usa el sprite que más se le parece. Blanco = destello.
var tint: Color = UITheme.ACCENT:
	set(v):
		if tint != v:
			tint = v
			queue_redraw()


func _init() -> void:
	max_value = 100.0
	value = 100.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	value_changed.connect(func(_v: float) -> void: queue_redraw())
	_resize()


func _use_slant() -> bool:
	return slanted and UISprites.slant_sheet() != null


func _resize() -> void:
	if _use_slant():
		custom_minimum_size = Vector2(maxf(length, UISprites.SLANT_CAP * 2.0 + 1.0), UISprites.SLANT_SIZE.y) * pixel_scale
		queue_redraw()
		return
	var margin := _margin()
	custom_minimum_size = (Vector2(length, UISprites.BAR_EMPTY.size.y) + margin * 2.0) * pixel_scale
	queue_redraw()


## Hueco que deja el marco alrededor de la barra, en píxeles del sprite.
func _margin() -> Vector2:
	if not framed:
		return Vector2.ZERO
	return (UISprites.BAR_FRAME.size - UISprites.BAR_EMPTY.size) * 0.5


func _draw() -> void:
	var ratio := clampf(inverse_lerp(min_value, max_value, value), 0.0, 1.0) if max_value > min_value else 0.0
	if _use_slant():
		_draw_slanted(ratio)
		return
	var margin := _margin()
	var sheet := UISprites.sheet()
	if sheet == null:
		# Sin la hoja: barra plana, como antes
		var area := Rect2(margin * pixel_scale, Vector2(length, UISprites.BAR_EMPTY.size.y) * pixel_scale)
		draw_rect(area, Color(0.0, 0.0, 0.0, 0.65))
		draw_rect(Rect2(area.position, Vector2(area.size.x * ratio, area.size.y)), tint)
		return
	if framed:
		_draw_sliced(sheet, UISprites.BAR_FRAME, Vector2.ZERO, length + margin.x * 2.0, UISprites.BAR_FRAME_CAP, INF, Color.WHITE)
	_draw_sliced(sheet, UISprites.BAR_EMPTY, margin, length, UISprites.BAR_CAP, INF, Color.WHITE)
	if ratio > 0.0:
		var flash := tint.r > 0.9 and tint.g > 0.9 and tint.b > 0.9
		var fill := UISprites.bar_fill(UITheme.ACCENT if flash else tint)
		_draw_sliced(sheet, fill, margin, length, UISprites.BAR_CAP, roundf(length * ratio), Color(3.0, 3.0, 3.0) if flash else Color.WHITE)


## Barra inclinada: el contorno vacío del color y, encima, la llena cortada al valor.
func _draw_slanted(ratio: float) -> void:
	var sheet := UISprites.slant_sheet()
	var width := maxf(length, UISprites.SLANT_CAP * 2.0 + 1.0)
	var flash := tint.r > 0.9 and tint.g > 0.9 and tint.b > 0.9
	var color := UITheme.ACCENT if flash else tint
	var glow := Color(2.2, 2.2, 2.2) if flash else Color.WHITE
	_draw_sliced(sheet, UISprites.slant_bar(color, true), Vector2.ZERO, width, UISprites.SLANT_CAP, INF, glow)
	if ratio > 0.0:
		# Del contorno hacia dentro: que un valor mínimo ya enseñe algo de color
		var shown := maxf(roundf(width * ratio), 3.0)
		_draw_sliced(sheet, UISprites.slant_bar(color), Vector2.ZERO, width, UISprites.SLANT_CAP, shown, glow)


## Dibuja [param region] en [param at] alargada hasta [param width] (píxeles
## del sprite) estirando solo el centro, y cortada a los primeros [param clip].
func _draw_sliced(sheet: Texture2D, region: Rect2, at: Vector2, width: float, cap: float, clip: float, color: Color) -> void:
	var middle_source := region.size.x - cap * 2.0
	var middle := width - cap * 2.0
	# [inicio en destino, ancho en destino, inicio en origen, ancho en origen]
	var parts := [
		[0.0, cap, 0.0, cap],
		[cap, middle, cap, middle_source],
		[cap + middle, cap, cap + middle_source, cap],
	]
	for part: Array in parts:
		var visible_width := minf(part[1], clip - part[0])
		if visible_width <= 0.0:
			continue
		var shown: float = visible_width / part[1]
		var source := Rect2(region.position.x + part[2], region.position.y, part[3] * shown, region.size.y)
		var target := Rect2((at + Vector2(part[0], 0.0)) * pixel_scale, Vector2(visible_width, region.size.y) * pixel_scale)
		draw_texture_rect_region(sheet, target, source, color)
