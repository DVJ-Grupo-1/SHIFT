class_name PistonTrap
extends Node2D
## Pistón aplastador (art/tilesets/objects/animetedobjects.png). Cuelga del techo: su
## origen es el centro de su parte de arriba y baja 64 px (4 tiles). Avisa con
## un temblor, cae de golpe, se queda abajo un momento y sube despacio.
##
## Daña a quien pille debajo, sea el jugador o un robot. Con [member damage] a 0
## no hace daño: solo te deja chafado un rato.

const SHEET := preload("res://art/tilesets/objects/animetedobjects.png")
const FRAME_SIZE := Vector2(32, 64)
const FRAMES_ORIGIN := Vector2(0, 96)
## Altura (px desde arriba) a la que queda la base de la cabeza en cada fotograma.
const HEAD_BOTTOM: Array[float] = [31.0, 53.0, 63.0, 63.0, 63.0, 53.0, 43.0, 33.0]
const HEAD_HEIGHT := 24.0
const HALF_WIDTH := 13.0
## Medio ancho del brazo, más fino que la cabeza (en el dibujo mide 18 px).
const ARM_HALF_WIDTH := 8.0
const COLOR := Color(1.0, 0.5, 0.2)

enum Phase { REST, WARN, SLAM, DOWN, RISE }

@export var damage: float = 40.0
## Segundos arriba entre golpe y golpe.
@export var rest_time: float = 1.6
## Segundos de aviso (temblor y chispas) antes de caer.
@export var warn_time: float = 0.45
## Segundos que se queda abajo.
@export var down_time: float = 0.5
## Retraso inicial, para que varios pistones seguidos no caigan a la vez.
@export var start_delay: float = 0.0
## Impulso lateral con el que aparta a quien golpea.
@export var knockback: float = 200.0

var phase: Phase = Phase.REST
var _timer: float = 0.0
var _frame: int = 0
var _sprite: Sprite2D
var _atlas: AtlasTexture
var _sparks: CPUParticles2D
## Cuerpo macizo del pistón: no se puede atravesar. Crece y encoge con la cabeza.
var _solid: StaticBody2D
var _shape: RectangleShape2D
var _collider: CollisionShape2D
var _arm_shape: RectangleShape2D
var _arm_collider: CollisionShape2D
## Cuerpos ya golpeados en esta caída.
var _hit: Dictionary = {}


func _ready() -> void:
	add_to_group(TileHazards.BARRIER_GROUP)
	_atlas = AtlasTexture.new()
	_atlas.atlas = SHEET
	_sprite = Sprite2D.new()
	_sprite.texture = _atlas
	_sprite.centered = false
	_sprite.position = Vector2(-FRAME_SIZE.x * 0.5, 0.0)
	add_child(_sprite)
	_sparks = ParticleFX.emitter(ParticleFX.Kind.SPARKS, COLOR)
	_sparks.position = Vector2(0.0, HEAD_BOTTOM[0])
	_sparks.emitting = false
	add_child(_sparks)
	_solid = StaticBody2D.new()
	_solid.name = "Macizo"
	_solid.collision_layer = 1 # mundo: para el jugador, los robots y las balas
	_solid.collision_mask = 0
	_shape = RectangleShape2D.new()
	_collider = CollisionShape2D.new()
	_collider.shape = _shape
	_solid.add_child(_collider)
	_arm_shape = RectangleShape2D.new()
	_arm_collider = CollisionShape2D.new()
	_arm_collider.shape = _arm_shape
	_solid.add_child(_arm_collider)
	add_child(_solid)
	_set_frame(0)
	_timer = rest_time + start_delay


## Columna que barre el pistón, para que la IA no se pare debajo.
func danger_rect() -> Rect2:
	return Rect2(global_position + Vector2(-HALF_WIDTH, 0.0), Vector2(HALF_WIDTH * 2.0, FRAME_SIZE.y))


func _physics_process(delta: float) -> void:
	_timer -= delta
	match phase:
		Phase.REST:
			if _timer <= 0.0:
				_enter(Phase.WARN, warn_time)
		Phase.WARN:
			_sprite.position.x = -FRAME_SIZE.x * 0.5 + randf_range(-1.0, 1.0)
			if _timer <= 0.0:
				_sprite.position.x = -FRAME_SIZE.x * 0.5
				_hit.clear()
				_enter(Phase.SLAM, 0.09)
		Phase.SLAM:
			_set_frame(1 if _timer > 0.045 else 2)
			_crush()
			if _timer <= 0.0:
				_land()
				_enter(Phase.DOWN, down_time)
		Phase.DOWN:
			_set_frame(2 + int(_timer * 10.0) % 3)
			if _timer > down_time - 0.12:
				_crush()
			if _timer <= 0.0:
				_enter(Phase.RISE, 0.45)
		Phase.RISE:
			_set_frame(5 + clampi(int((0.45 - _timer) / 0.15), 0, 2))
			if _timer <= 0.0:
				_set_frame(0)
				_enter(Phase.REST, rest_time)


