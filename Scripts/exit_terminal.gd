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

const READY_COLOR := Color(0.35, 1.0, 0.6)
const LOCKED_COLOR := Color(1.0, 0.35, 0.3)

const _OUTLINE_SHADER := "
shader_type canvas_item;
render_mode unshaded;
uniform vec4 outline_color : source_color = vec4(0.35, 1.0, 0.6, 1.0);
uniform float width = 1.0;
uniform float pulse_speed = 4.0;
void fragment() {
	vec4 base = texture(TEXTURE, UV);
	// Hay contorno donde el píxel es transparente pero algún vecino no lo es
	float around = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			around = max(around, texture(TEXTURE, UV + vec2(float(x), float(y)) * TEXTURE_PIXEL_SIZE * width).a);
		}
	}
	float pulse = 0.65 + 0.35 * sin(TIME * pulse_speed);
	vec4 outline = vec4(outline_color.rgb, outline_color.a * pulse * around * (1.0 - base.a));
	COLOR = mix(outline, base, base.a);
	COLOR.a = max(base.a, outline.a);
}
"

## Se desbloquea cuando quedan como mucho estos enemigos vivos (0 = hay que eliminarlos a todos).
@export var enemies_allowed: int = 0
## Escena a la que se pasa al completar el nivel. Vacío = se reinicia el nivel actual.
@export_file("*.tscn") var next_level: String = ""
## Segundos entre entrar en la terminal y el cambio de nivel.
@export var exit_delay: float = 1.2

var is_unlocked: bool = false
var is_completed: bool = false

var _sprite: AnimatedSprite2D
var _counter: Label
var _light: GlowLight
var _swirl: CPUParticles2D
var _check_timer: float = 0.0


func _ready() -> void:
	_build_sprite()
	_build_counter()
	_set_unlocked(false, true)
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


func _refresh() -> void:
	var remaining := maxi(enemies_alive() - enemies_allowed, 0)
	_counter.text = str(remaining)
	if remaining == 0 and not is_unlocked:
		_set_unlocked(true)


func _set_unlocked(value: bool, silent: bool = false) -> void:
	is_unlocked = value
	_counter.visible = not value
	_sprite.material = _outline_material() if value else null
	_sprite.modulate = Color.WHITE if value else Color(0.55, 0.55, 0.6)
	if value:
		_sprite.play("on")
	else:
		_sprite.stop()
		_sprite.frame = 0

	if value and _light == null:
		_light = GlowLight.create(READY_COLOR, 70.0, 1.0)
		_light.position = Vector2(0.0, -28.0)
		add_child(_light)
		_swirl = ParticleFX.emitter(ParticleFX.Kind.PORTAL, READY_COLOR)
		_swirl.emission_sphere_radius = 22.0
		_swirl.local_coords = true
		_swirl.position = Vector2(0.0, -26.0)
		add_child(_swirl)

	if value and not silent:
		ParticleFX.burst(self, ParticleFX.Kind.EJECT, _sprite.global_position, Vector2.ZERO, READY_COLOR)
		GlowLight.flash(self, _sprite.global_position, READY_COLOR, 160.0, 0.5)
		unlocked.emit()


func _complete(player: Node2D) -> void:
	is_completed = true
	level_completed.emit()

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

	_fade_and_change_level()


func _fade_and_change_level() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var fade := ColorRect.new()
	fade.color = Color(0.0, 0.0, 0.0, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)

	var tween := create_tween()
	tween.tween_interval(exit_delay * 0.4)
	tween.tween_property(fade, "color:a", 1.0, exit_delay * 0.6)
	await tween.finished
	if not is_inside_tree():
		return
	Engine.time_scale = 1.0
	if next_level.is_empty():
		get_tree().reload_current_scene()
	else:
		get_tree().change_scene_to_file(next_level)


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

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = frames
	_sprite.animation = &"on"
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# El origen del nodo queda en la base: se coloca apoyándolo en el suelo
	_sprite.position = Vector2(0.0, -FRAME_REGION.size.y * 0.5)
	add_child(_sprite)


func _build_counter() -> void:
	_counter = Label.new()
	_counter.add_theme_font_size_override("font_size", 8)
	_counter.add_theme_color_override("font_color", LOCKED_COLOR)
	_counter.add_theme_color_override("font_outline_color", Color.BLACK)
	_counter.add_theme_constant_override("outline_size", 3)
	_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_counter.size = Vector2(32.0, 12.0)
	_counter.position = Vector2(-16.0, -FRAME_REGION.size.y - 12.0)
	_counter.z_index = ParticleFX.Z_INDEX
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_counter.material = unshaded
	add_child(_counter)


func _outline_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = _OUTLINE_SHADER
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	shader_material.set_shader_parameter("outline_color", READY_COLOR)
	return shader_material
