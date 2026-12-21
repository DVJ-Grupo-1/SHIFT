class_name SpawnTerminal
extends Node2D
## Terminal de pared en la que empieza escondido el virus. Mientras no te
## mueves solo se le ve el ojo en la pantalla, que parpadea y da algún
## chispazo; con la primera acción la pantalla se sobrecarga y el virus sale
## de ella de un brinco, dejándola apagada.
##
## Se crea sola junto al jugador ([method ensure]); no hay que colocarla.

const GROUP := &"spawn_terminal"
## Hoja propia de la terminal (sale de la pantalla mural de animetedobjects.png):
## fila 0, la terminal con la pantalla a oscuras (4 fotogramas); fila 1, las
## líneas de barrido que pasan por encima del ojo; fila 2, el ojo abierto,
## entornado y cerrado.
const SHEET := preload("res://art/props/terminal/terminal_virus.png")
const FRAMES_ORIGIN := Vector2(0, 0)
const LINES_ORIGIN := Vector2(0, 32)
const EYE_ORIGIN := Vector2(0, 64)
## Centro de la pantalla dentro del fotograma, respecto al centro del sprite.
const SCREEN_CENTER := Vector2(-1.0, 0.0)
const FRAME_SIZE := Vector2(32, 32)
const FRAME_COUNT := 4
const FRAME_TIME := 0.16
## Altura del centro de la pantalla sobre los pies del jugador.
const HEIGHT := 20.0
const EYE_COLOR := Color(0.45, 0.95, 1.0)

var _player: Node2D
var _atlas: AtlasTexture
var _screen: Sprite2D
var _face: Node2D
var _eye: Sprite2D
var _eye_atlas: AtlasTexture
var _pupil: Polygon2D
var _lines: Sprite2D
var _lines_atlas: AtlasTexture
var _light: GlowLight
var _static: CPUParticles2D
var _time: float = 0.0
var _blink_in: float = 1.5
var _glitch_in: float = 2.0
var _opened: bool = false


## Esconde a [param player] en una terminal colocada en la pared, donde está ahora.
static func ensure(player: Node2D) -> SpawnTerminal:
	if not is_instance_valid(player) or not player.is_inside_tree():
		return null
	var existing := player.get_tree().get_first_node_in_group(GROUP) as SpawnTerminal
	if existing:
		return existing
	var terminal := SpawnTerminal.new()
	terminal.name = "TerminalInicio"
	terminal._player = player
	player.get_parent().add_child(terminal)
	return terminal


## ¿Sigue el jugador escondido en la terminal?
static func is_hiding(context: Node) -> bool:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return false
	var terminal := context.get_tree().get_first_node_in_group(GROUP) as SpawnTerminal
	return terminal != null and not terminal._opened


func _ready() -> void:
	add_to_group(GROUP)
	# El nivel arranca en pausa: la terminal tiene que seguir viva para animarse
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = _player.z_index - 1
	var body := _player as CharacterBody2D
	var feet_y := TileHazards.body_rect(body).end.y if body else _player.global_position.y + 8.0
	global_position = Vector2(_player.global_position.x, feet_y - HEIGHT)

	_atlas = AtlasTexture.new()
	_atlas.atlas = SHEET
	_atlas.region = Rect2(FRAMES_ORIGIN, FRAME_SIZE)
	_screen = Sprite2D.new()
	_screen.texture = _atlas
	add_child(_screen)

	# El virus asomado a la pantalla: su ojo, dibujado con los colores de la
	# propia pantalla, y encima las líneas de barrido para que quede dentro
	_face = Node2D.new()
	_face.position = SCREEN_CENTER
	add_child(_face)
	_eye_atlas = AtlasTexture.new()
	_eye_atlas.atlas = SHEET
	_eye_atlas.region = Rect2(EYE_ORIGIN, FRAME_SIZE)
	_eye = Sprite2D.new()
	_eye.texture = _eye_atlas
	_face.add_child(_eye)
	_pupil = Polygon2D.new()
	_pupil.polygon = _rect_points(Vector2(2, 2))
	_pupil.color = Color(0.18, 0.59, 0.69) # el cian apagado del borde inferior del ojo
	_eye.add_child(_pupil)
	_lines_atlas = AtlasTexture.new()
	_lines_atlas.atlas = SHEET
	_lines_atlas.region = Rect2(LINES_ORIGIN, FRAME_SIZE)
	_lines = Sprite2D.new()
	_lines.texture = _lines_atlas
	add_child(_lines)

	_light = GlowLight.create(EYE_COLOR, 40.0, 0.8)
	add_child(_light)

	# Chisporroteo de la pantalla
	_static = ParticleFX.emitter(ParticleFX.Kind.SPARKS, EYE_COLOR)
	_static.amount = 4
	add_child(_static)

	_player.visible = false


