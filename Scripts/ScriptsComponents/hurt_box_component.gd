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
	if hitbox.hits_everyone or (team and hitbox.team and team.is_hostile_to(hitbox.team)):
		if health:
			var was_dead := health.is_dead
			health.take_damage(hitbox.damage)
			if not was_dead:
				var push_dir := (global_position - hitbox.global_position).normalized()
				ParticleFX.burst(self, ParticleFX.Kind.HIT, global_position, push_dir, ParticleFX.team_color(team))
				AlertDirector.shake_camera(self, 2.5)
		hit_received.emit(hitbox)
