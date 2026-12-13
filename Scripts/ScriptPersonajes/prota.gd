class_name Prota
extends CharacterBody2D

@export var health_comp: HealthComponent
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D2

func _ready() -> void:
	if not health_comp:
		health_comp = get_node_or_null("HealthComponent") as HealthComponent
	if health_comp:
		health_comp.damaged.connect(_on_damaged)
		health_comp.died.connect(_on_died)

func _on_damaged(_amount: float) -> void:
	# Placeholder hasta implementar la lógica completa de muerte/respawn
	print("ahhh")

func _on_died() -> void:
	animated_sprite.play("Muerte")
	pass
