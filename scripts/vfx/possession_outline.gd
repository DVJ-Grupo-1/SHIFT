class_name PossessionOutline
extends Sprite2D
## Contorno que rodea a un enemigo mientras el jugador apunta el salto de
## posesión (tiempo ralentizado): azul si se le puede poseer, rojo si no.
##
## Es una copia del sprite del enemigo, colgada de él, que solo pinta el borde
## de su silueta y sin iluminación (se lee igual en una sala a oscuras). No
## toca el material del sprite original.

const GROUP := &"possession_outlines"
const ALLOWED_COLOR := Color(0.3, 0.75, 1.0)
const BLOCKED_COLOR := Color(1.0, 0.25, 0.2)
## Último enemigo de la sala: salir de él lo detona.
const FINISHER_COLOR := Color(1.0, 0.8, 0.25)
## Contornos fijos del último enemigo (no se borran al soltar el apuntado).
const LAST_GROUP := &"last_enemy_outlines"

const SHADER_CODE := "
shader_type canvas_item;
render_mode unshaded;

uniform vec4 outline_color : source_color = vec4(0.3, 0.75, 1.0, 1.0);
// Grosor en texels de la textura (más de 1 si el sprite se dibuja reducido)
uniform float thickness = 1.0;

void fragment() {
	vec2 step_uv = TEXTURE_PIXEL_SIZE * thickness;
	float own = texture(TEXTURE, UV).a;
	float around = 0.0;
	around = max(around, texture(TEXTURE, UV + vec2(step_uv.x, 0.0)).a);
	around = max(around, texture(TEXTURE, UV - vec2(step_uv.x, 0.0)).a);
	around = max(around, texture(TEXTURE, UV + vec2(0.0, step_uv.y)).a);
	around = max(around, texture(TEXTURE, UV - vec2(0.0, step_uv.y)).a);
	around = max(around, texture(TEXTURE, UV + step_uv).a);
	around = max(around, texture(TEXTURE, UV - step_uv).a);
	around = max(around, texture(TEXTURE, UV + vec2(step_uv.x, -step_uv.y)).a);
	around = max(around, texture(TEXTURE, UV + vec2(-step_uv.x, step_uv.y)).a);
	// Solo el borde: píxeles vacíos pegados a la silueta
	float edge = step(0.5, around) * (1.0 - step(0.5, own));
	COLOR = vec4(outline_color.rgb, outline_color.a * edge);
}
"

static var _shader: Shader

## Sprite del enemigo al que sigue.
var source: Node2D
## Late despacio (el contorno fijo del último enemigo).
var pulse: bool = false
var _time: float = 0.0


## Pone contorno a todos los enemigos vivos según si [param possession] puede poseerlos.
static func show_all(possession: PossessionComponent) -> void:
	clear_all(possession)
	var enemies := Enemies.alive(possession)
	for enemy in enemies:
		var color := ALLOWED_COLOR if possession.can_possess(enemy) else BLOCKED_COLOR
		if color == ALLOWED_COLOR and enemies.size() == 1 and possession.last_enemy_rule():
			color = FINISHER_COLOR
		for child in enemy.get_children():
			if (child is AnimatedSprite2D or child is Sprite2D) and (child as CanvasItem).visible:
				_attach(child, color)
	# Los enchufes también se poseen: rojo mientras están en espera
	for node in possession.get_tree().get_nodes_in_group(PowerSocket.GROUP):
		var socket := node as PowerSocket
		if socket == null or socket.is_occupied() or socket.outline_source() == null:
			continue
		_attach(socket.outline_source(), ALLOWED_COLOR if socket.can_enter() else BLOCKED_COLOR)


static func clear_all(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	for node in context.get_tree().get_nodes_in_group(GROUP):
		node.queue_free()


## Deja marcado de forma fija al último enemigo vivo: contorno ámbar que late.
static func mark_last(context: Node) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	for node in context.get_tree().get_nodes_in_group(LAST_GROUP):
		node.queue_free()
	var enemies := Enemies.alive(context)
	if enemies.size() != 1:
		return
	for child in enemies[0].get_children():
		if (child is AnimatedSprite2D or child is Sprite2D) and (child as CanvasItem).visible:
			_attach(child, FINISHER_COLOR, LAST_GROUP).pulse = true


static func _attach(sprite: Node2D, color: Color, group: StringName = GROUP) -> PossessionOutline:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	var outline := PossessionOutline.new()
	outline.source = sprite
	var shader_material := ShaderMaterial.new()
	shader_material.shader = _shader
	shader_material.set_shader_parameter(&"outline_color", color)
	# Un sprite dibujado a mitad de tamaño necesita el doble de texels de borde
	var drawn_scale := maxf(absf(sprite.global_scale.x), 0.01)
	shader_material.set_shader_parameter(&"thickness", maxf(roundf(1.0 / drawn_scale), 1.0))
	outline.material = shader_material
	outline.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	outline.z_index = 1
	outline.add_to_group(group)
	sprite.add_child(outline)
	outline._sync()
	return outline


func _process(delta: float) -> void:
	_sync()
	if pulse:
		_time += delta
		modulate.a = 0.55 + 0.45 * sin(_time * 5.0)


## Copia el fotograma y el volteo actuales del sprite original.
func _sync() -> void:
	var animated := source as AnimatedSprite2D
	if animated:
		if animated.sprite_frames and animated.sprite_frames.has_animation(animated.animation):
			texture = animated.sprite_frames.get_frame_texture(animated.animation, animated.frame)
		centered = animated.centered
		offset = animated.offset
		flip_h = animated.flip_h
		flip_v = animated.flip_v
		return
	var plain := source as Sprite2D
	if plain:
		texture = plain.texture
		centered = plain.centered
		offset = plain.offset
		flip_h = plain.flip_h
		flip_v = plain.flip_v
		region_enabled = plain.region_enabled
		region_rect = plain.region_rect
		hframes = plain.hframes
		vframes = plain.vframes
		frame = plain.frame
