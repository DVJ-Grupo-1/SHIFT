class_name PowerSocket
extends Area2D
## Enchufe de pared: el virus lo posee con el salto de posesión, como a un
## enemigo, y dentro está escondido. Solo aguanta [member stay_time] segundos:
## después lo expulsa y ni él ni su pareja vuelven a admitirlo hasta pasados
## [member reentry_cooldown]. Desde dentro, la habilidad secundaria (clic
## derecho) lo lleva por el cableado al enchufe enlazado en [member destination].
##
## Para usarlo, instancia dos Scenes/enchufe.tscn y arrastra cada uno al
## [member destination] del otro.

const GROUP := &"power_sockets"

const SPARK_COLOR := Color(1.0, 0.84, 0.36)
const ARC_COLOR := Color(0.47, 0.9, 1.0)
const CONDUIT_TEXTURE := preload("res://Art/enchufe/conducto.png")
## Hasta dónde busca suelo para bajar el conducto, en píxeles.
const CONDUIT_REACH := 96.0
## Segundos que se ve el chispazo que recorre el cable entre los dos enchufes.
const ZAP_TIME := 0.3

## El otro enchufe de la pareja (arrástralo desde el árbol de la escena).
@export var destination: PowerSocket
## Desplazamiento en píxeles respecto al centro del enchufe al salir por él.
@export var exit_offset: Vector2 = Vector2.ZERO
## Segundos que el virus puede estar dentro antes de que lo expulse. Pasar al
## enchufe enlazado no los renueva, pero se puede ir y volver cuanto se quiera.
@export var stay_time: float = 4.0
## Segundos que tarda en volver a admitir al virus después de que salga.
@export var reentry_cooldown: float = 5.0
## Segundos entre dos cambios de enchufe.
@export var hop_cooldown: float = 0.6
## Dibuja un conducto desde la caja hasta el suelo que tenga debajo.
@export var draw_conduit: bool = true

const OFF_TINT := Color(0.45, 0.45, 0.5)
const INSIDE_TINT := Color(0.6, 0.9, 1.4)

var _sprite: AnimatedSprite2D
var _light: GlowLight
## Posesión del virus que lleva dentro (null si está vacío).
var _occupant: PossessionComponent
## Segundos que faltan para volver a admitir al virus.
var _blocked_for: float = 0.0
var _inside_fx: CPUParticles2D
var _hop: SocketHop


## Habilidad secundaria del enchufe: pasar al enlazado. El HUD la muestra sola.
class SocketHop extends HostAbility:
	var socket: PowerSocket

	func can_use() -> bool:
		return super.can_use() and socket.can_hop()

	func _activate(_direction: Vector2) -> void:
		socket.hop()


func _ready() -> void:
	add_to_group(GROUP)
	# Ya no se viaja por tocarlo: solo detecta el salto de posesión (que es quien lo busca)
	monitoring = false
	_hop = SocketHop.new()
	_hop.name = "CambiarEnchufe"
	_hop.socket = self
	_hop.ability_name = "CAMBIAR DE ENCHUFE"
	_hop.cooldown = hop_cooldown
	_hop.duration = 0.05
	add_child(_hop)
	_sprite = get_node_or_null("Sprite") as AnimatedSprite2D
	if _sprite:
		_sprite.animation_finished.connect(_on_animation_finished)
		_sprite.play("idle")
	_light = GlowLight.create(SPARK_COLOR, 26.0, 0.45)
	add_child(_light)
	if draw_conduit:
		_add_conduit.call_deferred()


func _physics_process(delta: float) -> void:
	if _blocked_for > 0.0:
		_blocked_for -= delta
		if _blocked_for <= 0.0:
			_set_look()
			discharge(false) # vuelve la corriente: ya admite al virus
	if is_occupied():
		if not is_instance_valid(_occupant) or _occupant.current_host != self:
			release() # el virus ya no está (murió, cambió de escena)
		elif Input.is_action_just_pressed("habilidad"):
			_hop.use(Vector2.ZERO)


# --- Posesión ------------------------------------------------------------------

func is_occupied() -> bool:
	return _occupant != null


## ¿Admite ahora al virus? No mientras está ocupado o en espera.
func can_enter() -> bool:
	return not is_occupied() and _blocked_for <= 0.0


## Segundos que faltan para que vuelva a admitir al virus.
func blocked_time_left() -> float:
	return maxf(_blocked_for, 0.0)


## Punto por el que sale el virus.
func exit_position() -> Vector2:
	return global_position + exit_offset


## Sprite sobre el que se dibuja el reborde al apuntar el salto.
func outline_source() -> Node2D:
	return _sprite


## El virus entra (lo llama PossessionComponent).
func occupy(possession: PossessionComponent) -> void:
	_occupant = possession
	discharge()
	_set_look()