func _process(delta: float) -> void:
	if _opened:
		return
	if not is_instance_valid(_player):
		queue_free()
		return
	_time += delta
	var frame_x := (int(_time / FRAME_TIME) % FRAME_COUNT) * FRAME_SIZE.x
	_atlas.region.position.x = FRAMES_ORIGIN.x + frame_x
	_lines_atlas.region.position.x = LINES_ORIGIN.x + frame_x

	# El ojo sigue un poco al cursor, parpadea y la luz late
	var look := (get_global_mouse_position() - global_position).limit_length(60.0) / 60.0
	_eye.position = Vector2(look.x * 2.0, look.y).round()
	_pupil.position = Vector2(look.x * 2.0, look.y * 1.5).round()
	_blink_in -= delta
	# Parpadeo: entornado, cerrado, entornado
	var eye_frame := 0
	if _blink_in < 0.0:
		eye_frame = 2 if _blink_in < -0.04 and _blink_in > -0.08 else 1
	_eye_atlas.region.position.x = EYE_ORIGIN.x + eye_frame * FRAME_SIZE.x
	_pupil.visible = eye_frame == 0
	if _blink_in < -0.12:
		_blink_in = randf_range(1.2, 3.5)
	_light.energy = 0.6 + 0.25 * sin(_time * 3.0)

	# De vez en cuando la imagen se descuadra: hay algo dentro con ganas de salir
	_glitch_in -= delta
	if _glitch_in <= 0.0:
		_glitch_in = randf_range(1.8, 3.8)
		var tween := create_tween()
		for i in 5:
			tween.tween_property(_face, "position", SCREEN_CENTER + Vector2(randf_range(-2.0, 2.0), 0.0), 0.03)
			tween.parallel().tween_property(_screen, "modulate", Color(1.6, 1.8, 2.0) if i % 2 == 0 else Color.WHITE, 0.03)
		tween.tween_property(_face, "position", SCREEN_CENTER, 0.03)
		tween.parallel().tween_property(_screen, "modulate", Color.WHITE, 0.03)
		ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, global_position, Vector2.ZERO, EYE_COLOR)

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
	return absf(_player.global_position.x - global_position.x) > 24.0


func _open() -> void:
	_opened = true
	_player.visible = true
	_face.visible = false
	_static.emitting = false

	# La pantalla se sobrecarga, parpadea y se queda apagada
	var off := Color(0.3, 0.32, 0.4)
	var burn := create_tween()
	burn.tween_property(_screen, "modulate", Color(2.5, 2.8, 3.0), 0.05)
	for i in 3:
		burn.tween_property(_screen, "modulate", off, 0.05)
		burn.tween_property(_screen, "modulate", Color(1.4, 1.6, 1.8), 0.05)
	burn.tween_property(_screen, "modulate", off, 0.2)
	create_tween().tween_property(_light, "energy", 0.0, 0.7)

	ParticleFX.burst(self, ParticleFX.Kind.EJECT, global_position, Vector2.DOWN, EYE_COLOR)
	Sfx.play(self, Sfx.Id.SPAWN, global_position)
	ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, global_position, Vector2.ZERO, EYE_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.HIT, global_position, Vector2.UP, ParticleFX.NEUTRAL_COLOR)
	GlowLight.flash(self, global_position, EYE_COLOR, 90.0, 0.35)
	AlertDirector.shake_camera(self, 4.0)

	# El virus se descarga de la pantalla bit a bit...
	if _player is Prota and (_player as Prota).swarm:
		(_player as Prota).emerge_from(global_position)
		return
	# ...o, si no es un enjambre, sale estirándose
	_player.scale = Vector2(0.35, 1.5)
	var pop := _player.create_tween()
	pop.tween_property(_player, "scale", Vector2(1.2, 0.85), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_player, "scale", Vector2.ONE, 0.12)


func _rect_points(size: Vector2) -> PackedVector2Array:
	var half := size * 0.5
	return PackedVector2Array([Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y), Vector2(-half.x, half.y)])
