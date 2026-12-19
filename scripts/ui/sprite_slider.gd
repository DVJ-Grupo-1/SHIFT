class_name SpriteSlider
extends SpriteBar
## Deslizador de los menús: la barra hexagonal de [SpriteBar] con un pomo que
## se arrastra con el ratón o se mueve con izquierda/derecha.

const FOCUS_TINT := Color(0.55, 1.0, 1.1)

var _dragging: bool = false


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	length = 40.0
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if event.pressed:
			grab_focus()
			_set_from(event.position.x)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_set_from(event.position.x)
		accept_event()
	elif event.is_action_pressed("ui_left", true):
		value -= step
		accept_event()
	elif event.is_action_pressed("ui_right", true):
		value += step
		accept_event()


func _set_from(x: float) -> void:
	var start := _margin().x * pixel_scale
	value = lerpf(min_value, max_value, clampf((x - start) / (length * pixel_scale), 0.0, 1.0))


func _draw() -> void:
	super()
	var ratio := clampf(inverse_lerp(min_value, max_value, value), 0.0, 1.0) if max_value > min_value else 0.0
	var knob := UISprites.KNOB
	# El pomo se queda dentro del marco también en los extremos
	var travel := length + _margin().x * 2.0 - knob.size.x
	var at := Vector2(roundf(travel * ratio), floorf((custom_minimum_size.y / pixel_scale - knob.size.y) * 0.5))
	if UISprites.available():
		UISprites.draw_sprite(self, knob, at * pixel_scale, pixel_scale, FOCUS_TINT if has_focus() else Color.WHITE)
	else:
		draw_rect(Rect2(at * pixel_scale, knob.size * pixel_scale), UITheme.ACCENT if has_focus() else UITheme.TEXT)
