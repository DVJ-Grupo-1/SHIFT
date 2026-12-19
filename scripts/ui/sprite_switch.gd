class_name SpriteSwitch
extends BaseButton
## Interruptor de los menús hecho con los sprites de [UISprites]: un carril
## (azul encendido, gris apagado) y un pomo que salta de un lado al otro.
## Se usa como un CheckButton: [member button_pressed] y la señal toggled.

const TRACK_WIDTH := 26.0
const ON_TINT := Color(0.45, 1.7, 2.3)

var pixel_scale: float = UITheme.PIXEL


func _init() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# El pomo sobresale un píxel del carril por cada lado
	custom_minimum_size = Vector2(TRACK_WIDTH + 2.0, UISprites.KNOB.size.y) * pixel_scale
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	toggled.connect(func(_on: bool) -> void: queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	# Izquierda apaga y derecha enciende, como un deslizador de dos posiciones
	if event.is_action_pressed("ui_left"):
		button_pressed = false
		accept_event()
	elif event.is_action_pressed("ui_right"):
		button_pressed = true
		accept_event()


func _draw() -> void:
	var on := button_pressed
	var focus_tint := SpriteSlider.FOCUS_TINT if has_focus() else Color.WHITE
	var knob_x := (TRACK_WIDTH + 2.0 - UISprites.KNOB.size.x) if on else 0.0
	if not UISprites.available():
		draw_rect(Rect2(Vector2(1.0, 1.0) * pixel_scale, Vector2(TRACK_WIDTH, 8.0) * pixel_scale), UITheme.ACCENT if on else Color(0.2, 0.2, 0.25))
		draw_rect(Rect2(Vector2(knob_x, 0.0) * pixel_scale, UISprites.KNOB.size * pixel_scale), focus_tint)
		return
	if on:
		UISprites.draw_sliced(self, UISprites.SWITCH_ON, Vector2(1.0, 1.0) * pixel_scale, TRACK_WIDTH, UISprites.SWITCH_CAP, pixel_scale, ON_TINT)
	else:
		UISprites.draw_sliced(self, UISprites.SWITCH_OFF, Vector2(1.0, 1.0) * pixel_scale, TRACK_WIDTH, UISprites.SWITCH_CAP, pixel_scale)
	UISprites.draw_sprite(self, UISprites.KNOB if on else UISprites.KNOB_OFF, Vector2(knob_x, 0.0) * pixel_scale, pixel_scale, focus_tint)
