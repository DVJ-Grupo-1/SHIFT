class_name VirusSwarm
extends Node2D
## El cuerpo del virus: una bola de "bits" sueltos que rueda. No usa texturas;
## cada bit es un cuadradito que persigue con un muelle su sitio dentro de la
## bola, así el conjunto se deforma, deja cola al correr y se recompone.
##
## Las formas de andar, saltar, caer y aterrizar las deduce sola del cuerpo.
## [method aim], [method burst], [method gather_from] y [method die] son para
## el salto de posesión, los golpes, la salida de la terminal y la muerte.

enum Pose { AUTO, ARROW, DEAD }

## Paso máximo de simulación: un tirón de fotogramas no dispara los muelles.
const MAX_STEP := 0.05
## Desplazamiento en un fotograma a partir del cual se entiende que lo han recolocado.
const TELEPORT_DISTANCE := 40.0
## Velocidad horizontal mínima para contar como "moviéndose" y cambiar de lado.
const MOVING_SPEED := 8.0
## Separación que guardan los bits con paredes y suelo, en píxeles.
const WALL_GAP := 1.0
const BLINK_TIME := 0.12
## Rapidez con la que el color se apaga y vuelve (1 / segundos).
const DRAIN_SPEED := 5.0
const TRAIL_LIFE := 0.4
## Velocidad por el aire a la que los bits empiezan a quedarse atrás, y a la que
## la bola ya es una lágrima con el ojo en la punta.
const DRIFT_START := 110.0
const DRIFT_FULL := 420.0

## Radio de la bola en píxeles.
@export var radius: float = 15.0
## Número de bits. Más bits = bola más densa.
@export var bit_count: int = 115
## Colores de los bits, del borde (oscuro) al núcleo (claro).
@export var palette: PackedColorArray = PackedColorArray([
	Color(0.07, 0.19, 0.57), Color(0.11, 0.27, 0.62), Color(0.18, 0.4, 0.71),
	Color(0.26, 0.61, 0.84), Color(0.61, 0.88, 0.95),
])
## Color de los destellos y del blanco del ojo.
@export var spark_color: Color = Color(0.84, 0.89, 0.95)
## Cuánto se quedan atrás los bits del borde al moverse (0 = bola rígida).
@export_range(0.0, 1.0) var looseness: float = 0.35

## Cuánto se desparrama sobre el suelo al estar quieto (0 = bola perfecta).
@export_range(0.0, 1.0) var slump: float = 0.8
## Peso de los bits: cuánto cuelgan y se posan por la gravedad.
@export var bit_gravity: float = 260.0

## Capas de física que los bits tratan como pared (1 = el mundo).
@export_flags_2d_physics var wall_mask: int = 1

## Fracción de bits que conserva con la vida a punto de agotarse.
@export_range(0.0, 1.0) var min_bits: float = 0.2
## Cuánto color pierden los bits mientras el salto de posesión (infectar) no
## está disponible (0 = siguen azules, 1 = gris del todo).
@export_range(0.0, 1.0) var drained_gray: float = 0.9

## Cuerpo del que lee velocidad y suelo.
var body: CharacterBody2D

var _r := PackedFloat32Array()
var _a := PackedFloat32Array()
var _size := PackedInt32Array()
var _tone := PackedInt32Array()
var _phase := PackedFloat32Array()
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
var _alpha := PackedFloat32Array()
## Orden en que se pierden los bits con el daño (0 = el primero en caerse).
var _rank := PackedFloat32Array()
## 1 = forma parte de la bola, 0 = se ha desprendido.
var _live := PackedByteArray()
## Fracción de bits que quedan: la masa de fondo encoge con ella.
var _mass: float = 1.0
## Salto de posesión del cuerpo, y cuánto se ha apagado el color (0-1) por no tenerlo listo.
var _possession: PossessionComponent
var _drain: float = 0.0

