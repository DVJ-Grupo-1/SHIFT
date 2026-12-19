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
	if hitbox.damage <= 0.0:
		return
	if hitbox.hits_everyone or (team and hitbox.team and team.is_hostile_to(hitbox.team)):
		if health:
			var was_dead := health.is_dead
			health.take_damage(_damage_from(hitbox))
			_apply_knockback(hitbox)
			_apply_stun(hitbox)
			if not was_dead:
				var push_dir := (global_position - hitbox.global_position).normalized()
				ParticleFX.burst(self, ParticleFX.Kind.HIT, global_position, push_dir, ParticleFX.team_color(team))
				AlertDirector.shake_camera(self, 2.5)
				_alert_if_attacked_by_player(hitbox)
		hit_received.emit(hitbox)


## Un enemigo golpeado por el bando del jugador sabe quién ha sido: se rompe el
## disfraz del huésped y este enemigo da la alarma.
func _alert_if_attacked_by_player(hitbox: HitboxComponent) -> void:
	if team == null or hitbox.team == null:
		return
	if team.team != TeamComponent.Team.ENEMY or hitbox.team.team != TeamComponent.Team.PLAYER:
		return
	var possession := PossessionComponent.find(self)
	if possession:
		possession.blow_cover()
	var vision := get_parent().get_node_or_null("VisionNode") as VisionNode
	if vision:
		vision.alert()


func _damage_from(hitbox: HitboxComponent) -> float:
	var is_player_side := team != null and team.team == TeamComponent.Team.PLAYER
	if is_player_side and hitbox.player_damage >= 0.0:
		return hitbox.player_damage
	return hitbox.damage


## Empuja al dueño de este hurtbox lejos de quien le ha golpeado.
func _apply_knockback(hitbox: HitboxComponent) -> void:
	if hitbox.knockback <= 0.0:
		return
	var victim := get_parent() as CharacterBody2D
	if victim == null:
		return
	# El origen del golpe es el atacante (dueño del bando del hitbox), no el hitbox:
	# el de un rayo cuelga a lo largo del rayo y puede quedar al otro lado de la víctima
	var source := hitbox.global_position
	if hitbox.team and hitbox.team.get_parent() is Node2D:
		source = (hitbox.team.get_parent() as Node2D).global_position
	Knockback.apply(victim, Knockback.away_from(victim, source, hitbox.knockback))


## Un ataque del jugador con stun_time deja al enemigo golpeado fuera de juego un momento.
func _apply_stun(hitbox: HitboxComponent) -> void:
	if hitbox.stun_time <= 0.0 or team == null or hitbox.team == null:
		return
	if team.team != TeamComponent.Team.ENEMY or hitbox.team.team != TeamComponent.Team.PLAYER:
		return
	if health and health.is_dead:
		return
	var fsm := get_parent().get_node_or_null("StateMachine") as StateMachine
	if fsm and fsm.has_state("IdleState"):
		fsm.transition_to("IdleState", {"stunned": hitbox.stun_time})
