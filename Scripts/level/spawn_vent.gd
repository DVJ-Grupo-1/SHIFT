class_name SpawnVent
extends Node2D
## Rejilla de ventilación en la que empieza escondido el virus. Mientras no te
## mueves solo se ven dos ojos brillando tras los barrotes; con la primera
## acción la rejilla salta por los aires y el virus sale de un brinco.
##
## Se crea sola alrededor del jugador ([method ensure]); no hay que colocarla.

const GROUP := &"spawn_vent"
const SIZE := Vector2(28, 28)
const FRAME_COLOR := Color(0.42, 0.47, 0.58)
const SLAT_COLOR := Color(0.62, 0.68, 0.8)
const SLATS := 5
const EYE_COLOR := Color(0.45, 0.95, 1.0)

var _player: Node2D
var _grate: Node2D
var _eyes: Array[Polygon2D] = []
var _light: GlowLight
var _hum: CPUParticles2D
var _time: float = 0.0
var _blink_in: float = 1.5
var _rattle_in: float = 2.5
var _opened: bool = false


## Esconde a [param player] en una rejilla colocada donde está ahora.
static func ensure(player: Node2D) -> SpawnVent:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return null
	var existing := player.get_tree().get_first_node_in_group(GROUP) as SpawnVent
	if existing:
		return existing
	var vent := SpawnVent.new()
	vent.name = "RejillaInicio"
	vent._player = player
	player.get_parent().add_child(vent)
	return vent


## ¿Sigue el jugador escondido en la rejilla?
static func is_hiding(context: Node) -> bool:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return false
	var vent := context.get_tree().get_first_node_in_group(GROUP) as SpawnVent
	return vent != null and not vent._opened


func _ready() -> void:
	add_to_group(GROUP)
	# El nivel arranca en pausa: la rejilla tiene que seguir viva para animarse
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = _player.z_index - 1
	var body := _player as CharacterBody2D
	var feet_y := TileHazards.body_rect(body).end.y if body else _player.global_position.y + 8.0
	global_position = Vector2(_player.global_position.x, feet_y - SIZE.y * 0.5)

	# Hueco oscuro del conducto
	var hole := Polygon2D.new()
	hole.polygon = _rect_points(SIZE - Vector2(2, 2))
	hole.color = Color(0.02, 0.02, 0.05)
	add_child(hole)

	# Los ojos del virus, dentro
	for side: float in [-1.0, 1.0]:
		var eye := Polygon2D.new()
		eye.polygon = _rect_points(Vector2(3, 3))
		eye.color = EYE_COLOR
		eye.position = Vector2(side * 4.0, 2.0)
		add_child(eye)
		_eyes.append(eye)

	_light = GlowLight.create(EYE_COLOR, 34.0, 0.7)
	add_child(_light)

	_grate = _build_grate()
	add_child(_grate)

	# Motas que se escapan entre los barrotes
	_hum = ParticleFX.emitter(ParticleFX.Kind.AURA, EYE_COLOR)
	_hum.amount = 5
	add_child(_hum)

	_player.visible = false


func _process(delta: float) -> void:
	if _opened:
		return
	if not is_instance_valid(_player):
		queue_free()
		return
	_time += delta

	# Los ojos siguen un poco al cursor, parpadean y la luz late
	var look := (get_global_mouse_position() - global_position).limit_length(60.0) / 60.0
	for i in _eyes.size():
		_eyes[i].position = Vector2((i * 2 - 1) * 4.0 + look.x * 2.5, 2.0 + look.y * 1.5)
	_blink_in -= delta
	var blinking := _blink_in < 0.0
	for eye in _eyes:
		eye.scale.y = 0.15 if blinking else 1.0
	if _blink_in < -0.12:
		_blink_in = randf_range(1.2, 3.5)
	_light.energy = 0.55 + 0.25 * sin(_time * 3.0)

	# De vez en cuando la rejilla tiembla: hay algo dentro con ganas de salir
	_rattle_in -= delta
	if _rattle_in <= 0.0:
		_rattle_in = randf_range(2.0, 4.0)
		var tween := create_tween()
		for i in 6:
			tween.tween_property(_grate, "position", Vector2(randf_range(-1.5, 1.5), randf_range(-1.0, 1.0)), 0.04)
		tween.tween_property(_grate, "position", Vector2.ZERO, 0.04)
		ParticleFX.burst(self, ParticleFX.Kind.DUST, global_position + Vector2(0, SIZE.y * 0.5))

	if _should_open():
		_open()