var _pose: Pose = Pose.AUTO
var _aim: Vector2 = Vector2.RIGHT
var _roll: float = 0.0
var _time: float = 0.0
var _squash: Vector2 = Vector2.ONE
var _was_airborne: bool = false
## 0 = bola rodando o en el aire, 1 = posada del todo en el suelo.
var _settle: float = 0.0
## Paredes a cada lado, en x local. Los bits no las cruzan: se apilan.
var _wall_left: float = -INF
var _wall_right: float = INF
## Hasta dónde llega el suelo que pisa a cada lado, en x local. Más allá hay
## vacío: los bits que asoman cuelgan del borde en vez de posarse en el aire.
var _ledge_left: float = -INF
var _ledge_right: float = INF
## Techo sobre la bola, en y local. Los bits tampoco lo cruzan.
var _ceiling: float = -INF
## Estela de caída: hacia dónde va el cuerpo por el aire, con módulo de 0 (bola)
## a 1 (lágrima afilada del todo). Los bits flotan más que el ojo y se quedan atrás.
var _drift: Vector2 = Vector2.ZERO
var _last_global: Vector2
var _look: Vector2 = Vector2.ZERO
var _facing: float = 1.0
var _blink_in: float = 2.0
var _eye_alpha: float = 1.0
var _eye_at: Vector2 = Vector2.ZERO
## Al morir el ojo cae suelto, en coordenadas globales (el cuerpo puede seguir
## moviéndose): posición, velocidad y altura del suelo que tiene debajo.
var _eye_global: Vector2 = Vector2.ZERO
var _eye_vel: Vector2 = Vector2.ZERO
var _eye_floor: float = INF
var _eye_resting: bool = false
## Rastro: bits que se sueltan al ir deprisa. Posiciones globales.
var _trail_pos := PackedVector2Array()
var _trail_life := PackedFloat32Array()
var _trail_in: float = 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build()
	_last_global = global_position


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214
	var bits: Array[Vector2] = []
	for i in bit_count:
		bits.append(Vector2(sqrt(rng.randf()), rng.randf() * TAU))
	# Los de fuera se dibujan antes: el núcleo claro queda encima
	bits.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x > y.x)
	for bit in bits:
		var r := bit.x
		_r.append(r)
		_a.append(bit.y)
		_size.append(3 if r < 0.5 else (2 if r < 0.9 or rng.randf() < 0.5 else 1))
		# Tres brazos en espiral más claros: así se ve que la bola gira
		var arm := sin(bit.y * 3.0 + r * 3.5)
		var tone := (1.0 - r) * 2.0 + (2.6 if arm > 0.35 else 0.0) + rng.randf_range(-0.7, 0.7)
		_tone.append(clampi(int(tone), 0, palette.size() - 1))
		_phase.append(rng.randf() * TAU)
		_pos.append(Vector2.from_angle(bit.y) * r * radius)
		_vel.append(Vector2.ZERO)
		_alpha.append(1.0)
		_rank.append(rng.randf())
		_live.append(1)


## Se afila en flecha apuntando a [param direction] (salto de posesión).
func aim(direction: Vector2) -> void:
	if _pose == Pose.DEAD or direction.length_squared() < 1.0:
		return
	_pose = Pose.ARROW
	_aim = direction.normalized()


## Vuelve a ser una bola.
func release() -> void:
	if _pose == Pose.ARROW:
		_pose = Pose.AUTO


## Los bits salen despedidos y el muelle los vuelve a juntar.
func burst(strength: float = 160.0) -> void:
	if _pose == Pose.DEAD:
		return
	_pose = Pose.AUTO
	for i in _pos.size():
		var out := _pos[i].normalized() if _pos[i].length_squared() > 0.01 else Vector2.from_angle(_a[i])
		_vel[i] += out * strength * (0.4 + 0.6 * absf(sin(_phase[i] * 7.0)))


