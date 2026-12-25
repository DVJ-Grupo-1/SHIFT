class_name ProjectileAttackComponent
extends MeleeAttackComponent
## Ataque a distancia: instancia un proyectil en la escena en lugar de activar un hitbox propio.

@export var projectile_scene: PackedScene
@export var muzzle: Node2D # Punto de salida del disparo (si se deja vacío, sale desde este nodo)
@export var team_comp: TeamComponent # Bando del enemigo (para que al poseerlo dispare a otros enemigos)
@export var projectile_speed: float = 50.0
@export var spawn_delay: float = 0.5 # Segundos de espera antes de soltar el proyectil (para cuadrar con la animación)
## Segundos entre un disparo y el siguiente. 0 = lo que sumen spawn_delay,
## attack_duration y cooldown.
@export var fire_interval: float = 0.0
## Velocidad de giro (grados/s) con la que el proyectil persigue al jugador. 0 = va recto.
@export var homing_turn_speed: float = 0.0
## Segundos que vive cada proyectil. 0 = lo que traiga su escena.
@export var projectile_lifetime: float = 0.0

## Retroceso (px/s) que sufre el propio enemigo al disparar por su cuenta. 0 = ninguno.
@export var recoil: float = 0.0

@export_group("Possessed")
## Multiplica la velocidad del proyectil cuando dispara el bando del jugador.
@export var possessed_speed_multiplier: float = 1.0
## Segundos que vive cada proyectil cuando dispara el jugador. Negativo = usa projectile_lifetime.
@export var possessed_projectile_lifetime: float = -1.0
## Daño del proyectil cuando dispara el bando del jugador. 0 = el normal.
@export var possessed_damage: float = 0.0
## Espera antes de soltar el proyectil cuando dispara el jugador. Negativo = spawn_delay.
## A 0 el disparo sale en el mismo instante del clic.
@export var possessed_spawn_delay: float = -1.0
## Segundos entre disparos cuando dispara el jugador. 0 = fire_interval.
@export var possessed_fire_interval: float = 0.0
## Cooldown propio cuando dispara el jugador. Negativo = usa cooldown normal.
@export var possessed_cooldown: float = -1.0
## Giro (grados/s) con el que los proyectiles del jugador buscan al enemigo más cercano. 0 = van rectos.
@export var possessed_homing_turn_speed: float = 0.0
## Retroceso (px/s) que recibe el cuerpo al disparar el jugador, en sentido
## contrario al disparo: uno en el aire y otro, menor, con los pies en el suelo.
@export var possessed_recoil_air: float = 0.0
@export var possessed_recoil_ground: float = 0.0

@export_group("Ammo")
## Número de balas del cargador. 1 = disparo normal sin ráfagas de cargador.
@export_range(1, 20) var magazine_size: int = 1
## Retardo entre disparos consecutivos mientras queden balas en el cargador.
@export var burst_shot_delay: float = 0.4
## Multiplicador de recarga cuando se vacía el cargador completo (cooldown * balas * 0.75).
@export var empty_reload_multiplier: float = 0.75

@export_group("Shotgun")
## Proyectiles por disparo. Con más de uno se reparten en abanico (escopeta).
@export_range(1, 12) var pellets: int = 1
## Apertura total del abanico, en grados.
@export var spread_degrees: float = 0.0
## Daño de cada proyectil. 0 = el que traiga la escena del proyectil.
@export var projectile_damage: float = 0.0

var _ammo: int = 1
var _regen_timer: float = 0.0


func _ready() -> void:
	super._ready()
	_ammo = maxi(magazine_size, 1)


func _process(delta: float) -> void:
	if magazine_size <= 1 or not _by_player():
		return
	# Si el jugador disparó parte del cargador (aún quedan balas), recarga 1 bala tras cooldown
	if _ammo > 0 and _ammo < magazine_size:
		_regen_timer -= delta * _speed_scale()
		if _regen_timer <= 0.0:
			_ammo += 1
			if _ammo < magazine_size:
				_regen_timer = _effective_cooldown(true)


