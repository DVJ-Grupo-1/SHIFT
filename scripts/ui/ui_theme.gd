class_name UITheme
extends RefCounted
## Estilo común de la interfaz (HUD y menús), generado por código.
##
## Para cambiar el aspecto de toda la interfaz basta con tocar este fichero:
## colores y tamaños. La letra es siempre [PixelFont] y las cajas salen de [UISprites].

## Ampliación del pixel art de la interfaz (sprites y letra normal).
const PIXEL := 3.0

const ACCENT := Color(0.45, 0.95, 1.0)      # cian del jugador
const DANGER := Color(1.0, 0.3, 0.25)       # rojo de alarma
const WARNING := Color(1.0, 0.78, 0.5)      # ámbar de "en guardia"
const SUCCESS := Color(0.35, 1.0, 0.6)      # verde de la terminal
const TEXT := Color(0.9, 0.95, 1.0)
const TEXT_DIM := Color(0.6, 0.68, 0.78)
const PANEL := Color(0.04, 0.05, 0.1, 0.82)
const PANEL_BORDER := Color(0.45, 0.95, 1.0, 0.35)

# La fuente de píxeles mide 8 px: los tamaños son siempre múltiplos enteros
const SIZE_SMALL := PixelFont.SIZE * 2
const SIZE_NORMAL := PixelFont.SIZE * 3
const SIZE_LARGE := PixelFont.SIZE * 5
const SIZE_TITLE := PixelFont.SIZE * 9

static var _theme: Theme
## Cajas de botón hechas con sprites (estado -> StyleBox); vacío = estilo plano.
static var _sprite_boxes: Dictionary = {}


static func get_theme() -> Theme:
	if _theme:
		return _theme

	var theme := Theme.new()
	theme.default_font = PixelFont.get_font()
	theme.default_font_size = SIZE_NORMAL

	# Sombra dura de un píxel en vez de contorno: la fuente es un mapa de bits
	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_shadow_color", "Label", Color(0.0, 0.0, 0.0, 0.85))
	theme.set_constant("shadow_offset_x", "Label", 2)
	theme.set_constant("shadow_offset_y", "Label", 2)
	theme.set_constant("outline_size", "Label", 0)

	var panel: StyleBox = box(PANEL, PANEL_BORDER, 16)
	if UISprites.available():
		panel = UISprites.style(UISprites.PANEL_FRAME, Vector2(2.0, 2.0), PIXEL, Vector2(24.0, 18.0), UISprites.PANEL_FILL)
	theme.set_stylebox("panel", "PanelContainer", panel)
	_sprite_boxes = button_boxes(PIXEL)

	# Botones
	theme.set_stylebox("normal", "Button", box(Color(0.08, 0.1, 0.18, 0.9), PANEL_BORDER, 10))
	theme.set_stylebox("hover", "Button", box(Color(0.12, 0.2, 0.3, 0.95), ACCENT, 10))
	theme.set_stylebox("pressed", "Button", box(Color(0.2, 0.42, 0.5, 0.95), ACCENT, 10))
	theme.set_stylebox("focus", "Button", box(Color(0.0, 0.0, 0.0, 0.0), ACCENT, 10))
	theme.set_stylebox("disabled", "Button", box(Color(0.06, 0.07, 0.1, 0.7), Color(1.0, 1.0, 1.0, 0.1), 10))
	for state: String in _sprite_boxes:
		theme.set_stylebox(state, "Button", _sprite_boxes[state])
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(0.5, 0.55, 0.65, 0.7))
	theme.set_font_size("font_size", "Button", SIZE_NORMAL)

	# Barras
	theme.set_stylebox("background", "ProgressBar", box(Color(0.0, 0.0, 0.0, 0.65), Color(1.0, 1.0, 1.0, 0.25), 0))
	theme.set_stylebox("fill", "ProgressBar", box(ACCENT, Color(0.0, 0.0, 0.0, 0.0), 0))

	_theme = theme
	return theme


## Cajas de botón (estado -> StyleBox) hechas con la píldora de [UISprites]
## ampliada [param scale] veces; vacío si la hoja no está en el proyecto.
## El botón elegido (ratón encima o foco del teclado) se enciende en cian.
static func button_boxes(scale: float) -> Dictionary:
	if not UISprites.available():
		return {}
	var padding := Vector2(8.0, 2.0) * scale
	var tints := {
		"normal": Color(0.62, 0.66, 0.8),
		"hover": Color(0.75, 1.55, 1.75),
		"focus": Color(0.75, 1.55, 1.75),
		"pressed": Color(1.3, 2.3, 2.3),
		"disabled": Color(0.4, 0.4, 0.45, 0.55),
	}
	var boxes := {}
	for state: String in tints:
		var pill := UISprites.style(UISprites.PILL, UISprites.PILL_CAP, scale, padding)
		pill.modulate_color = tints[state]
		boxes[state] = pill
	return boxes


## Caja plana con borde de 1 px y esquinas ligeramente redondeadas.
static func box(background: Color, border: Color, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0.0 else 0)
	style.set_corner_radius_all(3)
	style.set_content_margin_all(padding)
	return style


static func label(text: String, size: int = SIZE_NORMAL, color: Color = TEXT) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node


static func button(text: String, min_width: float = 220.0) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = Vector2(min_width, UISprites.PILL.size.y * PIXEL)
	return node


## Cambia el color de relleno de una barra sin afectar a las demás.
static func tint_bar(bar: Range, color: Color) -> void:
	if bar is SpriteBar:
		(bar as SpriteBar).tint = color
	else:
		bar.add_theme_stylebox_override("fill", box(color, Color(0.0, 0.0, 0.0, 0.0), 0))