## La bola tiene tantos bits como vida: [param ratio] va de 0 (sin vida) a 1.
## Los que sobran se desprenden y caen; al curarse vuelven.
func set_health(ratio: float) -> void:
	if _pose == Pose.DEAD:
		return
	var keep := lerpf(min_bits, 1.0, clampf(ratio, 0.0, 1.0))
	_mass = keep
	for i in _pos.size():
		var live := _rank[i] <= keep
		if live and _live[i] == 0:
			_live[i] = 1
			_alpha[i] = 1.0
			_pos[i] = Vector2.from_angle(_phase[i]) * radius * 2.0 # vuelve desde fuera
			_vel[i] = Vector2.ZERO
		elif not live and _live[i] == 1:
			_live[i] = 0
			var out := _pos[i].normalized() if _pos[i].length_squared() > 0.01 else Vector2.UP
			_vel[i] = out * (40.0 + 70.0 * absf(sin(_phase[i] * 5.0))) + Vector2(0.0, -60.0)


## Se impulsa: los bits de ese lado salen disparados hacia [param direction]
## como un chorro y el muelle los recoge después. Para el doble salto.
func thrust(direction: Vector2, strength: float = 330.0) -> void:
	if _pose == Pose.DEAD:
		return
	var dir := direction.normalized()
	var side := dir.orthogonal()
	for i in _pos.size():
		# Los que ya están hacia ese lado, y los sueltos del borde, son los que salen
		var facing := _pos[i].dot(dir) / radius
		if facing < -0.15:
			continue
		var power := (0.35 + 0.65 * _r[i]) * (0.5 + 0.5 * absf(sin(_phase[i] * 11.0)))
		_vel[i] += dir * strength * power + side * sin(_phase[i] * 5.0) * strength * 0.25
	# El resto se encoge un instante, como al tomar impulso
	_squash = Vector2(1.25, 0.75)


## Todos los bits salen de [param from] (posición global) y se agrupan.
func gather_from(from: Vector2) -> void:
	_pose = Pose.AUTO
	var local := to_local(from)
	for i in _pos.size():
		_pos[i] = local + Vector2.from_angle(_phase[i]) * 3.0 * _r[i]
		_vel[i] = Vector2.from_angle(_phase[i] * 3.0) * 90.0 * _r[i]
		_alpha[i] = float(_live[i])
	_eye_alpha = 0.0
	_last_global = global_position


## Se deshace: los bits se dispersan, caen y se apagan.
func die() -> void:
	if _pose == Pose.DEAD:
		return
	_pose = Pose.DEAD
	# El ojo se queda sin cuerpo: salta un poco y cae hasta el suelo que tenga debajo
	_eye_vel = Vector2(_facing * 22.0, -170.0)
	_eye_resting = false
	_eye_floor = INF
	if is_inside_tree():
		_eye_global = to_global(_eye_at)
		var from := _eye_global
		var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, 600.0), wall_mask)
		if is_instance_valid(body):
			query.exclude = [body.get_rid()]
		var hit := get_world_2d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			_eye_floor = (hit["position"] as Vector2).y
	for i in _pos.size():
		var out := _pos[i].normalized() if _pos[i].length_squared() > 0.01 else Vector2.UP
		_vel[i] = out * (8.0 + 38.0 * absf(sin(_phase[i] * 5.0))) + Vector2(0.0, -35.0)


## Centro del ojo, en coordenadas globales.
func eye_global() -> Vector2:
	return to_global(_eye_at)


func is_dead() -> bool:
	return _pose == Pose.DEAD


func _process(delta: float) -> void:
	delta = minf(delta, MAX_STEP)
	_time += delta
	_drain = move_toward(_drain, 0.0 if _can_inject() else 1.0, delta * DRAIN_SPEED)
	var moved := _frame_motion()
	_fade_trail(delta)
	if _pose == Pose.DEAD:
		_fall_apart(delta)
		queue_redraw()
		return

	_scan_walls()
	_scan_ledges()
	var vel := body.velocity if is_instance_valid(body) else Vector2.ZERO
	# Sin el arrastre de las cintas: llevada por una, ni se gira ni rueda
	if is_instance_valid(body) and body.has_method("own_velocity"):
		vel = body.own_velocity()
	var on_floor := body.is_on_floor() if is_instance_valid(body) else true
	if absf(vel.x) > MOVING_SPEED:
		_facing = signf(vel.x)

	_update_drift(vel, on_floor, delta)
	_update_shape(vel, on_floor, delta)
	# El suelo solo cuenta mientras es una bola y el cuerpo lo pisa
	_move_bits(moved, _pose == Pose.AUTO and on_floor, delta)
	_update_eye(vel, delta)
	_shed_trail(vel.length(), delta)
	queue_redraw()


