class_name Prota
extends CharacterBody2D

@export var health_comp: HealthComponent


func _ready() -> void:
	if not health_comp:
		health_comp = get_node_or_null("HealthComponent") as HealthComponent
	# Las trampas de tiles (pinchos, láseres) necesitan un gestor por nivel
	TileHazards.ensure.call_deferred(self)
	# Interfaz de partida (vida, objetivo, pausa...)
	GameHUD.ensure.call_deferred(self)
	# Si la zona tiene partida guardada (punto de guardado), se retoma desde ahí
	ZoneState.restore.call_deferred(self)
	# Arranque en quieto y pantallas de derrota y victoria
	LevelFlow.ensure.call_deferred(self)
