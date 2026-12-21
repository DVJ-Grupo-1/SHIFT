class_name UISprites
extends RefCounted
## Recortes de la hoja de sprites de interfaz ([constant SHEET]): barras, marcos
## y botones en pixel art. La usan UITheme, SpriteBar y AbilityIcon.
##
## Si la hoja se mueve de sitio basta con cambiar [constant SHEET]; si falta,
## todo vuelve solo al estilo plano de antes.

const SHEET := "res://art/ui/bars.png"

# --- Barras hexagonales: marco, fondo vacío y rellenos (34x5, dentro de un marco de 42x11)
const BAR_FRAME := Rect2(579, 83, 42, 11)
const BAR_EMPTY := Rect2(871, 70, 34, 5)
const BAR_FILLS := {
	"red": Rect2(631, 70, 34, 5),
	"yellow": Rect2(631, 86, 34, 5),
	"blue": Rect2(631, 102, 34, 5),
	"green": Rect2(631, 118, 34, 5),
}
## Color dominante de cada relleno, para elegir el más parecido al pedido.
const BAR_COLORS := {
	"red": Color8(217, 15, 30),
	"yellow": Color8(255, 200, 37),
	"blue": Color8(0, 152, 220),
	"green": Color8(33, 170, 65),
}
## Píxeles de cada extremo que no se estiran al alargar una barra o su marco.
const BAR_CAP := 4.0
const BAR_FRAME_CAP := 8.0

# --- Barras inclinadas con degradado (art/ui/pixel_ui_pack/06.png): 42x7, con su
# propio contorno. Columna 0 = llena, columna 4 = vacía; una fila por color.
const SLANT_SHEET := "res://art/ui/pixel_ui_pack/06.png"
const SLANT_SIZE := Vector2(42, 7)
const SLANT_FIRST := Vector2(3, 21)
const SLANT_STEP := Vector2(48, 16)
const SLANT_EMPTY_COLUMN := 4
## Píxeles de cada extremo (la punta inclinada) que no se estiran.
const SLANT_CAP := 9.0
## Color dominante de cada fila, para elegir la más parecida al pedido.
const SLANT_COLORS: Array[Color] = [
	Color8(12, 241, 255),   # cian
	Color8(90, 197, 79),    # verde
	Color8(146, 161, 185),  # gris
	Color8(244, 100, 80),   # rojo anaranjado
	Color8(212, 110, 179),  # rosa
]

# --- Marco cuadrado cian animado (4 fotogramas de 24x24)
const FRAME_SIZE := Vector2(24, 24)
const FRAME_FIRST := Vector2(324, 100)
const FRAME_STEP := 32.0
const FRAME_COUNT := 4

# --- Botón: píldora maciza de 32x12 que se estira por el centro
const PILL := Rect2(16, 18, 32, 12)
const PILL_CAP := Vector2(6.0, 6.0)

# --- Controles de ajustes
## Carril del interruptor (16x8): azul encendido, gris apagado.
const SWITCH_ON := Rect2(48, 20, 16, 8)
const SWITCH_OFF := Rect2(112, 20, 16, 8)
const SWITCH_CAP := 4.0
## Pomo redondo (10x10) de deslizadores e interruptores.
const KNOB := Rect2(51, 51, 10, 10)
const KNOB_OFF := Rect2(115, 51, 10, 10)
const ARROW_LEFT := Rect2(23, 1, 9, 12)
const ARROW_RIGHT := Rect2(32, 1, 10, 12)

# --- Panel: marco cian de 1 px (32x32) sobre fondo oscuro
const PANEL_FRAME := Rect2(320, 128, 32, 32)
const PANEL_FILL := Color(0.035, 0.045, 0.09, 0.96)

static var _sheet: Texture2D
static var _missing: bool = false


## La hoja, o null si no está en el proyecto.
static func sheet() -> Texture2D:
	if _sheet == null and not _missing:
		if ResourceLoader.exists(SHEET):
			_sheet = load(SHEET) as Texture2D
		_missing = _sheet == null
	return _sheet


static func available() -> bool:
	return sheet() != null


