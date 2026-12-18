class_name HealthComponent
extends Node

signal health_changed(current_health: float, max_health: float)
signal damaged(amount: float)
signal died

@export var max_health: float = 100.0
## El juego es de morir de un golpe: cualquier daño mata. Desactívalo solo en un
## personaje que deba aguantar varios (entonces cuenta [member max_health]).
@export var one_hit: bool = true

@export_group("Death")
## Explosión de partículas al morir.
@export var death_burst: bool = true
## Segundos hasta retirar al dueño de la escena tras morir (deja ver la animación
## de muerte). Negativo = no retirarlo nunca. Al jugador no se le retira: lo gestiona Prota.
@export var remove_owner_delay: float = 1.2

var current_health: float
var is_dead: bool = false


func _ready() -> void:
	current_health = max_health
	health_changed.emit(current_health, max_health)


func take_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	current_health = 0.0 if one_hit else maxf(current_health - amount, 0.0)
	damaged.emit(amount)
	health_changed.emit(current_health, max_health)

	if current_health == 0.0:
		is_dead = true
		died.emit()
		_handle_death()


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	current_health = minf(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)


func _handle_death() -> void:
	var body := get_parent() as Node2D
	if body == null:
		return

	if death_burst:
		var color := ParticleFX.team_color(body.get_node_or_null("TeamComponent") as TeamComponent)
		ParticleFX.burst(self, ParticleFX.Kind.EXPLOSION, body.global_position, Vector2.UP, color)
		ParticleFX.burst(self, ParticleFX.Kind.SMOKE, body.global_position)
		if not body.is_in_group("player"):
			Sfx.play(self, Sfx.Id.ROBOT_DEATH, body.global_position)
		GlowLight.flash(self, body.global_position, color, 110.0, 0.4)
		AlertDirector.shake_camera(self, 6.0)

	if remove_owner_delay < 0.0 or body.is_in_group("player"):
		return

	await get_tree().create_timer(remove_owner_delay).timeout
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	var tween := body.create_tween()
	tween.tween_property(body, "modulate:a", 0.0, 0.25)
	tween.tween_callback(body.queue_free)
