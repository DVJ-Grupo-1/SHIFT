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
## Reinicio del mismo nivel: mucho más corto, para no hacer esperar a quien repite.
const RESTART_OUT := 0.3
const RESTART_IN := 0.35

## Hay una transición en marcha (evita lanzar dos con un doble clic).
static var _busy: bool = false

var _fade: ColorRect
var _color: Color
## Emisor que se mantiene clavado en un punto del mundo, y ese punto. La cámara
## aún puede moverse durante la transición (temblor de la victoria, vista
## adelantada hacia el ratón): sin esto las partículas se quedaban en el sitio de
## la pantalla donde estaba la terminal al empezar.
var _pinned: CPUParticles2D
var _pin_world: Vector2
var _pin_node: Node2D


## Cambia a [param scene_path] con la animación de transferencia.
## [param from_world] es el punto del mundo (la terminal) hacia el que converge todo.
static func go(context: Node, scene_path: String, from_world: Vector2, color: Color) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	# Se entra en la zona de cero: lo guardado de una visita anterior ya no vale
	ZoneState.clear(scene_path)
	LevelFlow.clear_time(scene_path)
	var transition := LevelTransition.new()
	transition._color = color
	context.get_tree().root.add_child(transition)
	transition._pin_world = from_world
	transition._run(scene_path, context.get_viewport().get_canvas_transform() * from_world)


## Reinicia el nivel actual desde cero con una transición corta: el virus se
## recoge sobre sí mismo, fundido a negro, y reaparece en el arranque.
static func restart(context: Node) -> void:
	if _busy or not is_instance_valid(context) or not context.is_inside_tree():
		return
	var tree := context.get_tree()
	if tree.current_scene:
		ZoneState.clear(tree.current_scene.scene_file_path)
		LevelFlow.clear_time(tree.current_scene.scene_file_path)
	Sfx.play(context, Sfx.Id.GLITCH, null, 0.85)
	var center := context.get_viewport().get_visible_rect().size * 0.5
	var player := tree.get_first_node_in_group("player") as Node2D
	if player:
		center = context.get_viewport().get_canvas_transform() * player.global_position
	var transition := LevelTransition.new()
	transition._color = ParticleFX.PLAYER_COLOR
	tree.root.add_child(transition)
	transition._run_restart(center)


func _exit_tree() -> void:
	_busy = false


func _process(_delta: float) -> void:
	if not is_instance_valid(_pinned):
		return
	if is_instance_valid(_pin_node):
		_pin_world = _pin_node.global_position
	_pinned.position = get_viewport().get_canvas_transform() * _pin_world


## Punto del mundo donde aparece el virus al llegar a un nivel: la terminal de
## pared en la que nace escondido o, si no hay (lobby), él mismo.
func _arrival_anchor() -> Node2D:
	var spawn := get_tree().get_first_node_in_group(SpawnTerminal.GROUP) as Node2D
	if spawn:
		return spawn
	return get_tree().get_first_node_in_group("player") as Node2D


func _run_restart(screen_point: Vector2) -> void:
	_busy = true
	# El nivel se queda quieto mientras se funde: ni el crono ni los enemigos siguen
	get_tree().paused = true
	var screen := get_viewport().get_visible_rect().size
	var inward := _particles(ParticleFX.Kind.POSSESS, screen_point)
	inward.amount = 70
	inward.lifetime = RESTART_OUT
	inward.explosiveness = 0.6
	inward.emission_sphere_radius = screen.length() * 0.35
	inward.radial_accel_min = -screen.length() * 6.0
	inward.radial_accel_max = -screen.length() * 4.0
	inward.scale_amount_min = 3.0
	inward.scale_amount_max = 6.0
	inward.emitting = true
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, RESTART_OUT)
	await tween.finished
	inward.queue_free()

	Engine.time_scale = 1.0
	get_tree().paused = false
	if get_tree().current_scene:
		LevelFlow.clear_time(get_tree().current_scene.scene_file_path)
	get_tree().reload_current_scene()
	await get_tree().process_frame
	await get_tree().process_frame

	var arrival := screen * 0.5
	_pin_node = _arrival_anchor()
	if _pin_node:
		arrival = get_viewport().get_canvas_transform() * _pin_node.global_position
	var outward := _particles(ParticleFX.Kind.EJECT, arrival)
	if _pin_node:
		_pinned = outward
	outward.amount = 60
	outward.lifetime = RESTART_IN
	outward.initial_velocity_min = screen.length() * 0.2
	outward.initial_velocity_max = screen.length() * 0.8
	outward.damping_min = 300.0
	outward.damping_max = 700.0
	outward.scale_amount_min = 3.0
	outward.scale_amount_max = 6.0
	outward.emitting = true
	tween = create_tween()
	tween.tween_property(_fade, "color:a", 0.0, RESTART_IN)
	tween.tween_interval(RESTART_IN * 0.5)
	await tween.finished
	queue_free()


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
	_pinned = inward

	var tween := create_tween()
	tween.tween_interval(OUT_TIME * 0.35)
	tween.tween_property(_fade, "color:a", 1.0, OUT_TIME * 0.65)
	await tween.finished
	_pinned = null
	inward.queue_free()

	# --- Cambio de escena a pantalla negra ---
	get_tree().change_scene_to_file(scene_path)
	# Dos frames: uno para que entre la escena y otro para que el jugador esté en su sitio
	await get_tree().process_frame
	await get_tree().process_frame

	# --- Llegada: el jugador se materializa ---
	var arrival := get_viewport().get_visible_rect().size * 0.5
	_pin_node = _arrival_anchor()
	if _pin_node:
		arrival = get_viewport().get_canvas_transform() * _pin_node.global_position

	var outward := _particles(ParticleFX.Kind.EJECT, arrival)
	if _pin_node:
		_pinned = outward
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