## Lo que se ha desplazado el cuerpo desde el fotograma anterior. Un salto
## grande es que lo han recolocado (portal, reinicio): no cuenta como movimiento.
func _frame_motion() -> Vector2:
	var moved := global_position - _last_global
	_last_global = global_position
	return Vector2.ZERO if moved.length() > TELEPORT_DISTANCE else moved


## Por el aire el ojo pesa y los bits flotan: cuanto más deprisa va, más atrás
## se quedan los del borde, y la bola se afila hacia donde se mueve.
func _update_drift(vel: Vector2, on_floor: bool, delta: float) -> void:
	var want := Vector2.ZERO
	var speed := vel.length()
	if _pose == Pose.AUTO and not on_floor and speed > DRIFT_START:
		want = vel / speed * smoothstep(DRIFT_START, DRIFT_FULL, speed)
	# Se afila poco a poco y se recoge deprisa al frenar o tocar suelo
	var rate := 5.0 if want.length_squared() > _drift.length_squared() else 9.0
	if on_floor:
		rate = 40.0 # al tocar suelo la cola cae sobre la bola, no se queda de pie
	_drift = _drift.lerp(want, _ease(rate, delta))
	if _drift.length_squared() < 0.0004:
		_drift = Vector2.ZERO


## Actualiza giro, asentamiento y estiramiento de la bola según cómo se mueve el cuerpo.
func _update_shape(vel: Vector2, on_floor: bool, delta: float) -> void:
	var stretch := Vector2.ONE
	if _pose != Pose.AUTO:
		_was_airborne = false
	elif on_floor:
		if _was_airborne:
			_land()
		_roll += vel.x / radius * delta
		# Quieta se posa como un slime; al rodar se recoge en bola
		var moving := clampf(absf(vel.x) / 90.0, 0.0, 1.0)
		_settle = lerpf(_settle, (1.0 - 0.75 * moving) * slump, _ease(5.0, delta))
		var wobble := 0.035 * sin(_time * 2.2)
		stretch = Vector2(1.0 + 0.32 * _settle - wobble, 1.0 - 0.3 * _settle + wobble)
		_was_airborne = false
	else:
		_settle = lerpf(_settle, 0.0, _ease(10.0, delta))
		_roll += (vel.x / radius * 0.6 + _facing * 1.5) * delta
		# En el aire se estira en vertical, más cuanto más deprisa sube o cae
		var pull := clampf(absf(vel.y) / 300.0, 0.0, 1.0)
		stretch = Vector2(1.0 - 0.2 * pull, 1.0 + 0.3 * pull)
		_was_airborne = true
	_squash = _squash.lerp(stretch, _ease(12.0, delta))


## Centro de la bola: aplastada, baja para seguir apoyada en el suelo.
func _ball_offset() -> Vector2:
	return Vector2(0.0, (1.0 - _squash.y) * radius)


