class_name SpinBorder
extends Control
## Marco de panel animado: el mismo borde de la hoja de sprites, pero con sus
## tramos de color dando vueltas despacio alrededor del panel.
##
## Se cuelga de un [PanelContainer] con [method attach], que le quita el marco
## fijo (deja solo el relleno) para que no se vean los dos a la vez. En la
## pantalla de derrota se pone en rojo y gira al revés ([member danger]).

## Celdas del borde que avanza por segundo.
const SPEED := 5.0
## Veces que el dibujo del marco del sprite (4 juegos de tramos) cabe en la
## vuelta al panel. Más vueltas = más tramos y más cortos.
const LAPS := 1
## Con qué frecuencia se redibuja: el borde va a saltos de píxel, no hace falta más.
const STEP := 0.05

## Rojo y en sentido contrario (pantalla de derrota).
var danger: bool = false:
	set(value):
		danger = value
		queue_redraw()

## Colores del borde del sprite, recorridos en el sentido de las agujas del reloj.
static var _ring: PackedColorArray

var _offset: float = 0.0
var _redraw_in: float = 0.0


## Pone el marco animado en [param panel] y lo devuelve.
static func attach(panel: PanelContainer) -> SpinBorder:
	if not UISprites.available():
		return null
	var fill := StyleBoxFlat.new()
	fill.bg_color = UISprites.PANEL_FILL
	var themed := panel.get_theme_stylebox("panel")
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		fill.set_content_margin(side, themed.get_content_margin(side) if themed else 18.0)
	panel.add_theme_stylebox_override("panel", fill)
	var border := SpinBorder.new()
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(border)
	return border


func _ready() -> void:
	# Sigue girando con el juego en pausa (menú de pausa, pantallas de resultado)
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _ring.is_empty():
		_ring = _read_ring()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# En tiempo real: la cámara lenta y la pausa no lo frenan
	var real := delta / maxf(Engine.time_scale, 0.01)
	_offset += real * SPEED * (-1.0 if danger else 1.0)
	_redraw_in -= real
	if _redraw_in <= 0.0:
		_redraw_in = STEP
		queue_redraw()


func _draw() -> void:
	var panel := get_parent() as Control
	if panel == null or _ring.is_empty():
		return
	# El panel coloca a este hijo dentro de sus márgenes: se dibuja desde su esquina
	var cell := UITheme.PIXEL
	var origin := -position
	var cols := maxi(int(panel.size.x / cell), 2)
	var rows := maxi(int(panel.size.y / cell), 2)
	var total := 2 * (cols + rows) - 4
	# El dibujo del sprite se estira para dar LAPS vueltas enteras al panel (sin
	# costura): pocas repeticiones dan pocos tramos de color, pero largos
	var repeats := float(LAPS)
	for i in total:
		var at := fposmod((float(i) - _offset) * repeats / total, 1.0)
		var color := _ring[int(at * _ring.size()) % _ring.size()]
		if color.a <= 0.01:
			continue
		if danger:
			# Mismo brillo y misma opacidad que el original, en rojo de alarma
			var red := UITheme.DANGER
			color = Color(red.r * color.v, red.g * color.v, red.b * color.v, color.a)
		draw_rect(Rect2(origin + Vector2(_cell_of(i, cols, rows)) * cell, Vector2(cell, cell)), color)


## Celda número [param i] del perímetro, empezando arriba a la izquierda y en
## el sentido de las agujas del reloj.
static func _cell_of(i: int, cols: int, rows: int) -> Vector2i:
	if i < cols:
		return Vector2i(i, 0)
	i -= cols
	if i < rows - 1:
		return Vector2i(cols - 1, i + 1)
	i -= rows - 1
	if i < cols - 1:
		return Vector2i(cols - 2 - i, rows - 1)
	i -= cols - 1
	return Vector2i(0, rows - 2 - i)


## Lee el anillo exterior del marco de la hoja, en el mismo orden que [method _cell_of].
static func _read_ring() -> PackedColorArray:
	var ring := PackedColorArray()
	var region := Rect2i(UISprites.PANEL_FRAME)
	var image := UISprites.sheet().get_image().get_region(region)
	image.convert(Image.FORMAT_RGBA8)
	var total := 2 * (region.size.x + region.size.y) - 4
	for i in total:
		var cell := _cell_of(i, region.size.x, region.size.y)
		ring.append(image.get_pixelv(cell))
	return ring