static var _slant_sheet: Texture2D
static var _slant_missing: bool = false


## La hoja de barras inclinadas, o null si no está en el proyecto.
static func slant_sheet() -> Texture2D:
	if _slant_sheet == null and not _slant_missing:
		if ResourceLoader.exists(SLANT_SHEET):
			_slant_sheet = load(SLANT_SHEET) as Texture2D
		_slant_missing = _slant_sheet == null
	return _slant_sheet


## Recorte de la barra inclinada del color más parecido a [param color]:
## llena o, con [param empty], solo su contorno.
static func slant_bar(color: Color, empty: bool = false) -> Rect2:
	var best := 0
	var best_distance := INF
	for row in SLANT_COLORS.size():
		var other := SLANT_COLORS[row]
		var distance := Vector3(color.r - other.r, color.g - other.g, color.b - other.b).length_squared()
		if distance < best_distance:
			best_distance = distance
			best = row
	var column := SLANT_EMPTY_COLUMN if empty else 0
	return Rect2(SLANT_FIRST + Vector2(column, best) * SLANT_STEP, SLANT_SIZE)


## Relleno de barra cuyo color se parece más a [param color].
static func bar_fill(color: Color) -> Rect2:
	var best := "blue"
	var best_distance := INF
	for key: String in BAR_COLORS:
		var other: Color = BAR_COLORS[key]
		var distance := Vector3(color.r - other.r, color.g - other.g, color.b - other.b).length_squared()
		if distance < best_distance:
			best_distance = distance
			best = key
	return BAR_FILLS[best]


## Fotograma [param index] del marco cuadrado animado.
static func frame(index: int) -> Rect2:
	return Rect2(FRAME_FIRST + Vector2(FRAME_STEP * float(posmod(index, FRAME_COUNT)), 0.0), FRAME_SIZE)


## Caja de tema hecha con un recorte de la hoja, ampliado [param scale] veces
## sin suavizar. [param cap] son los píxeles de borde que no se estiran.
## Con [param fill] el hueco transparente del recorte se rellena de ese color
## (para marcos huecos usados como panel).
static func style(region: Rect2, cap: Vector2, scale: float, padding: Vector2, fill: Color = Color(0, 0, 0, 0)) -> StyleBoxTexture:
	if not available():
		return null
	var image := sheet().get_image().get_region(Rect2i(region))
	image.convert(Image.FORMAT_RGBA8)
	if fill.a > 0.0:
		var backed := Image.create(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8)
		backed.fill(fill)
		backed.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
		image = backed
	image.resize(int(region.size.x * scale), int(region.size.y * scale), Image.INTERPOLATE_NEAREST)
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(image)
	box.texture_margin_left = cap.x * scale
	box.texture_margin_right = cap.x * scale
	box.texture_margin_top = cap.y * scale
	box.texture_margin_bottom = cap.y * scale
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box


## Dibuja [param region] en [param at] (píxeles de pantalla) alargada hasta
## [param width] píxeles del sprite, estirando solo el centro.
static func draw_sliced(canvas: CanvasItem, region: Rect2, at: Vector2, width: float, cap: float, scale: float, color: Color = Color.WHITE) -> void:
	var texture := sheet()
	if texture == null:
		return
	var middle_source := region.size.x - cap * 2.0
	var middle := width - cap * 2.0
	for part: Array in [[0.0, cap, 0.0, cap], [cap, middle, cap, middle_source], [cap + middle, cap, cap + middle_source, cap]]:
		var source := Rect2(region.position.x + part[2], region.position.y, part[3], region.size.y)
		var target := Rect2(at + Vector2(part[0], 0.0) * scale, Vector2(part[1], region.size.y) * scale)
		canvas.draw_texture_rect_region(texture, target, source, color)


## Dibuja [param region] tal cual en [param at] (píxeles de pantalla).
static func draw_sprite(canvas: CanvasItem, region: Rect2, at: Vector2, scale: float, color: Color = Color.WHITE) -> void:
	var texture := sheet()
	if texture:
		canvas.draw_texture_rect_region(texture, Rect2(at, region.size * scale), region, color)