func cancel_attack() -> void:
	super.cancel_attack()
	_ammo = maxi(magazine_size, 1)
	_regen_timer = 0.0


func try_attack(direction: Vector2) -> void:
	if not can_attack or not projectile_scene:
		return
	if magazine_size > 1:
		_try_magazine_attack(direction)
		return

	var aim_dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	var by_player := _by_player()
	var delay := spawn_delay
	if by_player and possessed_spawn_delay >= 0.0:
		delay = possessed_spawn_delay

	# 1. Avisa a AnimationComponent / GunComponent para que reproduzcan el ataque
	var token := _begin_attack(aim_dir)

	# 2. Espera opcional por si la animación tiene fotogramas de preparación antes de lanzar
	if delay > 0.0 and not await _wait(delay, token):
		return

	# 3. Instancia los proyectiles en la escena principal (independientes del enemigo)
	_fire_pellets(aim_dir, by_player)

	# 4. Mantiene la postura de ataque y 5. espera antes del siguiente disparo.
	# Con una cadencia fija, el descanso es lo que falte hasta completarla.
	var hold := attack_duration
	var rest := _effective_cooldown(by_player)
	var interval := fire_interval
	if by_player and possessed_fire_interval > 0.0:
		interval = possessed_fire_interval
	if interval > 0.0:
		hold = minf(hold, maxf(interval - delay, 0.0))
		rest = maxf(interval - delay - hold, 0.0)

	if hold > 0.0 and not await _wait(hold, token):
		return
	_end_attack()

	if rest <= 0.0 or await _wait(rest, token):
		can_attack = true


func _try_magazine_attack(direction: Vector2) -> void:
	var by_player := _by_player()
	if _ammo <= 0:
		return

	if not by_player:
		# Enemigo: siempre vacía todo el cargador con burst_shot_delay entre balas y luego recarga
		var shots_to_fire := _ammo
		var token := _begin_attack(direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT)
		for shot_idx in shots_to_fire:
			var aim_dir := _current_enemy_aim(direction)
			if shot_idx > 0:
				attack_started.emit(aim_dir)
			if spawn_delay > 0.0 and not await _wait(spawn_delay, token):
				return
			_fire_pellets(aim_dir, false)
			_ammo = maxi(_ammo - 1, 0)
			if shot_idx < shots_to_fire - 1 and burst_shot_delay > 0.0:
				if not await _wait(burst_shot_delay, token):
					return
		_end_attack()
		var reload_time := _effective_cooldown(false) * float(shots_to_fire) * empty_reload_multiplier
		if reload_time <= 0.0 or await _wait(reload_time, token):
			_ammo = maxi(magazine_size, 1)
			can_attack = true
		return

	# Jugador: puede disparar bala a bala con burst_shot_delay; si vacía el cargador tarda
	# cooldown * magazine_size * empty_reload_multiplier, si no la bala faltante se recarga en cooldown.
	var aim_dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT
	var delay := possessed_spawn_delay if possessed_spawn_delay >= 0.0 else spawn_delay
	var token := _begin_attack(aim_dir)
	if delay > 0.0 and not await _wait(delay, token):
		return

	_fire_pellets(aim_dir, true)
	_ammo = maxi(_ammo - 1, 0)
	_end_attack()

	if _ammo > 0:
		_regen_timer = _effective_cooldown(true)
		if burst_shot_delay <= 0.0 or await _wait(burst_shot_delay, token):
			can_attack = true
	else:
		_regen_timer = 0.0
		var full_reload := _effective_cooldown(true) * float(maxi(magazine_size, 1)) * empty_reload_multiplier
		if full_reload <= 0.0 or await _wait(full_reload, token):
			_ammo = maxi(magazine_size, 1)
			can_attack = true


