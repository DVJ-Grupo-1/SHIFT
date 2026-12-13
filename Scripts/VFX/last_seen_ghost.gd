class_name LastSeenGhost
extends Sprite2D
## Silueta que queda donde los enemigos vieron al jugador por última vez.
## Hay una sola por escena; se crea la primera vez que hace falta.

const GROUP := &"last_seen_ghost"
const TINT := Color(0.55, 0.85, 1.0, 0.45)

const _SHADER_CODE := "
shader_type canvas_item;
render_mode unshaded;
uniform vec4 tint : source_color = vec4(1.0);
void fragment() {
	// Color plano con la forma del sprite: una silueta, no una copia del personaje
	COLOR = vec4(tint.rgb, texture(TEXTURE, UV).a * tint.a * COLOR.a);
}
"

static var _shader: Shader

## Identificador de quién la mostró (para que solo él la retire al rendirse).
var shown_by: int = 0
var _tween: Tween


## Coloca la silueta en [param pos] con la pose actual de [param player].
static func show_at(context: Node, player: Node2D, pos: Vector2, shown_by_id: int = 0) -> void:
	var ghost := _get_or_create(context)
	if ghost == null or not is_instance_valid(player):
		return

	var sprite := _find_sprite(player)
	if sprite and sprite.sprite_frames:
		ghost.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		ghost.flip_h = sprite.flip_h
		ghost.offset = sprite.offset
		ghost.centered = sprite.centered
		ghost.global_scale = sprite.global_scale
		ghost.global_position = pos + (sprite.global_position - player.global_position)
	else:
		ghost.global_position = pos

	ghost.shown_by = shown_by_id
	ghost._appear()


## Desvanece la silueta. Con [param shown_by_id] solo la retira quien la mostró.
static func clear(context: Node, shown_by_id: int = 0) -> void:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return
	var ghost := context.get_tree().get_first_node_in_group(GROUP) as LastSeenGhost
	if ghost == null or not ghost.visible:
		return
	if shown_by_id != 0 and ghost.shown_by != shown_by_id:
		return
	ghost._vanish()


static func _get_or_create(context: Node) -> LastSeenGhost:
	if not is_instance_valid(context) or not context.is_inside_tree():
		return null
	var tree := context.get_tree()
	var ghost := tree.get_first_node_in_group(GROUP) as LastSeenGhost
	if ghost:
		return ghost
	ghost = LastSeenGhost.new()
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	host.add_child(ghost)
	return ghost


static func _find_sprite(player: Node) -> AnimatedSprite2D:
	for child in player.get_children():
		if child is AnimatedSprite2D:
			return child
	return null


func _ready() -> void:
	add_to_group(GROUP)
	visible = false
	z_index = ParticleFX.Z_INDEX - 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _shader == null:
		_shader = Shader.new()
		_shader.code = _SHADER_CODE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = _shader
	shader_material.set_shader_parameter("tint", TINT)
	material = shader_material


func _appear() -> void:
	_kill_tween()
	visible = true
	modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 1.0, 0.15)
	# Pulso lento mientras siga ahí
	_tween.tween_property(self, "modulate:a", 0.55, 0.6).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(self, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	_tween.set_loops()


func _vanish() -> void:
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.3)
	_tween.tween_callback(hide)


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null