## Mueve cada bit: los desprendidos caen; los demás persiguen su sitio con un
## muelle, pesan, y chocan con las paredes y (si [param grounded]) con el suelo.
func _move_bits(moved: Vector2, grounded: bool, delta: float) -> void:
	var arrow := _pose == Pose.ARROW
	var offset := _ball_offset()
	var breathe := 1.0 + 0.04 * sin(_time * 2.6)
	var drift := 0.0 if arrow else _drift.length()
	var drift_dir := _drift / drift if drift > 0.0 else Vector2.RIGHT
	var ceiling := _ceiling + WALL_GAP
	for i in _pos.size():
		if _live[i] == 0:
			_drop_shed_bit(i, moved, delta)
			continue
		var r := _r[i]
		var target: Vector2
		var stiffness: float
		var lag: float
		if arrow:
			var back := r * r
			target = _arrow_target(i, back, _aim)
			stiffness = lerpf(320.0, 120.0, back)
			lag = 0.7 * back * looseness
		else:
			target = _ball_target(i, offset, breathe, grounded)
			stiffness = lerpf(320.0, 80.0, r)
			lag = r * r * r * looseness
			if drift > 0.0:
				var back := r * r
				target = target.lerp(_arrow_target(i, back, drift_dir), drift)
				stiffness = lerpf(stiffness, lerpf(320.0, 120.0, back), drift)
				lag = lerpf(lag, 0.7 * back * looseness, drift)
			target = _pile_at_walls(target)
			if grounded:
				target = _droop_over_ledge(target)
		# Los bits sueltos se quedan atrás cuando el cuerpo se mueve
		var p := _pos[i] - moved * lag
		var v := _vel[i] + (target - p) * stiffness * delta
		# Pesan: los del borde cuelgan y se posan
		v.y += bit_gravity * r * delta
		v *= exp(-lerpf(20.0, 9.0, r) * delta)
		p += v * delta
		if p.x > _wall_right - WALL_GAP:
			p.x = _wall_right - WALL_GAP
			v = Vector2(minf(v.x, 0.0), v.y - absf(v.x) * 0.5)
		elif p.x < _wall_left + WALL_GAP:
			p.x = _wall_left + WALL_GAP
			v = Vector2(maxf(v.x, 0.0), v.y - absf(v.x) * 0.5)
		if p.y < ceiling:
			p.y = ceiling
			v.y = maxf(v.y, 0.0)
		if grounded and p.y > _floor_y():
			if p.x > _ledge_right:
				# Fuera del borde no hay suelo; por debajo, la pared de la plataforma
				if _pos[i].x > _ledge_right:
					pass
				else:
					p.y = _floor_y()
					v.y = minf(v.y, 0.0) * 0.3
			elif p.x < _ledge_left:
				if _pos[i].x < _ledge_left:
					pass
				else:
					p.y = _floor_y()
					v.y = minf(v.y, 0.0) * 0.3
			elif _pos[i].y > _floor_y() + 0.5:
				# Ya colgaba por fuera: no se cuela bajo la plataforma, se queda en su canto
				p.x = _ledge_right if absf(_pos[i].x - _ledge_right) < absf(_pos[i].x - _ledge_left) else _ledge_left
				v.x = 0.0
			else:
				p.y = _floor_y()
				v.y = minf(v.y, 0.0) * 0.3
				v.x *= 0.9
		_pos[i] = p
		_vel[i] = v


## Altura local a la que se posan los bits sobre el suelo que pisa el cuerpo.
func _floor_y() -> float:
	return radius - WALL_GAP


## Un bit desprendido por el daño: cae y se apaga.
func _drop_shed_bit(i: int, moved: Vector2, delta: float) -> void:
	if _alpha[i] <= 0.0:
		return
	_vel[i] += Vector2(0.0, 220.0) * delta
	_pos[i] += _vel[i] * delta - moved
	_alpha[i] = maxf(_alpha[i] - delta * 1.4, 0.0)


## Sitio del bit [param i] en la flecha del salto de posesión: un triángulo con
## la punta hacia donde va. El ojo va en la punta, con los bits del núcleo
## pegados a él; los del borde ([param back] cerca de 1) se abren hasta formar
## la base, detrás.
func _arrow_target(i: int, back: float, direction: Vector2) -> Vector2:
	var side := sin(_a[i]) * (0.12 + 0.88 * back)
	side *= 1.0 + 0.3 * sin(_time * 16.0 + _phase[i]) * back
	var flip := -1.0 if direction.x < 0.0 else 1.0
	return Vector2(radius * (1.0 - 2.8 * back), side * radius * 0.75 * flip).rotated(direction.angle())


