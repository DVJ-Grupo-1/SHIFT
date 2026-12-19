class_name AlertIndicator
extends Node2D
## Aviso sobre la cabeza del enemigo: una barra que se llena mientras sospecha
## y un "!" cuando ya te ha detectado. No recibe iluminación para leerse a oscuras.

const SUSPICIOUS_COLOR := Color(1.0, 0.8, 0.25)
const ALERT_COLOR := Color(1.0, 0.25, 0.2)
const BACK_COLOR := Color(0.0, 0.0, 0.0, 0.6)
const BAR_SIZE := Vector2(12.0, 2.0)

## 0..1: cuánto falta para la detección.
var progress: float = 0.0:
	set(value):
		if not is_equal_approx(progress, value):
			progress = value
			queue_redraw()
var alerted: bool = false:
	set(value):
		if alerted != value:
			alerted = value
			queue_redraw()
			if alerted:
				_pop()


func _ready() -> void:
	z_index = ParticleFX.Z_INDEX + 1
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func _draw() -> void:
	if alerted:
		# Signo de exclamación: palo y punto
		draw_rect(Rect2(-2.0, -11.0, 4.0, 12.0), BACK_COLOR)
		draw_rect(Rect2(-1.0, -10.0, 2.0, 6.0), ALERT_COLOR)
		draw_rect(Rect2(-1.0, -2.0, 2.0, 2.0), ALERT_COLOR)
	elif progress > 0.0:
		var origin := Vector2(-BAR_SIZE.x * 0.5, -BAR_SIZE.y)
		draw_rect(Rect2(origin - Vector2.ONE, BAR_SIZE + Vector2(2.0, 2.0)), BACK_COLOR)
		draw_rect(Rect2(origin, Vector2(BAR_SIZE.x * progress, BAR_SIZE.y)), SUSPICIOUS_COLOR)


## Pequeño rebote al aparecer el "!".
func _pop() -> void:
	scale = Vector2(1.8, 1.8)
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2.ONE, 0.25)