func _should_open() -> bool:
	var flow := get_tree().get_first_node_in_group(LevelFlow.GROUP) as LevelFlow
	if flow == null:
		return false
	# En un nivel: cuando arranca. En el lobby (que no se congela): con la primera acción.
	if flow.phase == LevelFlow.Phase.WAITING:
		return false
	var scene := get_tree().current_scene
	if scene == null or not scene.is_in_group(LevelFlow.LOBBY_GROUP):
		return true
	for action in LevelFlow.START_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			return true
	# Si lo han movido de sitio (un portal, la vuelta de un nivel), también sale
	return _player.global_position.distance_to(global_position) > 24.0


func _open() -> void:
	_opened = true
	_player.visible = true
	for eye in _eyes:
		eye.visible = false
	_hum.emitting = false

	# La rejilla sale despedida dando vueltas y se desvanece
	var side := 1.0 if randf() < 0.5 else -1.0
	var fly := create_tween().set_parallel(true)
	fly.tween_property(_grate, "position", Vector2(side * 46.0, -30.0), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fly.tween_property(_grate, "rotation", side * TAU * 1.5, 0.55)
	fly.tween_property(_grate, "modulate:a", 0.0, 0.25).set_delay(0.3)
	fly.chain().tween_callback(_grate.queue_free)

	ParticleFX.burst(self, ParticleFX.Kind.EJECT, global_position, Vector2.UP, EYE_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.HIT, global_position, Vector2.UP, ParticleFX.NEUTRAL_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.DUST, global_position + Vector2(0, SIZE.y * 0.5))
	GlowLight.flash(self, global_position, EYE_COLOR, 90.0, 0.35)
	AlertDirector.shake_camera(self, 4.0)
	create_tween().tween_property(_light, "energy", 0.15, 0.6)

	# El virus sale estirándose, como si se escurriera entre los barrotes
	_player.scale = Vector2(0.35, 1.5)
	var pop := _player.create_tween()
	pop.tween_property(_player, "scale", Vector2(1.2, 0.85), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_player, "scale", Vector2.ONE, 0.12)


## La tapa: un marco con lamas horizontales y un tornillo en cada esquina.
func _build_grate() -> Node2D:
	var grate := Node2D.new()
	var half := SIZE * 0.5
	for side: float in [-1.0, 1.0]:
		grate.add_child(_bar(Vector2(side * (half.x - 1.5), 0.0), Vector2(3.0, SIZE.y), FRAME_COLOR))
		grate.add_child(_bar(Vector2(0.0, side * (half.y - 1.5)), Vector2(SIZE.x, 3.0), FRAME_COLOR))
	for i in SLATS:
		var y := lerpf(-half.y + 6.0, half.y - 6.0, float(i) / (SLATS - 1))
		grate.add_child(_bar(Vector2(0.0, y), Vector2(SIZE.x - 6.0, 2.0), SLAT_COLOR))
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		grate.add_child(_bar(corner * (half - Vector2(1.5, 1.5)), Vector2(2.0, 2.0), Color(0.85, 0.88, 0.95)))
	return grate


func _bar(center: Vector2, size: Vector2, color: Color) -> Polygon2D:
	var bar := Polygon2D.new()
	bar.polygon = _rect_points(size)
	bar.position = center
	bar.color = color
	return bar


func _rect_points(size: Vector2) -> PackedVector2Array:
	var half := size * 0.5
	return PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)])