## Sitio del bit [param i] en la bola: gira con ella, respira y, posada en el
## suelo, se abre por abajo en una base ancha y plana.
func _ball_target(i: int, offset: Vector2, breathe: float, grounded: bool) -> Vector2:
	var reach := _r[i] * radius * breathe * (1.0 + 0.07 * sin(_time * 3.1 + _phase[i]))
	var target := Vector2.from_angle(_a[i] + _roll) * reach * _squash + offset
	if grounded:
		var low := clampf(target.y / radius, 0.0, 1.0)
		target.x *= 1.0 + 0.45 * _settle * low * low
		target.y = minf(target.y, _floor_y())
	return target


## Lo que asoma más allá del borde de la plataforma se descuelga: cuanto más
## fuera, más abajo, como una gota a punto de caer.
func _droop_over_ledge(target: Vector2) -> Vector2:
	var over := 0.0
	if target.x > _ledge_right:
		over = target.x - _ledge_right
	elif target.x < _ledge_left:
		over = _ledge_left - target.x
	if over <= 0.0:
		return target
	return Vector2(target.x - signf(target.x) * over * 0.2, target.y + minf(over * 0.8, radius * 0.6))


## Lo que no cabe contra una pared se amontona hacia arriba, y lo que no cabe
## bajo un techo se queda debajo: el resto lo resuelven los choques de cada bit.
func _pile_at_walls(target: Vector2) -> Vector2:
	if target.x > _wall_right - WALL_GAP:
		var over := target.x - (_wall_right - WALL_GAP)
		target = Vector2(_wall_right - WALL_GAP - over * 0.2, target.y - over * 1.5)
	elif target.x < _wall_left + WALL_GAP:
		var over := _wall_left + WALL_GAP - target.x
		target = Vector2(_wall_left + WALL_GAP + over * 0.2, target.y - over * 1.5)
	target.y = maxf(target.y, _ceiling + WALL_GAP)
	return target


## El ojo mira hacia donde va o, quieto, hacia el cursor; en el salto de
## posesión se adelanta a la cabeza de la estela. También parpadea.
func _update_eye(vel: Vector2, delta: float) -> void:
	var speed := vel.length()
	var want := vel / maxf(speed, 1.0) if speed > 20.0 else (get_global_mouse_position() - global_position).limit_length(80.0) / 80.0
	_look = _look.lerp(want, _ease(8.0, delta))
	var eye_target := _aim * radius * 1.1 if _pose == Pose.ARROW else _ball_offset() + _look * 3.0
	if _pose == Pose.AUTO and _drift != Vector2.ZERO:
		# Cayendo deprisa el ojo va en cabeza, como en el salto
		var drift := _drift.length()
		eye_target = eye_target.lerp(_drift / drift * radius * 1.1, drift)
	_eye_at = _eye_at.lerp(eye_target, _ease(30.0, delta))
	_eye_alpha = minf(_eye_alpha + delta * 3.0, 1.0)
	_blink_in -= delta
	if _blink_in < -BLINK_TIME:
		_blink_in = randf_range(1.5, 4.0)


## Al ir deprisa va soltando bits del borde como rastro.
func _shed_trail(speed: float, delta: float) -> void:
	_trail_in -= delta
	if speed <= 70.0 or _trail_in > 0.0:
		return
	_trail_in = 0.03
	var pick := randi_range(0, _pos.size() >> 2) # de los de fuera
	_trail_pos.append(to_global(_pos[pick]))
	_trail_life.append(TRAIL_LIFE)


