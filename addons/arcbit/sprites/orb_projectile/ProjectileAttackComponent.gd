class_name ProjectileAttackComponent
extends MeleeAttackComponent
## Ataque a distancia: instancia un proyectil en la escena en lugar de activar un hitbox propio.

@export var projectile_scene: PackedScene
@export var muzzle: Node2D # Punto de salida del disparo (si se deja vacío, sale desde este nodo)
@export var team_comp: TeamComponent # Bando del enemigo (para que al poseerlo dispare a otros enemigos)
@export var projectile_speed: float = 50.0
@export var spawn_delay: float = 0.5 # Segundos de espera antes de soltar el proyectil (para cuadrar con la animación)

@export_group("Possessed")
## Multiplica la velocidad del proyectil cuando dispara el bando del jugador.
@export var possessed_speed_multiplier: float = 1.0
## Daño del proyectil cuando dispara el bando del jugador. 0 = el normal.
@export var possessed_damage: float = 0.0

@export_group("Shotgun")
## Proyectiles por disparo. Con más de uno se reparten en abanico (escopeta).
@export_range(1, 12) var pellets: int = 1
## Apertura total del abanico, en grados.
@export var spread_degrees: float = 0.0
## Daño de cada proyectil. 0 = el que traiga la escena del proyectil.
@export var projectile_damage: float = 0.0


func try_attack(direction: Vector2) -> void:
	if not can_attack or not projectile_scene:
		return

	var aim_dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT

	# 1. Avisa a AnimationComponent / GunComponent para que reproduzcan el ataque
	var token := _begin_attack(aim_dir)

	# 2. Espera opcional por si la animación tiene fotogramas de preparación antes de lanzar
	if spawn_delay > 0.0 and not await _wait(spawn_delay, token):
		return

	# 3. Instancia los proyectiles en la escena principal (independientes del enemigo)
	for i in pellets:
		var offset := 0.0
		if pellets > 1:
			offset = deg_to_rad(spread_degrees) * (float(i) / (pellets - 1) - 0.5)
		_spawn_projectile(aim_dir.rotated(offset))
	var spawn_pos := muzzle.global_position if muzzle else global_position
	ParticleFX.burst(self, ParticleFX.Kind.MUZZLE, spawn_pos, aim_dir, _fx_color())

	# 4. Mantiene la postura de ataque durante attack_duration
	if not await _wait(attack_duration, token):
		return
	_end_attack()

	# 5. Enfriamiento antes del siguiente disparo
	if await _wait(cooldown, token):
		can_attack = true


func _spawn_projectile(aim_dir: Vector2) -> void:
	var projectile := projectile_scene.instantiate()
	var spawn_pos := muzzle.global_position if muzzle else global_position

	# Lo añadimos a la escena actual para que no se mueva ni gire arrastrado por el enemigo
	get_tree().current_scene.add_child(projectile)

	if projectile is Node2D:
		projectile.global_position = spawn_pos
		projectile.rotation = aim_dir.angle()

	var by_player := team_comp != null and team_comp.team == TeamComponent.Team.PLAYER
	var speed := projectile_speed * (possessed_speed_multiplier if by_player else 1.0)

	# Pasar dirección y velocidad al proyectil
	if projectile.has_method("launch"):
		projectile.launch(aim_dir, speed)
	else:
		if "direction" in projectile:
			projectile.direction = aim_dir
		if "speed" in projectile:
			projectile.speed = speed

	# Heredar el bando del disparador (clave cuando el jugador posee al enemigo).
	# Sin bando, el HurtboxComponent ignora el impacto y el proyectil no hace daño.
	if team_comp:
		var proj_team := projectile.get_node_or_null("TeamComponent") as TeamComponent
		if proj_team:
			proj_team.team = team_comp.team
		var proj_hitbox := projectile.get_node_or_null("HitboxComponent") as HitboxComponent
		if proj_hitbox and proj_hitbox.team == null:
			proj_hitbox.team = team_comp
		if proj_hitbox and projectile_damage > 0.0:
			proj_hitbox.damage = projectile_damage
		if proj_hitbox and by_player and possessed_damage > 0.0:
			proj_hitbox.damage = possessed_damage


func _fx_color() -> Color:
	return ParticleFX.team_color(team_comp)
