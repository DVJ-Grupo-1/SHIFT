class_name LaserAttackComponent
extends MeleeAttackComponent
## Ataque de rayo: carga (el enemigo se queda quieto), dispara y solo entonces
## activa el hitbox. Usa un ArcbitBeam2D como visual.
##
## Por defecto el rayo se detiene en la primera pared: ni se dibuja, ni ilumina,
## ni hace daño más allá (las plataformas atravesables no lo cortan). Con
## [member pierce_walls] las atraviesa todas.
##
## Con el jugador dentro ([member chargeable]) el disparo se carga: mientras se
## mantiene pulsado, un indicador azul translúcido enseña hasta dónde llegaría
## el rayo si se soltara en ese momento, y al soltar sale al instante.

## Propiedades con las que distintas versiones del rayo exponen su tiempo de carga.
const _CHARGE_PROPERTIES: Array[StringName] = [&"charge_duration", &"charge_time", &"warmup_time"]

## Cuerpo del enemigo para exigir que esté en el suelo antes de disparar.
@export var body: CharacterBody2D
## Área cuyo hijo CollisionShape2D (DeteccionJugadorAtaque) define cuándo puede atacar la IA.
@export var attack_detection_area: Area2D
@export var laser: Node2D
@export var horizontal_only: bool = true
## Capas de física que cortan el rayo (paredes y compuertas).
@export_flags_2d_physics var wall_mask: int = 1
## El rayo atraviesa las paredes (el robot sigue sin ver a través de ellas).
@export var pierce_walls: bool = false
## Alcance del rayo cargado: sin carga y con la carga completa.
@export var charge_min_range: float = 40.0
@export var charge_max_range: float = 240.0
## Retroceso (px/s) que sufre quien dispara cuando el rayo sale. 0 = ninguno.
@export var recoil: float = 0.0

const CHARGE_COLOR := Color(0.35, 0.75, 1.0, 0.3)

## Longitud mínima del rayo, aunque dispare pegado a una pared.
const MIN_REACH := 4.0

var _charge_property: StringName = &""
var _base_charge_time: float = -1.0
## Luces y partículas vivas mientras el rayo está disparado.
var _beam_fx: Array[Node2D] = []
## Longitud real del disparo en curso: attack_range, o menos si hay una pared.
var _reach: float = 0.0
## Alcance máximo del disparo en curso (attack_range, o el del ataque cargado).
var _shot_range: float = 0.0
var _indicator: Polygon2D


func _ready() -> void:
	super._ready()
	if body == null:
		body = get_parent() as CharacterBody2D
	if attack_detection_area == null:
		var shape := _find_detection_shape()
		if shape and shape.get_parent() is Area2D:
			attack_detection_area = shape.get_parent() as Area2D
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


func is_in_range(origin_pos: Vector2, target_pos: Vector2) -> bool:
	if not _is_on_floor():
		return false
	if attack_detection_area:
		var player := get_tree().get_first_node_in_group("player") as Node2D if is_inside_tree() else null
		return _is_target_in_detection_area(player)
	return super.is_in_range(origin_pos, target_pos)


func can_attack_target(attacker: Node2D, target: Node2D) -> bool:
	if not _is_on_floor():
		return false
	if attack_detection_area:
		return _is_target_in_detection_area(target)
	return super.can_attack_target(attacker, target)


func begin_charge(direction: Vector2) -> bool:
	if not _is_on_floor():
		return false
	return super.begin_charge(direction)


func try_attack(direction: Vector2) -> void:
	_shoot(direction, attack_range, false)


func _is_on_floor() -> bool:
	if _is_controlled_by_player():
		return true
	return body == null or body.is_on_floor()


func _is_controlled_by_player() -> bool:
	if hitbox_shape:
		var hitbox := hitbox_shape.get_parent() as HitboxComponent
		if hitbox and hitbox.team:
			return hitbox.team.team == TeamComponent.Team.PLAYER
	return false


func _find_detection_shape() -> CollisionShape2D:
	var found := get_node_or_null("DeteccionJugadorAtaque") as CollisionShape2D
	if found:
		return found
	if get_parent():
		return get_parent().find_child("DeteccionJugadorAtaque", true, false) as CollisionShape2D
	return null


