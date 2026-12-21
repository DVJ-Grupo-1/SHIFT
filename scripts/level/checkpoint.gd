class_name Checkpoint
extends Area2D
## Punto de guardado. Al tocarlo (a pie, dentro de un cuerpo o con el salto de
## posesión) guarda la posición y el progreso de la zona; al morir se reaparece aquí.

const GROUP := &"checkpoints"
const ACTIVE_COLOR := Color(0.45, 0.95, 1.0)
const IDLE_COLOR := Color(0.5, 0.55, 0.7)

var is_active: bool = false

var _light: GlowLight
var _time: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	z_index = -1
	collision_layer = 1
	collision_mask = 7 # World, PlayerBody y EnemyBody (hay robots en la capa 1)

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14.0, 26.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -13.0)
	add_child(shape)

	_light = GlowLight.create(IDLE_COLOR, 28.0, 0.4)
	_light.position = Vector2(0.0, -18.0)
	add_child(_light)
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	if is_active:
		_time += delta
		queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and body.visible:
		save()
		return
	# Un cuerpo controlado por el jugador también guarda
	var fsm := body.get_node_or_null("StateMachine") as StateMachine
	if fsm and (fsm.current_state is PossessedState or fsm.current_state is TurretPossessedState):
		save()


## Guarda la partida en este punto.
func save() -> void:
	var first_time := not is_active
	for node in get_tree().get_nodes_in_group(GROUP):
		(node as Checkpoint).set_active(node == self)
	# Se reaparece de pie sobre el suelo del punto de guardado
	ZoneState.save(self, global_position + Vector2(0.0, -12.0))
	if first_time:
		ParticleFX.burst(self, ParticleFX.Kind.EJECT, global_position + Vector2(0.0, -18.0), Vector2.ZERO, ACTIVE_COLOR)
		Sfx.play(self, Sfx.Id.CHECKPOINT, global_position)
		GlowLight.flash(self, global_position + Vector2(0.0, -18.0), ACTIVE_COLOR, 90.0, 0.4)


func set_active(value: bool) -> void:
	is_active = value
	_light.color = ACTIVE_COLOR if value else IDLE_COLOR
	_light.energy = 0.9 if value else 0.4
	_light.radius = 46.0 if value else 28.0
	queue_redraw()


func _draw() -> void:
	var color := ACTIVE_COLOR if is_active else IDLE_COLOR
	# Baliza: base, mástil y cabeza (el origen del nodo es el suelo)
	draw_rect(Rect2(-6.0, -3.0, 12.0, 3.0), Color(0.13, 0.14, 0.22))
	draw_rect(Rect2(-1.0, -16.0, 2.0, 13.0), Color(0.3, 0.33, 0.48))
	var bob := sin(_time * 3.0) * 1.5 if is_active else 0.0
	draw_rect(Rect2(-3.0, -23.0 + bob, 6.0, 6.0), Color(0.13, 0.14, 0.22))
	draw_rect(Rect2(-2.0, -22.0 + bob, 4.0, 4.0), color)