func _fire_pellets(aim_dir: Vector2, by_player: bool) -> void:
	for i in pellets:
		var offset := 0.0
		if pellets > 1:
			offset = deg_to_rad(spread_degrees) * (float(i) / (pellets - 1) - 0.5)
		_spawn_projectile(aim_dir.rotated(offset))
	var spawn_pos := muzzle.global_position if muzzle else global_position
	ParticleFX.burst(self, ParticleFX.Kind.MUZZLE, spawn_pos, aim_dir, _fx_color())
	Sfx.play(self, Sfx.Id.SHOTGUN if pellets > 1 else Sfx.Id.PULSE, spawn_pos)
	_apply_recoil(aim_dir, by_player)


func _effective_cooldown(by_player: bool) -> float:
	if by_player and possessed_cooldown >= 0.0:
		return possessed_cooldown
	return cooldown


func _current_enemy_aim(fallback: Vector2) -> Vector2:
	var player := get_tree().get_first_node_in_group("player") as Node2D if is_inside_tree() else null
	if is_instance_valid(player):
		var origin := muzzle.global_position if muzzle else global_position
		var dir := player.global_position - origin
		if dir != Vector2.ZERO:
			return dir.normalized()
	return fallback.normalized() if fallback != Vector2.ZERO else Vector2.RIGHT


func _by_player() -> bool:
	return team_comp != null and team_comp.team == TeamComponent.Team.PLAYER


## Empuja al cuerpo en sentido contrario al disparo.
func _apply_recoil(aim_dir: Vector2, by_player: bool) -> void:
	var body := get_parent() as CharacterBody2D
	if body == null:
		return
	var strength := recoil
	if by_player:
		strength = possessed_recoil_ground if body.is_on_floor() else possessed_recoil_air
	if strength <= 0.0:
		return
	if by_player:
		AlertDirector.shake_camera(self, minf(strength / 80.0, 3.0))
	for child in body.get_children():
		if child is VelocityComponent:
			child.add_recoil(-aim_dir * strength)
			return
	body.velocity -= aim_dir * strength


func _spawn_projectile(aim_dir: Vector2) -> void:
	var projectile := projectile_scene.instantiate()
	var spawn_pos := muzzle.global_position if muzzle else global_position
	var by_player := _by_player()

	var life := projectile_lifetime
	if by_player and possessed_projectile_lifetime >= 0.0:
		life = possessed_projectile_lifetime
	if life > 0.0 and "lifetime" in projectile:
		projectile.lifetime = life

	# Lo añadimos a la escena actual para que no se mueva ni gire arrastrado por el enemigo
	get_tree().current_scene.add_child(projectile)

	if projectile is Node2D:
		projectile.global_position = spawn_pos
		projectile.rotation = aim_dir.angle()

	var speed := projectile_speed * (possessed_speed_multiplier if by_player else 1.0)

	# Pasar dirección y velocidad al proyectil
	if projectile.has_method("launch"):
		projectile.launch(aim_dir, speed)
	else:
		if "direction" in projectile:
			projectile.direction = aim_dir
		if "speed" in projectile:
			projectile.speed = speed
	if "turn_speed" in projectile:
		projectile.turn_speed = possessed_homing_turn_speed if by_player else homing_turn_speed

	# El proyectil se queda con una copia del bando de quien dispara (clave cuando
	# el jugador posee al enemigo): sin bando el HurtboxComponent ignora el impacto,
	# y con una referencia al del robot fallaría si este muere antes que la bala.
	if team_comp:
		var proj_hitbox := projectile.get_node_or_null("HitboxComponent") as HitboxComponent
		if proj_hitbox:
			proj_hitbox.team = ProjectileTeam.copy_for(projectile, team_comp)
			if projectile_damage > 0.0:
				proj_hitbox.damage = projectile_damage
			if by_player and possessed_damage > 0.0:
				proj_hitbox.damage = possessed_damage


func _fx_color() -> Color:
	return ParticleFX.team_color(team_comp)