func _is_target_in_detection_area(target: Node2D) -> bool:
	if attack_detection_area == null or not is_instance_valid(target):
		return false
	var bodies := attack_detection_area.get_overlapping_bodies()
	if target in bodies:
		return true
	var possession := PossessionComponent.of(target)
	if possession and is_instance_valid(possession.current_host) and possession.current_host in bodies:
		return true
	return false


## Orienta el componente (rayo, hitbox e indicador) hacia [param direction] y
## devuelve la dirección real del disparo.
func _aim(direction: Vector2) -> Vector2:
	var aim_dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	if horizontal_only:
		aim_dir = Vector2.LEFT if aim_dir.x < 0.0 else Vector2.RIGHT
		rotation = 0.0
		scale = Vector2(aim_dir.x, 1.0)
	else:
		scale = Vector2.ONE
		rotation = aim_dir.angle()
	return aim_dir


## Dispara con alcance [param max_range]. Con [param instant] el rayo sale sin
## su fase de carga (el ataque cargado del jugador ya se ha cargado a mano).
func _shoot(direction: Vector2, max_range: float, instant: bool) -> void:
	if not _is_on_floor() or not can_attack or not hitbox_shape or not laser:
		return
	if laser.has_method("is_active") and laser.is_active():
		if not instant:
			return
		laser.stop()

	var aim_dir := _aim(direction)
	_shot_range = max_range

	# is_attacking queda activo desde la carga: el enemigo no se mueve mientras apunta.
	var token := _begin_attack(aim_dir)

	# Acelera la fase de carga al estar poseído y la restaura cuando el multiplicador vuelve a 1.
	if _base_charge_time > 0.0:
		laser.set(_charge_property, _base_charge_time / _speed_scale())

	_reach = _measure_reach(aim_dir)
	laser.length = _reach
	_fit_hitbox()
	if instant and "use_charge" in laser:
		var had_charge: bool = laser.use_charge
		laser.use_charge = false
		laser.fire()
		laser.use_charge = had_charge
	else:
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
	_kick_back(aim_dir)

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
	Sfx.play(self, Sfx.Id.LASER, global_position)
	ParticleFX.burst(self, ParticleFX.Kind.IMPACT, laser.global_position + direction * _reach, direction, color)


## Energía concentrándose en la boca del arma mientras carga.
func _spawn_charge_fx() -> void:
	Sfx.play(self, Sfx.Id.CHARGE_UP, global_position)
	var charge := ParticleFX.burst(self, ParticleFX.Kind.POSSESS, global_position, Vector2.ZERO, _fx_color())
	if charge:
		charge.emission_sphere_radius = 14.0
		charge.amount = 16


## Mientras el rayo está disparado: resplandor a lo largo de su recorrido,
## chisporroteo sobre el rayo y chispas continuas donde termina.
func _start_beam_fx() -> void:
	_stop_beam_fx()
	var color := _fx_color()

	# Posiciones locales sobre +X desde el arranque del rayo: el componente ya está
	# girado o volteado hacia el objetivo.
	var origin := laser.position
	# Una única luz alargada que cubre el rayo entero.
	# Cortado por una pared, el resplandor no sobresale por el otro lado.
	var glow_length := _reach + (30.0 if _reach >= _shot_range else 6.0)
	var light := GlowLight.create_beam(color, glow_length, 76.0, 1.2)
	light.flicker = 0.25
	light.position = origin + Vector2(_reach * 0.5, 0.0)
	_beam_fx.append(light)

	var shimmer := ParticleFX.emitter(ParticleFX.Kind.BEAM, color)
	shimmer.amount = 28
	shimmer.emission_rect_extents = Vector2(_reach * 0.5, 2.0)
	shimmer.position = origin + Vector2(_reach * 0.5, 0.0)
	_beam_fx.append(shimmer)

	var sparks := ParticleFX.emitter(ParticleFX.Kind.SPARKS, color)
	sparks.amount = 14
	sparks.position = origin + Vector2(_reach, 0.0)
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


