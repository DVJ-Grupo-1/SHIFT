class_name EnergyBall
extends Area2D

@export var speed: float = 450.0
@export var max_lifetime: float = 4.0

@onready var hitbox: HitboxComponent = $HitboxComponent
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D
var direction: Vector2 = Vector2.RIGHT

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if hitbox:
		hitbox.area_entered.connect(_on_hitbox_area_entered)
	animated_sprite.play("idle")
	add_child(GlowLight.create(ParticleFX.ENEMY_COLOR, 36.0, 0.9))

	# Seguridad por si queda dando vueltas fuera de vista
	get_tree().create_timer(max_lifetime, false).timeout.connect(queue_free)

func setup(shoot_direction: Vector2, shooter_team: TeamComponent) -> void:
	direction = shoot_direction.normalized()
	rotation = direction.angle()
	# Copia propia del bando: la bola no depende de que la torreta siga viva ni
	# cambia de bando si poseen la torreta en pleno vuelo
	var own_hitbox := get_node_or_null("HitboxComponent") as HitboxComponent
	if own_hitbox and is_instance_valid(shooter_team):
		own_hitbox.team = ProjectileTeam.copy_for(self, shooter_team)

func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	if OneWayPlatforms.projectile_hits_tiles(self, direction):
		_explode()

func _on_body_entered(_body: Node2D) -> void:
	# Los tiles se comprueban cada frame (para atravesar plataformas desde abajo)
	if _body is CharacterBody2D or _body is TileMapLayer:
		return
	_explode()

func _on_hitbox_area_entered(area: Area2D) -> void:
	# Solo se destruye si golpea a alguien del bando contrario (ignora a la propia torreta)
	if area is HurtboxComponent and hitbox and is_instance_valid(hitbox.team):
		# Un cuerpo ya muerto no para la bola: la deja pasar
		var dead: bool = area.health != null and area.health.was_already_dead()
		if area.team and hitbox.team.is_hostile_to(area.team) and not dead:
			_explode()

func _explode() -> void:
	var color := ParticleFX.team_color(hitbox.team if hitbox and is_instance_valid(hitbox.team) else null)
	ParticleFX.burst(self, ParticleFX.Kind.IMPACT, global_position, direction, color)
	Sfx.play(self, Sfx.Id.IMPACT, global_position, 1.3)
	queue_free()
