class_name UITheme
extends RefCounted
## Estilo común de la interfaz (HUD y menús), generado por código.
##
## Para cambiar el aspecto de toda la interfaz basta con tocar este fichero:
## colores, tamaños y, si se añade una fuente al proyecto, [constant FONT_PATH].

## Ruta de una fuente propia (por ejemplo una pixel font). Vacío = fuente del motor.
const FONT_PATH := ""

const ACCENT := Color(0.45, 0.95, 1.0)      # cian del jugador
const DANGER := Color(1.0, 0.3, 0.25)       # rojo de alarma
const WARNING := Color(1.0, 0.78, 0.5)      # ámbar de "en guardia"
const SUCCESS := Color(0.35, 1.0, 0.6)      # verde de la terminal
const TEXT := Color(0.9, 0.95, 1.0)
const TEXT_DIM := Color(0.6, 0.68, 0.78)
const PANEL := Color(0.04, 0.05, 0.1, 0.82)
const PANEL_BORDER := Color(0.45, 0.95, 1.0, 0.35)

const SIZE_SMALL := 12
const SIZE_NORMAL := 16
const SIZE_LARGE := 28
const SIZE_TITLE := 72

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme:
		return _theme

	var theme := Theme.new()
	if not FONT_PATH.is_empty() and ResourceLoader.exists(FONT_PATH):
		theme.default_font = load(FONT_PATH)
	theme.default_font_size = SIZE_NORMAL

	theme.set_color("font_color", "Label", TEXT)
	theme.set_color("font_outline_color", "Label", Color(0.0, 0.0, 0.0, 0.9))
	theme.set_constant("outline_size", "Label", 4)

	theme.set_stylebox("panel", "PanelContainer", box(PANEL, PANEL_BORDER, 16))

	# Botones
	theme.set_stylebox("normal", "Button", box(Color(0.08, 0.1, 0.18, 0.9), PANEL_BORDER, 10))
	theme.set_stylebox("hover", "Button", box(Color(0.12, 0.2, 0.3, 0.95), ACCENT, 10))
	theme.set_stylebox("pressed", "Button", box(Color(0.2, 0.42, 0.5, 0.95), ACCENT, 10))
	theme.set_stylebox("focus", "Button", box(Color(0.0, 0.0, 0.0, 0.0), ACCENT, 10))
	theme.set_stylebox("disabled", "Button", box(Color(0.06, 0.07, 0.1, 0.7), Color(1.0, 1.0, 1.0, 0.1), 10))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", ACCENT)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_focus_color", "Button", ACCENT)
	theme.set_font_size("font_size", "Button", SIZE_NORMAL)

	# Barras
	theme.set_stylebox("background", "ProgressBar", box(Color(0.0, 0.0, 0.0, 0.65), Color(1.0, 1.0, 1.0, 0.25), 0))
	theme.set_stylebox("fill", "ProgressBar", box(ACCENT, Color(0.0, 0.0, 0.0, 0.0), 0))

	_theme = theme
	return theme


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
	node.custom_minimum_size = Vector2(min_width, 38.0)
	return node


## Cambia el color de relleno de una barra sin afectar a las demás.
static func tint_bar(bar: ProgressBar, color: Color) -> void:
	bar.add_theme_stylebox_override("fill", box(color, Color(0.0, 0.0, 0.0, 0.0), 0))
