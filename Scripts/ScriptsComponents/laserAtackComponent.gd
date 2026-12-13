class_name LaserAttackComponent
extends MeleeAttackComponent
## Ataque de rayo: carga (el enemigo se queda quieto), dispara y solo entonces
## activa el hitbox. Usa un ArcbitBeam2D como visual.

## Propiedades con las que distintas versiones del rayo exponen su tiempo de carga.
const _CHARGE_PROPERTIES: Array[StringName] = [&"charge_duration", &"charge_time", &"warmup_time"]

@export var laser: Node2D
@export var horizontal_only: bool = true

var _charge_property: StringName = &""
var _base_charge_time: float = -1.0
## Luces y partículas vivas mientras el rayo está disparado.
var _beam_fx: Array[Node2D] = []


func _ready() -> void:
	super._ready()
	if not laser:
		return
	laser.autostart = false
	for property in _CHARGE_PROPERTIES:
		if property in laser:
			_charge_property = property
			_base_charge_time = laser.get(property)
			break


func cancel_attack() -> void:
	super.cancel_attack()
	_stop_beam_fx()
	if is_instance_valid(laser) and laser.has_method("stop"):
		laser.stop()


func try_attack(direction: Vector2) -> void:
	if not can_attack or not hitbox_shape or not laser:
		return
	if laser.has_method("is_active") and laser.is_active():
		return

	var aim_dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	if horizontal_only:
		aim_dir = Vector2.LEFT if aim_dir.x < 0.0 else Vector2.RIGHT
		rotation = 0.0
		scale = Vector2(aim_dir.x, 1.0)
	else:
		scale = Vector2.ONE
		rotation = aim_dir.angle()

	# is_attacking queda activo desde la carga: el enemigo no se mueve mientras apunta.
	var token := _begin_attack(aim_dir)

	# Acelera la fase de carga al estar poseído y la restaura cuando el multiplicador vuelve a 1.
	if _base_charge_time > 0.0:
		laser.set(_charge_property, _base_charge_time / _speed_scale())

	laser.length = attack_range
	_fit_hitbox()
	laser.fire()
	_spawn_charge_fx()

	while is_inside_tree() and token == _attack_token and is_instance_valid(laser) \
			and laser.state == ArcbitBeam2D.State.CHARGE:
		await get_tree().process_frame

	if not is_inside_tree() or token != _attack_token:
		return

	if not is_instance_valid(laser) or not laser.is_active():
		_stop_beam_fx()
		_set_hitbox_active(false)
		_end_attack()
		can_attack = true
		return

	# El hitbox solo hace daño mientras el rayo ya se ve disparado.
	_set_hitbox_active(true)
	_spawn_attack_fx(aim_dir)

	_start_beam_fx()

	if not await _wait(attack_duration, token):
		return
	_stop_beam_fx()
	_set_hitbox_active(false)
	if is_instance_valid(laser):
		laser.stop()
	_end_attack() # Ya puede moverse mientras recarga

	if await _wait(cooldown, token):
		can_attack = true


## Fogonazo en la boca del rayo y chispas donde termina.
func _spawn_attack_fx(direction: Vector2) -> void:
	var color := _fx_color()
	ParticleFX.burst(self, ParticleFX.Kind.MUZZLE, global_position, direction, color)
	ParticleFX.burst(self, ParticleFX.Kind.IMPACT, global_position + direction * attack_range, direction, color)


## Energía concentrándose en la boca del arma mientras carga.
func _spawn_charge_fx() -> void:
	var charge := ParticleFX.burst(self, ParticleFX.Kind.POSSESS, global_position, Vector2.ZERO, _fx_color())
	if charge:
		charge.emission_sphere_radius = 14.0
		charge.amount = 16


## Mientras el rayo está disparado: resplandor a lo largo de su recorrido,
## chisporroteo sobre el rayo y chispas continuas donde termina.
func _start_beam_fx() -> void:
	_stop_beam_fx()
	var color := _fx_color()

	# Posiciones locales sobre +X: el componente ya está girado o volteado hacia el objetivo.
	# Una única luz alargada que cubre el rayo entero.
	var light := GlowLight.create_beam(color, attack_range + 30.0, 76.0, 1.2)
	light.flicker = 0.25
	light.position = Vector2(attack_range * 0.5, 0.0)
	_beam_fx.append(light)

	var shimmer := ParticleFX.emitter(ParticleFX.Kind.BEAM, color)
	shimmer.amount = 28
	shimmer.emission_rect_extents = Vector2(attack_range * 0.5, 2.0)
	shimmer.position = Vector2(attack_range * 0.5, 0.0)
	_beam_fx.append(shimmer)

	var sparks := ParticleFX.emitter(ParticleFX.Kind.SPARKS, color)
	sparks.amount = 14
	sparks.position = Vector2(attack_range, 0.0)
	_beam_fx.append(sparks)

	for node in _beam_fx:
		add_child(node)


func _stop_beam_fx() -> void:
	for node in _beam_fx:
		if not is_instance_valid(node):
			continue
		if node is CPUParticles2D:
			ParticleFX.fade_out(node)
		else:
			node.queue_free()
	_beam_fx.clear()


## Ajusta el hitbox al alcance actual del rayo (cambia al poseer al robot).
func _fit_hitbox() -> void:
	var rect := hitbox_shape.shape as RectangleShape2D
	if rect == null or is_equal_approx(rect.size.x, attack_range):
		return
	# Copia propia: la forma es un recurso compartido entre todas las instancias
	rect = rect.duplicate()
	rect.size.x = attack_range
	hitbox_shape.shape = rect
	hitbox_shape.position.x = attack_range * 0.5
