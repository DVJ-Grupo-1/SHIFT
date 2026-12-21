class_name GlowLight
extends PointLight2D
## Luz puntual redonda reutilizable (portales, proyectiles, peligros, destellos).

## Alcance de la luz en píxeles.
@export var radius: float = 48.0:
	set(value):
		radius = value
		texture_scale = LightTextures.scale_for(radius)
## 0 = luz estable; hasta 1 = parpadeo fuerte (maquinaria, láseres).
@export_range(0.0, 1.0) var flicker: float = 0.0

var _base_energy: float = 1.0
## Largo y ancho del resplandor cuando la luz es un rayo (cero = luz redonda).
var _beam_size: Vector2 = Vector2.ZERO


## Crea una luz ya configurada; el llamador la añade donde quiera.
static func create(light_color: Color, light_radius: float, light_energy: float = 1.0) -> GlowLight:
	var light := GlowLight.new()
	light.color = light_color
	light.radius = light_radius
	light.energy = light_energy
	return light


## Crea una luz alargada para un rayo: una sola fuente a lo largo de [param length]
## píxeles (sobre el eje X local; gira el nodo para orientarla) con [param thickness] de ancho.
static func create_beam(light_color: Color, length: float, thickness: float, light_energy: float = 1.0) -> GlowLight:
	var light := GlowLight.new()
	light.color = light_color
	light.energy = light_energy
	light._beam_size = Vector2(length, thickness)
	return light


## Destello breve en [param pos] (coordenadas globales) que se apaga y se libera solo.
static func flash(context: Node, pos: Vector2, light_color: Color, light_radius: float, duration: float = 0.25) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var host := ParticleFX.world_host(context)
	# Con «reducir destellos» el fogonazo es más tenue y se apaga más despacio
	var soft := GameSettings.reduce_flashes()
	var light := create(light_color, light_radius, 0.5 if soft else 1.6)
	if soft:
		duration *= 2.0
	host.add_child(light)
	light.global_position = pos
	var tween := light.create_tween()
	tween.tween_property(light, "energy", 0.0, duration)
	tween.tween_callback(light.queue_free)


func _ready() -> void:
	if _beam_size != Vector2.ZERO:
		texture = LightTextures.capsule()
		texture_scale = 1.0
		scale = _beam_size / Vector2(LightTextures.CAPSULE_SIZE)
	else:
		texture = LightTextures.radial()
		texture_scale = LightTextures.scale_for(radius)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_base_energy = energy
	set_process(flicker > 0.0)


func _process(delta: float) -> void:
	var target := _base_energy * (1.0 - flicker * randf())
	energy = lerpf(energy, target, clampf(20.0 * delta, 0.0, 1.0))