## Factor para acercarse a un objetivo con [method lerp] a [param rate] por
## segundo, igual a cualquier velocidad de fotogramas.
func _ease(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


## Busca la pared más cercana a cada lado, a dos alturas de la bola.
func _scan_walls() -> void:
	_wall_left = -INF
	_wall_right = INF
	_ceiling = -INF
	# En el salto de posesión es una estela: no se apila contra nada
	if _pose != Pose.AUTO or not is_inside_tree() or not is_instance_valid(body):
		return
	var space := get_world_2d().direct_space_state
	var reach := radius * 2.2
	# Techo: en un pasadizo bajo la bola no cabe entera y se aplasta contra él
	var up := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0.0, -radius * 1.6), wall_mask, [body.get_rid()])
	var roof := space.intersect_ray(up)
	if not roof.is_empty() and not OneWayPlatforms.is_one_way_at(roof["collider"] as TileMapLayer, roof["position"], roof["normal"]):
		_ceiling = (roof["position"] as Vector2).y - global_position.y
	# Las paredes se buscan dentro del hueco libre: un rayo lanzado desde dentro
	# del techo chocaba con el tile de al lado y la bola se quedaba hecha un palo
	var top := maxf(-radius * 0.5, _ceiling + 2.0)
	for height: float in [top, maxf(radius * 0.5, top)]:
		var from := global_position + Vector2(0.0, height)
		for side: float in [-1.0, 1.0]:
			var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(side * reach, 0.0), wall_mask, [body.get_rid()])
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				continue
			# Las plataformas atravesables no son pared
			var layer := hit["collider"] as TileMapLayer
			if layer and OneWayPlatforms.is_one_way_at(layer, hit["position"], hit["normal"]):
				continue
			var x: float = (hit["position"] as Vector2).x - global_position.x
			if side > 0.0:
				_wall_right = minf(_wall_right, x)
			else:
				_wall_left = maxf(_wall_left, x)


## Busca dónde se acaba el suelo a cada lado: rayos hacia abajo cada pocos
## píxeles a lo ancho de la bola. El suelo va del primero que toca al último;
## si toca en el extremo, por ese lado sigue.
func _scan_ledges() -> void:
	_ledge_left = -INF
	_ledge_right = INF
	if _pose != Pose.AUTO or not is_inside_tree() or not is_instance_valid(body) or not body.is_on_floor():
		return
	var space := get_world_2d().direct_space_state
	var step := 3.0
	var reach := ceilf(radius * 1.6 / step) * step
	var first := INF
	var last := -INF
	var x := -reach
	while x <= reach:
		if x > _wall_left and x < _wall_right:
			var from := global_position + Vector2(x, 0.0)
			var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, radius + 6.0), wall_mask, [body.get_rid()])
			if not space.intersect_ray(query).is_empty():
				first = minf(first, x)
				last = maxf(last, x)
		x += step
	if first == INF:
		return
	if first > -reach and first - step > _wall_left:
		_ledge_left = first
	if last < reach and last + step < _wall_right:
		_ledge_right = last


func _land() -> void:
	_squash = Vector2(1.45, 0.55)
	Sfx.play(self, Sfx.Id.LAND, global_position)
	for i in _pos.size():
		if _pos[i].y > 0.0:
			_vel[i] += Vector2(signf(_pos[i].x) * 110.0 * _r[i], -70.0 * _r[i])


func _fall_apart(delta: float) -> void:
	for i in _pos.size():
		_vel[i] += Vector2(0.0, 170.0) * delta
		_pos[i] += _vel[i] * delta
		_alpha[i] = maxf(_alpha[i] - delta * (0.45 + 0.6 * absf(sin(_phase[i]))), 0.0)
	# El ojo no se apaga: cae, rebota un poco y se queda en el suelo, cerrado
	_eye_alpha = 1.0
	_eye_at = to_local(_eye_global)
	if _eye_resting:
		return
	_eye_vel.y += 420.0 * delta
	_eye_global += _eye_vel * delta
	_look = _look.lerp(Vector2.DOWN, 1.0 - exp(-6.0 * delta))
	if _eye_global.y > _eye_floor - 4.0:
		_eye_global.y = _eye_floor - 4.0
		if _eye_vel.y > 60.0:
			_eye_vel = Vector2(_eye_vel.x * 0.6, -_eye_vel.y * 0.35)
		else:
			_eye_vel = Vector2.ZERO
			_eye_resting = true
			_blink_in = -1.0 # se queda cerrado


