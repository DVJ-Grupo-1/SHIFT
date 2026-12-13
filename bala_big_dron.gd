extends Area2D
## Proyectil de plasma (BigDron / Robocop). ProjectileAttackComponent le asigna
## dirección, velocidad y el bando de su HitboxComponent al dispararlo.

var direction: Vector2 = Vector2.RIGHT
var speed: float = 50.0

@export var anim: AnimatedSprite2D
@export var lifetime: float = 3.0

@onready var _hitbox: HitboxComponent = get_node_or_null("HitboxComponent") as HitboxComponent


func _ready() -> void:
	# Se autodestruye si no choca con nada tras unos segundos
	get_tree().create_timer(lifetime).timeout.connect(queue_free)
	body_entered.connect(_on_body_entered)
	if _hitbox:
		_hitbox.area_entered.connect(_on_hitbox_area_entered)
	if anim:
		anim.play("piun")
	add_child(GlowLight.create(ParticleFX.ENEMY_COLOR, 36.0, 0.9))


func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	if OneWayPlatforms.projectile_hits_tiles(self, direction):
		_explode()


func _on_body_entered(body: Node2D) -> void:
	# A los personajes los resuelve el hitbox por bandos, y los tiles se comprueban
	# cada frame (para dejar pasar por las plataformas atravesables desde abajo)
	if body is CharacterBody2D or body is TileMapLayer:
		return
	_explode()


func _on_hitbox_area_entered(area: Area2D) -> void:
	# Solo se destruye al golpear a alguien del bando contrario (ignora a quien lo disparó)
	var hurtbox := area as HurtboxComponent
	if hurtbox and hurtbox.team and _hitbox.team and _hitbox.team.is_hostile_to(hurtbox.team):
		_explode()


func _explode() -> void:
	var color := ParticleFX.team_color(_hitbox.team if _hitbox else null)
	ParticleFX.burst(self, ParticleFX.Kind.IMPACT, global_position, direction, color)
	queue_free()
