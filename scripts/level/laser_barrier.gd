extends Node2D
## Barrera láser intermitente. La animación "ciclo" enciende y apaga su hitbox;
## este script hace que la luz y las chispas acompañen al rayo.

@onready var _hitbox_shape: CollisionShape2D = $HitboxComponent/CollisionShape2D
@onready var _light: GlowLight = get_node_or_null("GlowLight") as GlowLight
@onready var _sparks: CPUParticles2D = get_node_or_null("Sparks") as CPUParticles2D

## Desfase del ciclo, de 0 a 1: con valores distintos, dos barreras vecinas se
## encienden a destiempo.
@export_range(0.0, 1.0) var phase: float = 0.0

var _was_active: bool = false
var _shimmer: CPUParticles2D


func _ready() -> void:
	add_to_group(TileHazards.BARRIER_GROUP)
	# Chisporroteo a lo largo del rayo, del tamaño de su hitbox
	_shimmer = ParticleFX.emitter(ParticleFX.Kind.BEAM, Color(1.0, 0.3, 0.25))
	var rect := _hitbox_shape.shape as RectangleShape2D
	if rect:
		_shimmer.emission_rect_extents = rect.size * 0.5
	_shimmer.position = _hitbox_shape.position
	add_child(_shimmer)

	# Una sola luz alargada del tamaño del rayo, en lugar del punto de luz de la escena
	if _light:
		_light.queue_free()
	var beam := rect.size if rect else Vector2(8.0, 48.0)
	var vertical := beam.y >= beam.x
	_light = GlowLight.create_beam(Color(1.0, 0.3, 0.25), maxf(beam.x, beam.y) + 28.0, 64.0, 1.0)
	_light.flicker = 0.25
	_light.rotation = PI * 0.5 if vertical else 0.0
	_light.position = _hitbox_shape.position
	add_child(_light)
	_apply(false)
	if phase > 0.0:
		_offset_cycle.call_deferred()


func _offset_cycle() -> void:
	var player := get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player and player.is_playing():
		player.seek(phase * player.current_animation_length, true)


func _process(_delta: float) -> void:
	var active := not _hitbox_shape.disabled
	if active == _was_active:
		return
	_was_active = active
	_apply(active)
	if active:
		# Chasquido al encenderse
		ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, global_position, Vector2.ZERO, Color(1.0, 0.3, 0.25))
		Sfx.play(self, Sfx.Id.ZAP, global_position, 0.8, -6.0)
		GlowLight.flash(self, global_position, Color(1.0, 0.4, 0.3), 90.0, 0.2)


## Zona que ocupa el rayo (encendido o no), para que la IA lo esquive.
func danger_rect() -> Rect2:
	var rect := _hitbox_shape.shape as RectangleShape2D
	var size := rect.size if rect else Vector2(8.0, 48.0)
	# Tumbada (girada un cuarto de vuelta) ocupa a lo ancho
	if absf(sin(global_rotation)) > 0.7:
		size = Vector2(size.y, size.x)
	return Rect2(_hitbox_shape.global_position - size * 0.5, size)


## Zumbido del rayo mientras está encendido.
var _hum: Node


func _apply(active: bool) -> void:
	if active and not is_instance_valid(_hum):
		_hum = Sfx.loop(self, Sfx.Id.LASER_HUM, self)
	elif not active:
		Sfx.stop(_hum, 0.2)
	if _light:
		_light.visible = active
	if _sparks:
		_sparks.emitting = active
	_shimmer.emitting = active
