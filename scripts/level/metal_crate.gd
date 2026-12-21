class_name MetalCrate
extends RigidBody2D
## Caja de metal, pesada. Cae, se apoya y las cintas transportadoras la llevan
## como a cualquier personaje. Nadie la empuja (pesa demasiado), pero ella sí
## empuja a quien encuentre en su camino. Si cae desde cierta altura hace de
## pistón: aplasta y mata a lo que pille debajo.
##
## Es suelo para los personajes (capa "World"): se puede subir encima y viajar
## con ella. Se coloca instanciando res://scenes/level/metal_crate.tscn en el nivel.

const GROUP := &"metal_crate"
const COLOR := Color(0.75, 0.85, 1.0)
## Tamaño de la caja para los cálculos (algo menor que el dibujo, de 32x32).
const SIZE := Vector2(30.0, 31.0)
## Velocidad de caída (px/s) a partir de la cual aplasta.
const CRUSH_SPEED := 90.0

## Caída, en píxeles, a partir de la cual aplasta lo que tenga debajo (48 = 3 baldosas).
@export var crush_height: float = 48.0
## Daño al aplastar. El valor por defecto mata a cualquiera.
@export var crush_damage: float = 9999.0
## Empuje de las cintas sobre la caja (el mismo valor que en los personajes).
@export var conveyor_speed: float = Conveyor.DEFAULT_SPEED
## Las cintas la llevan. Desactivado, se queda donde caiga.
@export var rides_conveyors: bool = true

var _on_floor: bool = false
var _falling: bool = false
var _fall_from: float = 0.0
var _fall_speed: float = 0.0
## Cuerpos ya aplastados en esta caída (para no golpearlos en cada fotograma).
var _hit: Dictionary = {}


func _ready() -> void:
	add_to_group(GROUP)
	lock_rotation = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	_fall_from = global_position.y


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	_on_floor = false
	for i in state.get_contact_count():
		if state.get_contact_local_normal(i).y < -0.6:
			_on_floor = true
	if not _on_floor:
		return
	# En el suelo no patina: va a la velocidad de la cinta que pisa, o se para
	var target := _conveyor_direction() * conveyor_speed * Conveyor.CARRY_FACTOR if rides_conveyors else 0.0
	var velocity := state.linear_velocity
	velocity.x = move_toward(velocity.x, target, Conveyor.CARRY_GRIP * state.step)
	state.linear_velocity = velocity


func _physics_process(delta: float) -> void:
	var rect := crate_rect()
	if _on_floor:
		if _falling:
			_falling = false
			if _lethal():
				_crush_below(rect.grow_individual(0.0, 0.0, 0.0, 4.0))
				_slam(rect)
			_hit.clear()
		_fall_from = global_position.y
		_fall_speed = 0.0
	else:
		if not _falling:
			_falling = true
			_fall_from = global_position.y
		_fall_speed = maxf(linear_velocity.y, 0.0)
		if _lethal():
			# Lo que va a barrer en este fotograma, además de lo que ya toca
			var reach := _fall_speed * delta + 3.0
			_crush_below(Rect2(rect.position.x, rect.end.y - 8.0, rect.size.x, 8.0 + reach))
	_push_aside(rect)


## Rectángulo que ocupa la caja en el mundo.
func crate_rect() -> Rect2:
	return Rect2(global_position - SIZE * 0.5, SIZE)


## ¿Viene cayendo desde lo bastante alto y lo bastante deprisa como para aplastar?
func _lethal() -> bool:
	return global_position.y - _fall_from >= crush_height and _fall_speed >= CRUSH_SPEED


func _conveyor_direction() -> float:
	var layers := Conveyor._scene_layers(self)
	if layers.is_empty():
		return 0.0
	var rect := crate_rect()
	var below := rect.end.y + 4.0
	for x: float in [rect.get_center().x, rect.position.x + 3.0, rect.end.x - 3.0]:
		var side := Conveyor._direction_at(layers, Vector2(x, below))
		if side != 0.0:
			return side
	return 0.0


# --- Aplastar -------------------------------------------------------------------

func _crush_below(area: Rect2) -> void:
	for body in _bodies():
		if _hit.has(body.get_instance_id()) or not TileHazards.can_hurt(body):
			continue
		if not area.intersects(TileHazards.body_rect(body)):
			continue
		_hit[body.get_instance_id()] = true
		_squash(body)
		ParticleFX.burst(self, ParticleFX.Kind.HIT, body.global_position, Vector2.UP, COLOR)
		(body.get_node("HealthComponent") as HealthComponent).take_damage(crush_damage)


## Golpe contra el suelo tras una caída de las que aplastan.
func _slam(rect: Rect2) -> void:
	var bottom := Vector2(rect.get_center().x, rect.end.y)
	ParticleFX.burst(self, ParticleFX.Kind.DUST, bottom + Vector2(-rect.size.x * 0.5, 0.0))
	ParticleFX.burst(self, ParticleFX.Kind.DUST, bottom + Vector2(rect.size.x * 0.5, 0.0))
	ParticleFX.burst(self, ParticleFX.Kind.IMPACT, bottom, Vector2.UP, COLOR)
	Sfx.play(self, Sfx.Id.PISTON_SLAM, bottom)
	GlowLight.flash(self, bottom, COLOR, 48.0, 0.2)


## Deja al cuerpo chafado un momento y lo devuelve a su forma con un rebote.
func _squash(body: Node2D) -> void:
	for child in body.get_children():
		var sprite := child as AnimatedSprite2D
		if sprite == null or sprite.has_meta(&"squashed"):
			continue
		sprite.set_meta(&"squashed", true)
		var original := sprite.scale
		sprite.scale = Vector2(original.x * 1.5, original.y * 0.3)
		var tween := sprite.create_tween()
		tween.tween_interval(0.25)
		tween.tween_property(sprite, "scale", original, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tween.tween_callback(sprite.remove_meta.bind(&"squashed"))


# --- Empujar ---------------------------------------------------------------------

## Saca de en medio a los personajes que la caja se encuentra al moverse: los
## desplaza hacia el lado en el que están, lo justo para dejar de solaparse.
func _push_aside(rect: Rect2) -> void:
	for body in _bodies():
		var other := TileHazards.body_rect(body)
		# De pie encima no cuenta: ahí la caja es su suelo y viaja con ella
		if other.end.y <= rect.position.y + 4.0 or not rect.intersects(other):
			continue
		var side := signf(other.get_center().x - rect.get_center().x)
		if side == 0.0:
			side = signf(linear_velocity.x) if linear_velocity.x != 0.0 else 1.0
		var overlap := (rect.end.x - other.position.x) if side > 0.0 else (other.end.x - rect.position.x)
		body.move_and_collide(Vector2(side * (overlap + 0.5), 0.0))


## Personajes vivos del nivel: el jugador (si no va dentro de un robot) y los enemigos.
func _bodies() -> Array[CharacterBody2D]:
	var result: Array[CharacterBody2D] = []
	for node in get_tree().get_nodes_in_group("player"):
		if node is CharacterBody2D and node.visible:
			result.append(node)
	for node in get_tree().get_nodes_in_group(VisionNode.GROUP):
		var body := node.get_parent() as CharacterBody2D
		var health := body.get_node_or_null("HealthComponent") as HealthComponent if body else null
		if body and not (health and health.is_dead):
			result.append(body)
	return result