func _fade_trail(delta: float) -> void:
	var i := 0
	while i < _trail_life.size():
		_trail_life[i] -= delta
		if _trail_life[i] <= 0.0:
			_trail_life.remove_at(i)
			_trail_pos.remove_at(i)
		else:
			i += 1


## ¿Está listo el salto de posesión? Mientras se apunta o se va en pleno
## salto cuenta como listo: el enfriamiento ya corre, pero se está usando.
func _can_inject() -> bool:
	if not is_instance_valid(_possession):
		_possession = PossessionComponent.of(body)
		if _possession == null:
			return true
	return _possession.can_dash() or _possession.is_aiming or _possession.is_dashing


## Color de un bit según lo cargado que esté el salto: sin él, tira a gris.
func _tinted(color: Color) -> Color:
	if _drain <= 0.0:
		return color
	var gray := color.get_luminance()
	return color.lerp(Color(gray, gray, gray, color.a), _drain * drained_gray)


func _draw() -> void:
	# Masa oscura de fondo: da cuerpo a la bola sin dejar de verse los bits
	if _pose == Pose.AUTO:
		draw_set_transform(Vector2(0.0, (1.0 - _squash.y) * radius), 0.0, _squash)
		_draw_disc(radius * (0.8 + 0.1 * _settle) * lerpf(0.55, 1.0, _mass) * (1.0 - 0.6 * _drift.length()), Color(_tinted(palette[0]), 0.4 * lerpf(0.5, 1.0, _mass) * (1.0 - _drift.length())), maxf(_wall_left, _ledge_left) / _squash.x, minf(_wall_right, _ledge_right) / _squash.x, (_ceiling - (1.0 - _squash.y) * radius) / _squash.y)
		draw_set_transform(Vector2.ZERO)
	for i in _trail_pos.size():
		var at := to_local(_trail_pos[i]).floor()
		draw_rect(Rect2(at, Vector2(2, 2)), Color(_tinted(palette[3]), _trail_life[i] / TRAIL_LIFE * 0.8))
	for i in _pos.size():
		if _alpha[i] <= 0.0:
			continue
		var size := float(_size[i])
		var color := _tinted(palette[_tone[i]])
		# Destellos: de vez en cuando un bit se enciende
		if sin(_time * 5.0 + _phase[i] * 9.0) > 0.93:
			color = spark_color
		color.a = _alpha[i]
		draw_rect(Rect2((_pos[i] - Vector2(size, size) * 0.5).floor(), Vector2(size, size)), color)
	_draw_eye()


## Disco de píxeles enteros (sin suavizar), centrado en el origen.
## No pinta fuera de [param min_x]..[param max_x] (las paredes).
func _draw_disc(disc_radius: float, color: Color, min_x: float = -INF, max_x: float = INF, min_y: float = -INF) -> void:
	var rows := int(disc_radius)
	for y in range(-rows, rows + 1):
		if y < min_y:
			continue
		var half := floorf(sqrt(disc_radius * disc_radius - y * y))
		var left := maxf(-half, min_x)
		var right := minf(half, max_x)
		if right > left:
			draw_rect(Rect2(left, y, right - left, 1.0), color)


func _draw_eye() -> void:
	if _eye_alpha <= 0.0:
		return
	var at := _eye_at.floor()
	var dark := Color(0.03, 0.08, 0.3, _eye_alpha)
	var white := Color(spark_color, _eye_alpha)
	draw_rect(Rect2(at + Vector2(-4, -3), Vector2(8, 6)), dark)
	draw_rect(Rect2(at + Vector2(-3, -4), Vector2(6, 8)), dark)
	if _blink_in < 0.0:
		draw_rect(Rect2(at + Vector2(-3, 0), Vector2(6, 1)), white)
		return
	draw_rect(Rect2(at + Vector2(-3, -2), Vector2(6, 4)), white)
	draw_rect(Rect2(at + Vector2(-2, -3), Vector2(4, 6)), white)
	var pupil := at + (_look * 1.5).round()
	draw_rect(Rect2(pupil + Vector2(-1, -1), Vector2(2, 2)), dark)