## Distancia que recorre el rayo en [param direction] antes de chocar con una
## pared, hasta un máximo de attack_range.
func _measure_reach(direction: Vector2) -> float:
	# Se mide desde donde arranca el dibujo del rayo, no desde el componente
	var muzzle := laser.global_position
	# El rayo físico sale del centro del robot: si la boca del arma ya está
	# metida en la pared, uno lanzado desde ella no la detectaría
	var start := muzzle
	var shooter := get_parent() as Node2D
	if shooter:
		start -= direction * maxf((muzzle - shooter.global_position).dot(direction), 0.0)
	var end := muzzle + direction * _shot_range
	if pierce_walls:
		return _shot_range
	var space := get_world_2d().direct_space_state
	var ignored: Array[RID] = []
	for i in 8:
		var query := PhysicsRayQueryParameters2D.create(start, end, wall_mask)
		query.exclude = ignored
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		if hit["collider"] is CharacterBody2D:
			# Los personajes no cortan el rayo: los atraviesa y los daña
			ignored.append(hit["rid"])
			continue
		if OneWayPlatforms.is_one_way_at(hit["collider"] as TileMapLayer, hit["position"], hit["normal"]):
			# Sigue desde el otro lado de la plataforma
			start = hit["position"] + direction * 12.0
			if (end - start).dot(direction) <= 0.0:
				break
			continue
		return clampf((hit["position"] - muzzle).dot(direction), MIN_REACH, _shot_range)
	return _shot_range


# --- Ataque cargado (jugador) --------------------------------------------------

func _on_charge_started(direction: Vector2) -> void:
	if _indicator == null:
		_indicator = Polygon2D.new()
		_indicator.color = CHARGE_COLOR
		_indicator.z_index = ParticleFX.Z_INDEX
		var unshaded := CanvasItemMaterial.new()
		unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		_indicator.material = unshaded
		add_child(_indicator)
	_indicator.visible = true
	_aim(direction)


## El indicador ocupa justo lo que ocuparía el rayo si se soltara ahora.
func _on_charge_updated(direction: Vector2) -> void:
	_aim(direction)
	if _indicator == null or laser == null:
		return
	var length := _charged_range(charge_ratio())
	var rect := hitbox_shape.shape as RectangleShape2D
	var half_height := rect.size.y * 0.5 if rect else 4.0
	var origin: Vector2 = laser.position + Vector2(0.0, hitbox_shape.position.y)
	_indicator.polygon = PackedVector2Array([
		origin + Vector2(0.0, -half_height), origin + Vector2(length, -half_height),
		origin + Vector2(length, half_height), origin + Vector2(0.0, half_height)])


func _on_charge_ended() -> void:
	if _indicator:
		_indicator.visible = false


func _fire_charged(direction: Vector2, ratio: float) -> void:
	_shoot(direction, _charged_range(ratio), true)


func _charged_range(ratio: float) -> float:
	return lerpf(charge_min_range, maxf(charge_max_range, charge_min_range), ratio)


## Ajusta el hitbox a la longitud del disparo (cambia al poseer al robot o si hay una pared).
func _fit_hitbox() -> void:
	var rect := hitbox_shape.shape as RectangleShape2D
	if rect == null:
		return
	if not is_equal_approx(rect.size.x, _reach):
		# Copia propia: la forma es un recurso compartido entre todas las instancias
		rect = rect.duplicate()
		rect.size.x = _reach
		hitbox_shape.shape = rect
	hitbox_shape.position.x = _reach * 0.5


## El disparo empuja hacia atrás a quien lo hace (y un poco más si la carga iba llena).
func _kick_back(aim_dir: Vector2) -> void:
	if recoil <= 0.0:
		return
	var strength := recoil * (1.0 + clampf(_shot_range / maxf(charge_max_range, 1.0), 0.0, 1.0) * 0.6)
	for child in get_parent().get_children():
		if child is VelocityComponent:
			child.add_recoil(Vector2(-signf(aim_dir.x) * strength, 0.0))
			return
