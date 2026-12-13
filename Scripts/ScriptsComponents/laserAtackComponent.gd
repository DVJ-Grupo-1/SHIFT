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
		laser.set(_charge_property, _base_charge_time / maxf(attack_speed_multiplier, 0.1))

	laser.length = attack_range
	laser.fire()

	while is_inside_tree() and token == _attack_token and is_instance_valid(laser) \
			and laser.state == ArcbitBeam2D.State.CHARGE:
		await get_tree().process_frame

	if not is_inside_tree() or token != _attack_token:
		return

	if not is_instance_valid(laser) or not laser.is_active():
		_set_hitbox_active(false)
		_end_attack()
		can_attack = true
		return

	# El hitbox solo hace daño mientras el rayo ya se ve disparado.
	_set_hitbox_active(true)
	_spawn_attack_fx(aim_dir)

	if not await _wait(attack_duration, token):
		return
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
