class_name LevelTransition
extends CanvasLayer
## Transición entre niveles: el jugador se transfiere como un flujo de datos.
##
## Salida: una nube de partículas converge en la terminal y la pantalla se funde
## a negro. Llegada: el nuevo nivel aparece desde el negro con un estallido de
## partículas que sale del jugador.
##
## El nodo cuelga de la raíz del árbol (no de la escena) para sobrevivir al cambio.

const OUT_TIME := 0.9
const IN_TIME := 0.8

var _fade: ColorRect
var _color: Color


## Cambia a [param scene_path] con la animación de transferencia.
## [param from_world] es el punto del mundo (la terminal) hacia el que converge todo.
static func go(context: Node, scene_path: String, from_world: Vector2, color: Color) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	# Se entra en la zona de cero: lo guardado de una visita anterior ya no vale
	ZoneState.clear(scene_path)
	var transition := LevelTransition.new()
	transition._color = color
	context.get_tree().root.add_child(transition)
	transition._run(scene_path, context.get_viewport().get_canvas_transform() * from_world)


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fade = ColorRect.new()
	_fade.color = Color(0.0, 0.0, 0.0, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)


func _run(scene_path: String, screen_point: Vector2) -> void:
	Engine.time_scale = 1.0
	var screen := get_viewport().get_visible_rect().size

	# --- Salida: todo es absorbido por la terminal ---
	var inward := _particles(ParticleFX.Kind.POSSESS, screen_point)
	inward.amount = 160
	inward.lifetime = OUT_TIME
	inward.explosiveness = 0.35
	inward.emission_sphere_radius = screen.length() * 0.55
	inward.radial_accel_min = -screen.length() * 2.6
	inward.radial_accel_max = -screen.length() * 1.6
	inward.scale_amount_min = 3.0
	inward.scale_amount_max = 7.0
	inward.emitting = true

	var tween := create_tween()
	tween.tween_interval(OUT_TIME * 0.35)
	tween.tween_property(_fade, "color:a", 1.0, OUT_TIME * 0.65)
	await tween.finished
	inward.queue_free()

	# --- Cambio de escena a pantalla negra ---
	get_tree().change_scene_to_file(scene_path)
	# Dos frames: uno para que entre la escena y otro para que el jugador esté en su sitio
	await get_tree().process_frame
	await get_tree().process_frame

	# --- Llegada: el jugador se materializa ---
	var arrival := get_viewport().get_visible_rect().size * 0.5
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		arrival = get_viewport().get_canvas_transform() * player.global_position

	var outward := _particles(ParticleFX.Kind.EJECT, arrival)
	outward.amount = 140
	outward.lifetime = IN_TIME
	outward.initial_velocity_min = screen.length() * 0.25
	outward.initial_velocity_max = screen.length() * 1.1
	outward.damping_min = 200.0
	outward.damping_max = 500.0
	outward.scale_amount_min = 3.0
	outward.scale_amount_max = 7.0
	outward.emitting = true

	tween = create_tween()
	tween.tween_property(_fade, "color:a", 0.0, IN_TIME * 0.7)
	tween.tween_interval(IN_TIME * 0.5)
	await tween.finished
	queue_free()


func _particles(kind: ParticleFX.Kind, at: Vector2) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	ParticleFX.configure(particles, kind, Vector2.ZERO, _color)
	particles.one_shot = true
	particles.emitting = false
	particles.position = at
	particles.z_index = 1 # por encima del fundido
	add_child(particles)
	return particles
