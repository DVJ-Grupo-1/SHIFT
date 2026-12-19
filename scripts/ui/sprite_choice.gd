class_name SpriteChoice
extends Control
## Selector de los menús entre unas pocas opciones con nombre: «< OPCIÓN >»
## con las flechas de [UISprites]. Izquierda/derecha (o un clic en cada mitad)
## pasan a la opción anterior o siguiente; aceptar pasa a la siguiente.

signal changed(index: int)

var options: PackedStringArray = []:
	set(v):
		options = v
		queue_redraw()
var selected: int = 0:
	set(v):
		selected = v
		queue_redraw()
var pixel_scale: float = UITheme.PIXEL


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(76.0, UISprites.ARROW_LEFT.size.y) * pixel_scale
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	var move := 0
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		move = -1 if event.position.x < size.x * 0.5 else 1
	elif event.is_action_pressed("ui_left"):
		move = -1
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("ui_accept"):
		move = 1
	if move == 0 or options.is_empty():
		return
	accept_event()
	selected = posmod(selected + move, options.size())
	changed.emit(selected)


func _draw() -> void:
	var tint := SpriteSlider.FOCUS_TINT if has_focus() else Color.WHITE
	var left := UISprites.ARROW_LEFT
	var right := UISprites.ARROW_RIGHT
	if UISprites.available():
		UISprites.draw_sprite(self, left, Vector2.ZERO, pixel_scale, tint)
		UISprites.draw_sprite(self, right, Vector2(size.x - right.size.x * pixel_scale, 0.0), pixel_scale, tint)
	if options.is_empty():
		return
	var font := PixelFont.get_font()
	var font_size := UITheme.SIZE_NORMAL
	var text := options[clampi(selected, 0, options.size() - 1)].to_upper()
	# Línea base: la letra mide 7 de los 8 px de la fuente
	var baseline := roundf((size.y + PixelFont.GLYPH.y * font_size / float(PixelFont.SIZE)) * 0.5)
	draw_string(font, Vector2(0.0, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, UITheme.ACCENT if has_focus() else UITheme.TEXT)
