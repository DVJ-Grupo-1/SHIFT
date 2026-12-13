class_name LaserAttackComponent
extends MeleeAttackComponent

@export var laser: Node2D
@export var horizontal_only: bool = true

var attack_speed_multiplier: float = 1.0

var _base_charge_time: float = -1.0

func _ready() -> void:
	super._ready()
	if laser:
		laser.autostart = false
		if "charge_duration" in laser:
			_base_charge_time = laser.charge_duration
		elif "charge_time" in laser:
			_base_charge_time = laser.charge_time
		elif "warmup_time" in laser:
			_base_charge_time = laser.warmup_time

func cancel_attack() -> void:
	super.cancel_attack()
	if is_instance_valid(laser) and laser.has_method("stop"):
		laser.stop()

func try_attack(direction: Vector2) -> void:
	if not can_attack or not hitbox_shape or not laser:
		return
	if laser.has_method("is_active") and laser.is_active():
		return

	_attack_token += 1
	var token := _attack_token
	var mult := maxf(attack_speed_multiplier, 0.1)

	can_attack = false
	is_attacking = true # <--- Se queda quieto desde que empieza a cargar el láser

	var aim_dir := direction if direction != Vector2.ZERO else Vector2.RIGHT
	if horizontal_only:
		aim_dir = Vector2.LEFT if aim_dir.x < 0.0 else Vector2.RIGHT
		rotation = 0.0
		scale = Vector2(-1.0 if aim_dir.x < 0.0 else 1.0, 1.0)
	else:
		scale = Vector2.ONE
		rotation = aim_dir.angle()

	attack_started.emit(aim_dir)

	# Acelera la fase de carga del láser y la restaura cuando mult vuelve a 1.0
	if _base_charge_time > 0.0:
		if "charge_duration" in laser:
			laser.charge_duration = _base_charge_time / mult
		elif "charge_time" in laser:
			laser.charge_time = _base_charge_time / mult
		elif "warmup_time" in laser:
			laser.warmup_time = _base_charge_time / mult

	laser.length = attack_range
	laser.fire()

	while is_inside_tree() and token == _attack_token and is_instance_valid(laser) and laser.state == 1:
		await get_tree().process_frame

	if not is_inside_tree() or token != _attack_token:
		return

	if not is_instance_valid(laser) or not laser.is_active():
		hitbox_shape.disabled = true
		is_attacking = false
		can_attack = true
		attack_finished.emit()
		return

	# Activa el hitbox únicamente mientras el rayo ya está disparado visualmente
	hitbox_shape.disabled = false

	await get_tree().create_timer(attack_duration / mult).timeout
	if not is_inside_tree() or token != _attack_token:
		return

	hitbox_shape.disabled = true
	if is_instance_valid(laser):
		laser.stop()
	is_attacking = false # <--- Ya puede volver a moverse mientras recarga
	attack_finished.emit()

	await get_tree().create_timer(cooldown / mult).timeout
	if is_inside_tree() and token == _attack_token:
		can_attack = true
