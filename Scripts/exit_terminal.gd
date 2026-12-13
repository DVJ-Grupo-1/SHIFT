class_name ExitTerminal
extends Area2D
## Terminal de salida del nivel. Está bloqueada hasta que quedan como mucho
## [member enemies_allowed] enemigos vivos; entonces se enciende con un contorno
## brillante y el jugador puede poseerla con el salto de posesión para terminar
## el nivel y pasar al siguiente.

signal unlocked
signal level_completed

const ATLAS := preload("res://Art/tileset3/animetedobjects.png")
## Primer fotograma del quiosco en el atlas; los demás van a su derecha.
const FRAME_REGION := Rect2(256.0, 96.0, 32.0, 48.0)
const FRAME_COUNT := 4
## Fila del fotograma donde acaba el dibujo (por debajo hay píxeles vacíos):
## se usa para que la base del quiosco pise exactamente el suelo.
const OPAQUE_BOTTOM := 42.0
const OPAQUE_TOP := 8.0
## Altura visible del quiosco.
const HEIGHT := OPAQUE_BOTTOM - OPAQUE_TOP

const READY_COLOR := Color(0.35, 1.0, 0.6)
const LOCKED_COLOR := Color(1.0, 0.35, 0.3)

## Solo dibuja el contorno (el quiosco en sí lo pinta otro sprite, que sí recibe
## la luz del nivel). Sin iluminación, para que el aviso se vea a oscuras.
const _OUTLINE_SHADER := "
shader_type canvas_item;
render_mode unshaded;
uniform vec4 outline_color : source_color = vec4(0.35, 1.0, 0.6, 1.0);
uniform float width = 1.0;
uniform float pulse_speed = 4.0;
void fragment() {
	float inside = texture(TEXTURE, UV).a;
	// Hay contorno donde el píxel es transparente pero algún vecino no lo es
	float around = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			around = max(around, texture(TEXTURE, UV + vec2(float(x), float(y)) * TEXTURE_PIXEL_SIZE * width).a);
		}
	}
	float pulse = 0.65 + 0.35 * sin(TIME * pulse_speed);
	COLOR = vec4(outline_color.rgb, outline_color.a * pulse * around * (1.0 - inside));
}
"

enum UnlockMode {
	ENEMIES, ## Cuando quedan como mucho [member enemies_allowed] enemigos vivos
	NODES,   ## Cuando están activados todos los HackNode de la zona
}

@export var unlock_mode: UnlockMode = UnlockMode.ENEMIES
## Se desbloquea cuando quedan como mucho estos enemigos vivos (0 = hay que eliminarlos a todos).
@export var enemies_allowed: int = 0
## Normalmente se deja vacío: el siguiente nivel sale de la lista de
## Niveles/secuencia_niveles.tres. Rellénalo solo para saltarte esa lista.
@export_file("*.tscn") var next_level: String = ""
## Segundos entre entrar en la terminal y el inicio de la transición.
@export var exit_delay: float = 0.45
## Al empezar baja hasta apoyarse en el suelo que tenga debajo (hasta 64 px).
@export var snap_to_floor: bool = true

var is_unlocked: bool = false
var is_completed: bool = false

var _sprite: AnimatedSprite2D
var _outline: AnimatedSprite2D
var _counter: PixelNumber
var _light: GlowLight
var _swirl: CPUParticles2D
var _check_timer: float = 0.0


func _ready() -> void:
	# Detrás de los personajes y delante de los tiles: es parte del escenario
	z_index = -1
	_build_base()
	_build_sprite()
	_build_counter()
	_set_unlocked(false, true)
	if snap_to_floor:
		_snap_to_floor.call_deferred()
	# Los enemigos terminan de entrar en el árbol tras este _ready
	_refresh.call_deferred()


func _physics_process(delta: float) -> void:
	if is_completed:
		return
	_check_timer -= delta
	if _check_timer <= 0.0:
		_check_timer = 0.25
		_refresh()


## Enemigos vivos en el nivel (el huésped que controla el jugador también cuenta).
func enemies_alive() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(VisionNode.GROUP):
		var health := node.get_parent().get_node_or_null("HealthComponent") as HealthComponent
		if health == null or not health.is_dead:
			count += 1
	return count


## El jugador intenta entrar con el salto de posesión. Devuelve true si la terminal lo acepta.
func try_enter(player: Node2D) -> bool:
	if is_completed:
		return false
	if not is_unlocked:
		# Bloqueada: rechazo visible, el salto sigue de largo
		ParticleFX.burst(self, ParticleFX.Kind.HIT, _sprite.global_position, Vector2.UP, LOCKED_COLOR)
		return false
	_complete(player)
	return true


## Lo que falta para desbloquearla: enemigos por eliminar o nodos por activar.
func remaining() -> int:
	if unlock_mode == UnlockMode.NODES:
		return HackNode.total(self) - HackNode.active_count(self)
	return maxi(enemies_alive() - enemies_allowed, 0)


## Texto del objetivo para el HUD.
func objective_text() -> String:
	if is_unlocked:
		return "TERMINAL ABIERTA"
	if unlock_mode == UnlockMode.NODES:
		return "Nodos: %d/%d" % [HackNode.active_count(self), HackNode.total(self)]
	return "Enemigos por eliminar: %d" % remaining()


func _refresh() -> void:
	var left := remaining()
	_counter.text = str(left)
	if left == 0 and not is_unlocked:
		_set_unlocked(true)


