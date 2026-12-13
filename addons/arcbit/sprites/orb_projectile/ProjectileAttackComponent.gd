class_name ProjectileAttackComponent
extends MeleeAttackComponent

@export var projectile_scene: PackedScene
@export var muzzle: Node2D # Punto de salida del disparo (si se deja vacío, sale desde este nodo)
@export var team_comp: TeamComponent # Bando del enemigo (para que al poseerlo dispare a otros enemigos)
@export var projectile_speed: float = 50.0
@export var spawn_delay: float = 0.5 # Segundos de espera antes de soltar el proyectil (para cuadrar con la animación)

func _ready() -> void:
	super._ready()

func try_attack(direction: Vector2) -> void:
	if not can_attack or not projectile_scene:
		return

	can_attack = false
	is_attacking = true
	
	var aim_dir := direction.normalized() if direction != Vector2.ZERO else Vector2.RIGHT

	# 1. Dispara la señal para que AnimationComponent reproduzca "attack"
	attack_started.emit(aim_dir)
	
	# 2. Espera opcional por si la animación tiene fotogramas de preparación antes de lanzar
	if spawn_delay > 0.0:
		await get_tree().create_timer(spawn_delay).timeout
		if not is_inside_tree():
			return
	
	# 3. Instanciar y lanzar el proyectil en la escena principal (independiente del enemigo)
	
	_spawn_projectile(aim_dir)

	# 4. Mantener la postura de ataque durante attack_duration
	await get_tree().create_timer(attack_duration).timeout
	if not is_inside_tree():
		return

	is_attacking = false
	attack_finished.emit()

	# 5. Enfriamiento antes del siguiente disparo
	await get_tree().create_timer(cooldown).timeout
	if is_inside_tree():
		can_attack = true

func _spawn_projectile(aim_dir: Vector2) -> void:
	var projectile := projectile_scene.instantiate()
	var spawn_pos := muzzle.global_position if muzzle else global_position

	# Lo añadimos a la escena actual para que no se mueva ni gire arrastrado por el enemigo
	get_tree().current_scene.add_child(projectile)

	if projectile is Node2D:
		projectile.global_position = spawn_pos
		projectile.rotation = aim_dir.angle()

	# Pasar dirección y velocidad al proyectil
	if projectile.has_method("launch"):
		projectile.launch(aim_dir, projectile_speed)
	else:
		if "direction" in projectile:
			projectile.direction = aim_dir
		if "speed" in projectile:
			projectile.speed = projectile_speed

	# Heredar el bando del disparador (clave cuando el jugador posee al enemigo)
	if team_comp:
		var proj_team := projectile.get_node_or_null("TeamComponent") as TeamComponent
		if proj_team:
			proj_team.team = team_comp.team