## El virus sale: el enchufe y su pareja quedan en espera [member reentry_cooldown]
## segundos (si no, bastaría entrar por el otro para renovar el tiempo).
## Con [param hopping] solo pasa al enlazado: no hay espera y puede volver.
func release(hopping: bool = false) -> void:
	if not is_occupied():
		return
	_occupant = null
	if not hopping:
		_block()
		if is_instance_valid(destination) and not destination.is_occupied():
			destination._block()
	_set_look()


func _block() -> void:
	_blocked_for = reentry_cooldown
	_set_look()


## Rechaza el salto mientras está en espera: chispazo rojo.
func refuse() -> void:
	ParticleFX.burst(self, ParticleFX.Kind.HIT, global_position, Vector2.UP, PossessionOutline.BLOCKED_COLOR)
	Sfx.play(self, Sfx.Id.BLOCKED, global_position)


func can_hop() -> bool:
	return is_occupied() and is_instance_valid(destination) and destination.can_enter()


## Pasa al virus por el cable al enchufe enlazado. Devuelve false si no puede.
func hop() -> bool:
	if not can_hop():
		return false
	var possession := _occupant
	discharge()
	_zap(global_position, destination.global_position)
	Sfx.play(self, Sfx.Id.PORTAL, destination.global_position)
	release(true)
	possession.move_to_socket(destination)
	destination.occupy(possession)
	return true


## Aspecto según el estado: con el virus dentro, azul y soltando bits; en
## espera, apagado; libre, su luz ámbar de siempre.
func _set_look() -> void:
	var inside := is_occupied()
	var off := not inside and _blocked_for > 0.0
	if _sprite:
		_sprite.modulate = INSIDE_TINT if inside else (OFF_TINT if off else Color.WHITE)
		if off:
			_sprite.stop()
			_sprite.frame = 0
		elif not _sprite.is_playing():
			_sprite.play("idle")
	if _light:
		_light.visible = not off
		_light.color = ParticleFX.PLAYER_COLOR if inside else SPARK_COLOR
		_light.energy = 1.1 if inside else 0.45
		_light.radius = 40.0 if inside else 26.0
		_light.flicker = 0.5 if inside else 0.0
	if inside and _inside_fx == null:
		# Bits del virus escapándose por las ranuras: se ve que hay alguien dentro
		_inside_fx = ParticleFX.emitter(ParticleFX.Kind.SPARKS, ParticleFX.PLAYER_COLOR)
		_inside_fx.amount = 14
		_inside_fx.direction = Vector2.UP
		_inside_fx.z_index = ParticleFX.Z_INDEX
		add_child(_inside_fx)
	elif not inside and _inside_fx != null:
		ParticleFX.fade_out(_inside_fx)
		_inside_fx = null


## Chispazo en la caja: animación, chispas y, si [param bright], un destello.
func discharge(bright: bool = true) -> void:
	if _sprite:
		_sprite.play("spark")
	ParticleFX.burst(self, ParticleFX.Kind.SPARKS, global_position, Vector2.UP, SPARK_COLOR)
	if bright:
		GlowLight.flash(self, global_position, SPARK_COLOR, 60.0, 0.25)


func _on_animation_finished() -> void:
	if _sprite.animation == &"spark":
		_sprite.play("idle")
		_set_look() # en espera se queda apagado, no parpadeando


## Arco eléctrico entre los dos enchufes, en zigzag, que se apaga solo.
func _zap(from: Vector2, to: Vector2) -> void:
	var host := ParticleFX.world_host(self)
	var line := Line2D.new()
	line.width = 2.0
	line.default_color = ARC_COLOR
	line.z_index = ParticleFX.Z_INDEX
	line.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	line.material = unshaded
	var steps := clampi(int(from.distance_to(to) / 24.0), 2, 40)
	var side := (to - from).normalized().orthogonal()
	for i in steps + 1:
		var point := from.lerp(to, float(i) / steps)
		if i > 0 and i < steps:
			point += side * randf_range(-7.0, 7.0)
		line.add_point(point.round())
	host.add_child(line)
	var tween := line.create_tween()
	tween.tween_property(line, "modulate:a", 0.0, ZAP_TIME)
	tween.tween_callback(line.queue_free)


## Conducto de la caja al suelo: así se ve que el enchufe está cableado a la pared.
func _add_conduit() -> void:
	if not is_inside_tree():
		return
	var from := global_position + Vector2(0.0, 7.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, CONDUIT_REACH), 1)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var length := (hit["position"] as Vector2).y - from.y
	if length < 1.0:
		return
	var conduit := Sprite2D.new()
	conduit.name = "Conducto"
	conduit.texture = CONDUIT_TEXTURE
	conduit.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	conduit.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	conduit.centered = false
	conduit.region_enabled = true
	conduit.region_rect = Rect2(0.0, 0.0, 4.0, roundf(length))
	conduit.position = Vector2(-2.0, 7.0)
	conduit.show_behind_parent = true
	add_child(conduit)
