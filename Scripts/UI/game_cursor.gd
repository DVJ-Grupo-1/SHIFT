class_name GameCursor
extends Node
## Cursor del ratón en pixel art, animado, sacado de la hoja de cursores:
## - una diana cian mientras se juega (hay un prota y el juego no está en pausa),
## - una mano cuando está sobre un botón o un control de ajustes,
## - un puntero cian, a juego con la diana, en el resto de menús (dibujado
##   aquí: la flecha marrón de la hoja no pegaba con el juego).
##
## Es el cursor del sistema con otra imagen (sin retardo): se cambia la imagen
## solo cuando toca otro fotograma. Lo crea SfxHub al arrancar el juego.

enum Kind { ARROW, HAND, CROSSHAIR }

const NODE_NAME := "GameCursor"
const SHEET_PATH := "res://Art/Controllers and Keyboard/Controllers and Keyboard/cursors.png"
## Tamaño de cada cursor en la hoja y cuánto se amplía en pantalla.
const CELL := 16
const SCALE := 3

## Celdas (columna, fila) de la hoja y punto activo dentro de la celda.
## Puntero: no sale de la hoja, se pinta con [constant ARROW_SHAPE]. Sus dos
## fotogramas (normal y destello) usan celdas ficticias fuera de la hoja.
const ARROW_CELLS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(-1, 1)]
const ARROW_SPOT := Vector2i(1, 1)
## «#» borde oscuro, «o» relleno cian, «+» brillo.
const ARROW_SHAPE: PackedStringArray = [
	"##",
	"#+#",
	"#+o#",
	"#+oo#",
	"#+ooo#",
	"#+oooo#",
	"#+ooooo#",
	"#+oooooo#",
	"#+ooooooo#",
	"#+oooo#####",
	"#+o#oo#",
	"#+# #oo#",
	"##  #oo#",
	"     #oo#",
	"     #oo#",
	"      ##",
]
const ARROW_EDGE := Color8(20, 24, 46)
const ARROW_FILL := Color8(44, 232, 245)
const ARROW_LIGHT := Color8(214, 250, 255)
## Mano: dedo estirado y dedo encogido (el «toque»).
const HAND_CELLS: Array[Vector2i] = [Vector2i(2, 1), Vector2i(3, 1)]
const HAND_SPOT := Vector2i(6, 2)
## Diana cian: abierta y cerrada; con punto central mientras se apunta o se pulsa.
const CROSS_CELLS: Array[Vector2i] = [Vector2i(0, 6), Vector2i(1, 6)]
const CROSS_LOCKED: Array[Vector2i] = [Vector2i(2, 6), Vector2i(3, 6)]
const CROSS_SPOT := Vector2i(7, 8)

## Segundos de cada fotograma: [abierto, cerrado].
const ARROW_TIMES: Array[float] = [1.6, 0.12]
const HAND_TIMES: Array[float] = [0.55, 0.2]
const CROSS_TIMES: Array[float] = [0.7, 0.18]
const CROSS_LOCKED_TIMES: Array[float] = [0.16, 0.16]

## Qué cursor se está mostrando (lectura para pruebas).
var kind: Kind = Kind.ARROW
var frame: int = 0

var _sheet: Image
var _textures: Dictionary = {}   # celda -> ImageTexture ampliada
var _shown: Vector2i = Vector2i(-1, -1)
var _time: float = 0.0


## Crea el cursor del juego si aún no existe.
static func ensure(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var root := context.get_tree().root
	if root.has_node(NODE_NAME) or not ResourceLoader.exists(SHEET_PATH):
		return
	var cursor := GameCursor.new()
	cursor.name = NODE_NAME
	root.add_child.call_deferred(cursor)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var texture := load(SHEET_PATH) as Texture2D
	_sheet = texture.get_image() if texture else null
	if _sheet == null:
		set_process(false)
		return
	if _sheet.is_compressed():
		_sheet.decompress()
	_show(ARROW_CELLS[0], ARROW_SPOT)


func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null)
	Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)


func _process(delta: float) -> void:
	var wanted := _wanted_kind()
	if wanted != kind:
		kind = wanted
		frame = 0
		_time = 0.0
	# El tiempo real: que no se frene con el apuntado a cámara lenta
	_time += delta / maxf(Engine.time_scale, 0.01)
	match kind:
		Kind.HAND:
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
				frame = 1 # pulsando: el dedo se queda encogido
			else:
				_advance(HAND_TIMES)
			_show(HAND_CELLS[frame], HAND_SPOT)
		Kind.CROSSHAIR:
			var locked := _is_aiming() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			_advance(CROSS_LOCKED_TIMES if locked else CROSS_TIMES)
			_show((CROSS_LOCKED if locked else CROSS_CELLS)[frame], CROSS_SPOT)
		_:
			_advance(ARROW_TIMES)
			_show(ARROW_CELLS[frame], ARROW_SPOT)


func _advance(times: Array[float]) -> void:
	if _time >= times[frame]:
		_time = 0.0
		frame = (frame + 1) % times.size()


func _wanted_kind() -> Kind:
	if _over_button(get_tree().root):
		return Kind.HAND
	if not get_tree().paused and get_tree().get_first_node_in_group("player") != null \
			and not LevelFlow.is_showing_result(self):
		return Kind.CROSSHAIR
	return Kind.ARROW


## ¿Está el ratón sobre algo pulsable? Mira también dentro de los lienzos
## incrustados (el menú principal se dibuja en un SubViewport).
func _over_button(viewport: Viewport) -> bool:
	var hovered := viewport.gui_get_hovered_control()
	if hovered is SubViewportContainer:
		for child in hovered.get_children():
			if child is SubViewport and _over_button(child):
				return true
		return false
	# El control bajo el ratón puede ser una etiqueta dentro del botón
	for step in 3:
		if hovered == null:
			return false
		if hovered is BaseButton:
			return not (hovered as BaseButton).disabled
		if hovered is SpriteSlider or hovered is SpriteChoice or hovered is Range:
			return true
		hovered = hovered.get_parent() as Control
	return false


func _is_aiming() -> bool:
	var possession := PossessionComponent.find(self)
	return possession != null and possession.is_aiming


func _show(cell: Vector2i, spot: Vector2i) -> void:
	if cell == _shown:
		return
	_shown = cell
	var texture := _texture(cell)
	for shape: Input.CursorShape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(texture, shape, Vector2(spot * SCALE) + Vector2.ONE)


func _texture(cell: Vector2i) -> ImageTexture:
	if not _textures.has(cell):
		var image := _arrow_image(cell.y == 1) if cell.x < 0 \
				else _sheet.get_region(Rect2i(cell * CELL, Vector2i(CELL, CELL)))
		image.convert(Image.FORMAT_RGBA8)
		image.resize(CELL * SCALE, CELL * SCALE, Image.INTERPOLATE_NEAREST)
		_textures[cell] = ImageTexture.create_from_image(image)
	return _textures[cell]


## Pinta el puntero cian; con [param glint] el relleno entero brilla un instante.
func _arrow_image(glint: bool) -> Image:
	var image := Image.create_empty(CELL, CELL, false, Image.FORMAT_RGBA8)
	for y in ARROW_SHAPE.size():
		var row := ARROW_SHAPE[y]
		for x in row.length():
			match row[x]:
				"#":
					image.set_pixel(x, y, ARROW_EDGE)
				"o":
					image.set_pixel(x, y, ARROW_LIGHT if glint else ARROW_FILL)
				"+":
					image.set_pixel(x, y, ARROW_LIGHT)
	return image