func _enter(next: Phase, time: float) -> void:
	phase = next
	_timer = time
	_sparks.emitting = next == Phase.WARN


func _set_frame(frame: int) -> void:
	_frame = frame
	_atlas.region = Rect2(FRAMES_ORIGIN + Vector2(frame * FRAME_SIZE.x, 0.0), FRAME_SIZE)
	# El macizo son dos piezas: la cabeza, ancha, y encima el brazo, más fino
	if _shape:
		var head_top := maxf(HEAD_BOTTOM[frame] - HEAD_HEIGHT, 0.0)
		_shape.size = Vector2(HALF_WIDTH * 2.0, HEAD_BOTTOM[frame] - head_top)
		_collider.position = Vector2(0.0, (HEAD_BOTTOM[frame] + head_top) * 0.5)
		_arm_collider.disabled = head_top < 1.0
		_arm_shape.size = Vector2(ARM_HALF_WIDTH * 2.0, maxf(head_top, 1.0))
		_arm_collider.position = Vector2(0.0, head_top * 0.5)


func _land() -> void:
	var bottom := global_position + Vector2(0.0, FRAME_SIZE.y)
	ParticleFX.burst(self, ParticleFX.Kind.DUST, bottom + Vector2(-10, 0))
	ParticleFX.burst(self, ParticleFX.Kind.DUST, bottom + Vector2(10, 0))
	ParticleFX.burst(self, ParticleFX.Kind.IMPACT, bottom, Vector2.UP, COLOR)
	Sfx.play(self, Sfx.Id.PISTON_SLAM, bottom)
	Sfx.play(self, Sfx.Id.STEAM, bottom)
	GlowLight.flash(self, bottom, COLOR, 50.0, 0.2)
	# Solo tiembla la pantalla si el golpe cae cerca del jugador
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player and player.global_position.distance_to(bottom) < 160.0:
		AlertDirector.shake_camera(self, 2.5)


## Golpea a todo el que esté bajo la cabeza del pistón.
func _crush() -> void:
	var head := Rect2(global_position + Vector2(-HALF_WIDTH, HEAD_BOTTOM[_frame] - HEAD_HEIGHT), Vector2(HALF_WIDTH * 2.0, HEAD_HEIGHT))
	for body in _victims():
		if not head.intersects(TileHazards.body_rect(body)):
			continue
		# El pistón es macizo: a quien pille lo saca a un lado, no lo deja dentro
		_push_out(body)
		if _hit.has(body.get_instance_id()):
			continue
		_hit[body.get_instance_id()] = true
		_squash(body)
		var side := signf(body.global_position.x - global_position.x)
		if side == 0.0:
			side = 1.0
		Knockback.apply(body, Vector2(side * knockback, -60.0))
		ParticleFX.burst(self, ParticleFX.Kind.HIT, body.global_position, Vector2.UP, COLOR)
		if damage > 0.0:
			(body.get_node("HealthComponent") as HealthComponent).take_damage(damage)


## Saca a [param body] de la columna del pistón por el lado más cercano que esté libre.
func _push_out(body: CharacterBody2D) -> void:
	var rect := TileHazards.body_rect(body)
	var side := signf(rect.get_center().x - global_position.x)
	if side == 0.0:
		side = 1.0
	for try_side: float in [side, -side]:
		var center_x := global_position.x + try_side * (HALF_WIDTH + rect.size.x * 0.5 + 1.0)
		var to := Vector2(body.global_position.x + center_x - rect.get_center().x, body.global_position.y)
		if not body.test_move(Transform2D(body.global_rotation, to), Vector2.ZERO):
			body.global_position = to
			return


func _victims() -> Array[CharacterBody2D]:
	var result: Array[CharacterBody2D] = []
	for node in get_tree().get_nodes_in_group("player"):
		if node is CharacterBody2D and node.visible and TileHazards.can_hurt(node):
			result.append(node)
	for node in get_tree().get_nodes_in_group(VisionNode.GROUP):
		var body := node.get_parent() as CharacterBody2D
		if body and TileHazards.can_hurt(body):
			result.append(body)
	return result


## Deja al cuerpo chafado un momento y lo devuelve a su forma con un rebote.
func _squash(body: Node2D) -> void:
	for child in body.get_children():
		var sprite := child as AnimatedSprite2D
		if sprite == null or sprite.has_meta(&"squashed"):
			continue
		sprite.set_meta(&"squashed", true)
		var original := sprite.scale
		var height := 16.0
		if sprite.sprite_frames and sprite.sprite_frames.has_animation(sprite.animation):
			var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, 0)
			if texture:
				height = texture.get_height() * absf(original.y)
		var base := sprite.position
		sprite.scale = Vector2(original.x * 1.5, original.y * 0.3)
		sprite.position = base + Vector2(0.0, height * 0.35)
		var tween := sprite.create_tween()
		tween.tween_interval(0.7 if damage <= 0.0 else 0.25)
		tween.tween_property(sprite, "scale", original, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(sprite, "position", base, 0.2)
		tween.tween_callback(sprite.remove_meta.bind(&"squashed"))
