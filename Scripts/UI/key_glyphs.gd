class_name KeyGlyphs
extends RefCounted
## Dibujos de teclas y botones del ratón (Art/Controllers and Keyboard) para
## enseñar los controles con su tecla en vez de con el nombre entre corchetes.
##
## [method texture] da el dibujo de lo asignado a una acción, o null si la hoja
## no tiene esa tecla: quien lo use debe caer entonces al nombre de
## [method KeyBindings.label].

const DIR := "res://Art/Controllers and Keyboard/Controllers and Keyboard/"
const KEYS_SHEET := DIR + "kb_dark_all.png"
const MOUSE_SHEET := DIR + "mouse.png"
const CELL := 16
## En la hoja cada tecla tiene cuatro versiones seguidas: suelta, suelta con
## reborde, pulsada y pulsada con reborde. La de reborde se lee sobre fondo oscuro.
const OUTLINED := 1
## Fila del ratón dibujado en blanco; sus columnas son: nada, izquierdo, derecho, rueda.
const MOUSE_ROW := 3
const MOUSE_COLUMNS := {MOUSE_BUTTON_LEFT: 1, MOUSE_BUTTON_RIGHT: 2, MOUSE_BUTTON_MIDDLE: 3}

## Teclas sueltas: tecla -> celda (columna de su grupo, fila).
const SPECIAL := {
	KEY_ESCAPE: Vector2i(8, 0), KEY_TAB: Vector2i(8, 2), KEY_CAPSLOCK: Vector2i(8, 4),
	KEY_SHIFT: Vector2i(8, 5), KEY_CTRL: Vector2i(8, 6), KEY_ALT: Vector2i(8, 7),
	KEY_SPACE: Vector2i(8, 8), KEY_BRACKETRIGHT: Vector2i(8, 9), KEY_BRACKETLEFT: Vector2i(8, 10),
	KEY_APOSTROPHE: Vector2i(8, 18), KEY_COMMA: Vector2i(8, 19), KEY_PERIOD: Vector2i(8, 21),
	KEY_BACKSPACE: Vector2i(8, 23), KEY_ENTER: Vector2i(8, 25), KEY_KP_ENTER: Vector2i(8, 25),
	KEY_MINUS: Vector2i(12, 0), KEY_EQUAL: Vector2i(12, 1), KEY_PLUS: Vector2i(12, 2),
	KEY_ASTERISK: Vector2i(12, 3), KEY_SLASH: Vector2i(12, 5), KEY_INSERT: Vector2i(12, 6),
	KEY_DELETE: Vector2i(12, 7), KEY_HOME: Vector2i(12, 8), KEY_END: Vector2i(12, 9),
	KEY_PAGEUP: Vector2i(12, 10), KEY_PAGEDOWN: Vector2i(12, 11),
	KEY_UP: Vector2i(12, 12), KEY_LEFT: Vector2i(12, 13), KEY_DOWN: Vector2i(12, 14), KEY_RIGHT: Vector2i(12, 15),
}

static var _cache: Dictionary = {}


## Dibujo de lo que tiene asignado [param action] (null si no hay dibujo).
static func texture(action: StringName) -> Texture2D:
	return event_texture(KeyBindings.event_of(action))


static func event_texture(event: InputEvent) -> Texture2D:
	var button := event as InputEventMouseButton
	if button:
		if not MOUSE_COLUMNS.has(button.button_index):
			return null
		return _cell(MOUSE_SHEET, Vector2i(MOUSE_COLUMNS[button.button_index], MOUSE_ROW))
	var key := event as InputEventKey
	if key == null:
		return null
	var cell := _key_cell(_keycode(key))
	return _cell(KEYS_SHEET, cell + Vector2i(OUTLINED, 0)) if cell.x >= 0 else null


## Escribe en [param rich] la tecla de [param action]: su dibujo o, si la hoja
## no la tiene, su nombre entre corchetes.
static func add(rich: RichTextLabel, action: StringName) -> void:
	var glyph := texture(action)
	if glyph:
		rich.add_image(glyph, 0, 0, Color.WHITE, INLINE_ALIGNMENT_CENTER)
	else:
		rich.add_text("[%s]" % KeyBindings.label(action))


## La tecla con la letra que tiene en el teclado del jugador (como KeyBindings).
static func _keycode(key: InputEventKey) -> Key:
	if key.keycode != KEY_NONE:
		return key.keycode
	if DisplayServer.get_name() != "headless":
		return DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
	return key.physical_keycode


static func _key_cell(code: Key) -> Vector2i:
	if code >= KEY_A and code <= KEY_Z:
		return Vector2i(0, code - KEY_A)
	if code >= KEY_F1 and code <= KEY_F12:
		return Vector2i(4, code - KEY_F1)
	if code >= KEY_1 and code <= KEY_9:
		return Vector2i(4, 12 + code - KEY_1)
	if code == KEY_0:
		return Vector2i(4, 21)
	return SPECIAL.get(code, Vector2i(-1, -1))


static func _cell(sheet: String, cell: Vector2i) -> Texture2D:
	var id := "%s:%d:%d" % [sheet, cell.x, cell.y]
	if _cache.has(id):
		return _cache[id]
	if not ResourceLoader.exists(sheet):
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = load(sheet)
	atlas.region = Rect2(cell * CELL, Vector2(CELL, CELL))
	_cache[id] = atlas
	return atlas
