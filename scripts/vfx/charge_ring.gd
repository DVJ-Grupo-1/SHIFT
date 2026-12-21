class_name ChargeRing
extends Node2D
## Indicador de un ataque en área que se está cargando: un círculo translúcido
## con su borde marcado. Solo es visual; no hace daño.

var radius: float = 16.0:
	set(value):
		if is_equal_approx(radius, value):
			return
		radius = value
		queue_redraw()
var color: Color = ParticleFX.PLAYER_COLOR


func _init() -> void:
	z_index = ParticleFX.Z_INDEX
	# Sin iluminación: se tiene que leer igual en una sala a oscuras
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, Color(color, 0.16))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color, 0.75), 1.0)
