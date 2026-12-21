extends Area2D
## Proyectil de plasma (BigDron / Robocop). ProjectileAttackComponent le asigna
## dirección, velocidad y bando al dispararlo.
##
## El bando es una copia propia: el proyectil sigue siendo de quien lo disparó
## aunque ese robot muera, se libere o cambie de manos por una posesión.
##
## Con [member turn_speed] > 0 es teledirigido: gira poco a poco hacia el rival
## más cercano que tenga a la vista (el jugador si lo dispara un enemigo; un
## enemigo si lo dispara el jugador), sin pasar de esa velocidad de giro. Si no
## ve a ninguno dentro de [member homing_range], sigue recto.

var direction: Vector2 = Vector2.RIGHT
var speed: float = 50.0

@export var anim: AnimatedSprite2D
@export var lifetime: float = 3.0
## Velocidad de giro hacia el objetivo, en grados por segundo. 0 = va recto.
@export var turn_speed: float = 0.0
## Distancia máxima a la que busca objetivo (tiene que verlo: una pared lo tapa).
@export var homing_range: float = 400.0

@onready var _hitbox: HitboxComponent = get_node_or_null("HitboxComponent") as HitboxComponent

var _target: Node2D
var _retarget_in: float = 0.0
var _exploded: bool = false


func _ready() -> void:
	# Se autodestruye si no choca con nada tras unos segundos
	get_tree().create_timer(lifetime, false).timeout.connect(queue_free)
	body_entered.connect(_on_body_entered)
	if _hitbox:
		_hitbox.area_entered.connect(_on_hitbox_area_entered)
	if anim:
		anim.play("piun")
	add_child(GlowLight.create(ParticleFX.ENEMY_COLOR, 36.0, 0.9))


## Bando del proyectil: una copia del de quien dispara, no una referencia a él.
func set_team(shooter_team: TeamComponent) -> void:
	var hitbox := get_node_or_null("HitboxComponent") as HitboxComponent
	if hitbox == null or not is_instance_valid(shooter_team):
		return
	hitbox.team = ProjectileTeam.copy_for(self, shooter_team)


func _physics_process(delta: float) -> void:
	if turn_speed > 0.0:
		_steer(delta)
	position += direction * speed * delta
	if OneWayPlatforms.projectile_hits_tiles(self, direction):
		_explode()


## Gira hacia el objetivo sin pasar de turn_speed.
func _steer(delta: float) -> void:
	_retarget_in -= delta
	if _retarget_in <= 0.0 or not is_instance_valid(_target):
		_retarget_in = 0.25
		# Solo a quien tiene a la vista: si no, se iba contra la pared que los separa
		_target = ProjectileTeam.nearest_rival(self, _team(), homing_range, true)
	if not is_instance_valid(_target):
		return
	var wanted := (ProjectileTeam.aim_point(_target) - global_position).angle()
	var step := deg_to_rad(turn_speed) * delta
	var turn := clampf(angle_difference(direction.angle(), wanted), -step, step)
	direction = direction.rotated(turn)
	rotation = direction.angle()


func _team() -> TeamComponent:
	if _hitbox and is_instance_valid(_hitbox.team):
		return _hitbox.team
	return null


func _on_body_entered(body: Node2D) -> void:
	# A los personajes los resuelve el hitbox por bandos, y los tiles se comprueban
	# cada frame (para dejar pasar por las plataformas atravesables desde abajo)
	if body is CharacterBody2D or body is TileMapLayer:
		return
	_explode()


func _on_hitbox_area_entered(area: Area2D) -> void:
	# Solo se destruye al golpear a alguien del bando contrario (ignora a quien lo disparó)
	var hurtbox := area as HurtboxComponent
	var team := _team()
	if hurtbox == null or hurtbox.team == null or team == null or not team.is_hostile_to(hurtbox.team):
		return
	# Un cuerpo ya muerto no para la bala: la deja pasar
	if hurtbox.health and hurtbox.health.was_already_dead():
		return
	_explode()


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	ParticleFX.burst(self, ParticleFX.Kind.IMPACT, global_position, direction, ParticleFX.team_color(_team()))
	Sfx.play(self, Sfx.Id.IMPACT, global_position)
	queue_free()
