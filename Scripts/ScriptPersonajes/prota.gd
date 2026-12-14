class_name Prota
extends CharacterBody2D

## Distancia máxima, en píxeles, que baja al empezar para apoyarse en el suelo.
const MAX_DROP := 2000.0

@export var health_comp: HealthComponent
@onready var animated_sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D2") as AnimatedSprite2D


func _ready() -> void:
	if not health_comp:
		health_comp = get_node_or_null("HealthComponent") as HealthComponent
	if health_comp and not health_comp.died.is_connected(_on_died):
		health_comp.died.connect(_on_died)
	# Las plataformas atravesables necesitan más margen del que traen los tiles
	OneWayPlatforms.widen_margins(self)
	# Las trampas de tiles (pinchos, láseres) necesitan un gestor por nivel
	TileHazards.ensure.call_deferred(self)
	# Interfaz de partida (vida, objetivo, pausa...)
	GameHUD.ensure.call_deferred(self)
	# Si la zona tiene partida guardada (punto de guardado), se retoma desde ahí
	ZoneState.restore.call_deferred(self)
	# Arranque en quieto y pantallas de derrota y victoria
	LevelFlow.ensure.call_deferred(self)
	# Empieza siempre con los pies en el suelo, esté donde esté colocado en la escena
	_drop_to_floor.call_deferred()


## Baja al jugador hasta el suelo que tenga debajo. Hace falta porque el nivel
## arranca congelado: si no, se quedaría flotando hasta la primera acción.
func _drop_to_floor() -> void:
	# Un frame de física: las colisiones del nivel ya están registradas y cualquier
	# recolocación (punto de guardado, vuelta al lobby) ya se ha aplicado
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var start := global_position
	if move_and_collide(Vector2.DOWN * MAX_DROP) == null:
		# No hay suelo debajo: se queda donde lo pusieron
		global_position = start
		SpawnTerminal.ensure(self)
		return
	# Un movimiento tan largo solo se resuelve con unos píxeles de precisión:
	# se remata con pasos cortos hasta quedar apoyado
	for step: float in [16.0, 2.0, 0.25]:
		move_and_collide(Vector2.DOWN * step)
	velocity = Vector2.ZERO
	reset_physics_interpolation()
	# Ya en su sitio: empieza escondido en una terminal de pared hasta la primera acción
	SpawnTerminal.ensure(self)


## Reproduce una animación del protagonista si existe. Con [param facing]
## distinto de 0 orienta además el sprite (negativo = izquierda).
func play_animation(animation: StringName, facing: float = 0.0) -> void:
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return
	if facing != 0.0:
		animated_sprite.flip_h = facing < 0.0
	if animated_sprite.sprite_frames.has_animation(animation) and animated_sprite.animation != animation:
		animated_sprite.play(animation)


## Apunta el sprite hacia [param direction]: la flecha del salto de posesión
## sigue la trayectoria. [method level_sprite] lo deja otra vez derecho.
func aim_sprite(direction: Vector2) -> void:
	if animated_sprite == null or direction.length_squared() < 1.0:
		return
	animated_sprite.flip_h = false
	animated_sprite.flip_v = direction.x < 0.0
	animated_sprite.rotation = direction.angle()


func level_sprite() -> void:
	if animated_sprite == null:
		return
	if animated_sprite.flip_v:
		animated_sprite.flip_h = true
	animated_sprite.flip_v = false
	animated_sprite.rotation = 0.0


func _on_died() -> void:
	if animated_sprite and animated_sprite.sprite_frames and animated_sprite.sprite_frames.has_animation("Muerte"):
		animated_sprite.play("Muerte")
