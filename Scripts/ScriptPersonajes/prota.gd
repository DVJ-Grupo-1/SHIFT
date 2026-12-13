class_name Prota
extends CharacterBody2D

@export var health_comp: HealthComponent
## Segundos entre la muerte y el reinicio del nivel (deja ver la explosión).
@export var respawn_delay: float = 1.2


func _ready() -> void:
	if not health_comp:
		health_comp = get_node_or_null("HealthComponent") as HealthComponent
	if health_comp:
		health_comp.died.connect(_on_died)
	# Las trampas de tiles (pinchos, láseres) necesitan un gestor por nivel
	TileHazards.ensure.call_deferred(self)
	# Interfaz de partida (vida, objetivo, pausa...)
	GameHUD.ensure.call_deferred(self)
	# Si la zona tiene partida guardada (punto de guardado), se retoma desde ahí
	ZoneState.restore.call_deferred(self)


func _on_died() -> void:
	# Sin sistema de vidas ni checkpoints todavía: morir reinicia el nivel actual.
	await get_tree().create_timer(respawn_delay).timeout
	if is_inside_tree():
		get_tree().reload_current_scene()
