class_name HurtboxComponent
extends Area2D

signal hit_received(hitbox: HitboxComponent)

@export var health: HealthComponent
@export var team: TeamComponent

func _ready() -> void:
	area_entered.connect(_on_area_entered)

func _on_area_entered(area: Area2D) -> void:
	if not (area is HitboxComponent):
		return
	
	var hitbox := area as HitboxComponent
	if team and hitbox.team and team.is_hostile_to(hitbox.team):
		if health:
			health.take_damage(hitbox.damage)
		hit_received.emit(hitbox)