func _set_unlocked(value: bool, silent: bool = false) -> void:
	is_unlocked = value
	_counter.visible = not value
	# Apagada: pantalla fija y atenuada. Encendida: animada, con contorno y luz propia.
	_outline.visible = value
	_sprite.modulate = Color.WHITE if value else Color(0.55, 0.55, 0.6)
	for sprite in [_sprite, _outline]:
		if value:
			sprite.play("on")
		else:
			sprite.stop()
			sprite.frame = 0

	if value and _light == null:
		_light = GlowLight.create(READY_COLOR, 70.0, 1.0)
		_light.position = Vector2(0.0, -HEIGHT * 0.75) # a la altura de la pantalla
		add_child(_light)
		_swirl = ParticleFX.emitter(ParticleFX.Kind.PORTAL, READY_COLOR)
		_swirl.emission_sphere_radius = 22.0
		_swirl.local_coords = true
		_swirl.position = Vector2(0.0, -HEIGHT * 0.6)
		add_child(_swirl)

	if value and not silent:
		ParticleFX.burst(self, ParticleFX.Kind.EJECT, _sprite.global_position, Vector2.ZERO, READY_COLOR)
		GlowLight.flash(self, _sprite.global_position, READY_COLOR, 160.0, 0.5)
		unlocked.emit()


func _complete(player: Node2D) -> void:
	is_completed = true
	level_completed.emit()
	# La zona está superada: la próxima vez empieza de cero
	if get_tree().current_scene:
		ZoneState.clear(get_tree().current_scene.scene_file_path)

	# El jugador desaparece dentro de la terminal y deja de poder actuar o recibir daño
	var fsm := player.get_node_or_null("StateMachine") as StateMachine
	if fsm:
		fsm.halt()
	player.visible = false
	player.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)

	ParticleFX.burst(self, ParticleFX.Kind.POSSESS, _sprite.global_position, Vector2.ZERO, READY_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.EXPLOSION, _sprite.global_position, Vector2.UP, READY_COLOR)
	GlowLight.flash(self, _sprite.global_position, READY_COLOR, 220.0, 0.6)
	AlertDirector.shake_camera(self, 4.0)

	_change_level()


## Nivel al que lleva esta terminal: el indicado a mano en [member next_level] o,
## si está vacío, el siguiente de la secuencia del juego. Sin ninguno, se repite el actual.
func target_level() -> String:
	if not next_level.is_empty():
		return next_level
	var current := get_tree().current_scene.scene_file_path if get_tree().current_scene else ""
	var sequence := LevelSequence.load_default()
	var following := sequence.next_after(current) if sequence else ""
	return following if not following.is_empty() else current


func _change_level() -> void:
	# Un instante para ver cómo la terminal absorbe al jugador antes de la transición
	await get_tree().create_timer(exit_delay).timeout
	if not is_inside_tree():
		return
	var target := target_level()
	if target.is_empty():
		get_tree().reload_current_scene()
	else:
		LevelTransition.go(self, target, _sprite.global_position, READY_COLOR)


## Sombra de contacto y placa de anclaje: lo que hace que el quiosco se lea
## atornillado al suelo y no flotando.
func _build_base() -> void:
	var shadow := Polygon2D.new()
	var points := PackedVector2Array()
	for i in 14:
		var angle := TAU * i / 14.0
		points.append(Vector2(cos(angle) * 13.0, sin(angle) * 2.5))
	shadow.polygon = points
	shadow.color = Color(0.0, 0.0, 0.0, 0.45)
	add_child(shadow)

	var plate := Polygon2D.new()
	plate.polygon = PackedVector2Array([Vector2(-11.0, -2.0), Vector2(11.0, -2.0), Vector2(13.0, 0.0), Vector2(-13.0, 0.0)])
	plate.color = Color(0.16, 0.17, 0.26)
	add_child(plate)
	var trim := Polygon2D.new()
	trim.polygon = PackedVector2Array([Vector2(-11.0, -2.0), Vector2(11.0, -2.0), Vector2(11.0, -1.0), Vector2(-11.0, -1.0)])
	trim.color = Color(0.35, 0.4, 0.55)
	add_child(trim)


func _build_sprite() -> void:
	var frames := SpriteFrames.new()
	frames.add_animation(&"on")
	frames.set_animation_speed(&"on", 6.0)
	frames.set_animation_loop(&"on", true)
	for i in FRAME_COUNT:
		var frame := AtlasTexture.new()
		frame.atlas = ATLAS
		frame.region = Rect2(FRAME_REGION.position + Vector2(FRAME_REGION.size.x * i, 0.0), FRAME_REGION.size)
		frames.add_frame(&"on", frame)

	# El origen del nodo es el suelo: se sube el sprite lo justo para que el
	# último píxel dibujado del quiosco quede apoyado en él.
	var sprite_position := Vector2(0.0, FRAME_REGION.size.y * 0.5 - OPAQUE_BOTTOM)

	# Contorno (detrás): solo visible con la terminal desbloqueada
	_outline = AnimatedSprite2D.new()
	_outline.sprite_frames = frames
	_outline.animation = &"on"
	_outline.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_outline.position = sprite_position
	_outline.material = _outline_material()
	_outline.visible = false
	add_child(_outline)

	# El quiosco: recibe la luz y las sombras del nivel como cualquier otro objeto
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.animation = &"on"
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.position = sprite_position
	add_child(_sprite)


## Baja la terminal hasta el suelo que tenga debajo, para que no haga falta
## colocarla al píxel en el editor.
func _snap_to_floor() -> void:
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var from := global_position + Vector2(0.0, -8.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 72.0), 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position.y = hit["position"].y


func _build_counter() -> void:
	_counter = PixelNumber.new()
	_counter.color = LOCKED_COLOR
	_counter.position = Vector2(0.0, -HEIGHT - 4.0)
	_counter.z_index = ParticleFX.Z_INDEX
	add_child(_counter)


func _outline_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = _OUTLINE_SHADER
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	shader_material.set_shader_parameter("outline_color", READY_COLOR)
	return shader_material
