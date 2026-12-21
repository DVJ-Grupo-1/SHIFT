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
## Segundos tras morir (deja ver la animación de muerte) hasta apagar el cuerpo,
## o retirarlo si [member leave_corpse] está desactivado. Negativo = no tocarlo
## nunca. Al jugador no se le toca: lo gestiona Prota.
@export var remove_owner_delay: float = 1.2
## El cuerpo se queda donde ha caído, oscurecido, en vez de desaparecer.
@export var leave_corpse: bool = true

## Grupo de los cuerpos que se han quedado en el nivel.
const CORPSE_GROUP := &"corpses"
## Tinte del cuerpo apagado.
const CORPSE_COLOR := Color(0.27, 0.27, 0.33)

var current_health: float
var is_dead: bool = false
## Fotograma de física en el que murió (-1 = vivo).
var died_on_frame: int = -1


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
		died_on_frame = Engine.get_physics_frames()
		died.emit()
		_handle_death()


## ¿Era ya un cuerpo muerto antes de este fotograma? El golpe que lo mata llega
## en el mismo fotograma que la muerte: ese sí tiene que contar como impacto.
func was_already_dead() -> bool:
	return is_dead and died_on_frame != Engine.get_physics_frames()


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
		# La torreta no cae ni se desmonta: revienta en una burbuja que se la lleva
		if body.is_in_group("TurretEnemy"):
			FoamExplosion.spawn(self, body.global_position + Vector2(0.0, -8.0), color, 1.0, body)

	if body.is_in_group("player"):
		return
	# Muerto ya no para ni recibe golpes: si se esperaba a apagar el cuerpo, las
	# balas se estrellaban contra él mientras caía
	_disable_combat(body)
	if remove_owner_delay < 0.0:
		return
	# Los de suelo se desploman ya; los voladores caen por su cuenta
	if leave_corpse and not body.is_in_group("TurretEnemy") and not Corpse.is_flyer(body):
		Corpse.topple(body)

	await get_tree().create_timer(remove_owner_delay).timeout
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	# La torreta se la lleva su burbuja; los demás dejan el cuerpo en el sitio
	if not leave_corpse or body.is_in_group("TurretEnemy"):
		var tween := body.create_tween()
		tween.tween_property(body, "modulate:a", 0.0, 0.25)
		tween.tween_callback(body.queue_free)
		return
	_leave_corpse(body)


## Apaga las zonas de golpe del cuerpo (las que dan y las que reciben daño).
func _disable_combat(body: Node2D) -> void:
	for area in body.find_children("*", "Area2D", true, false):
		if area is HurtboxComponent or area is HitboxComponent:
			(area as Area2D).set_deferred("monitoring", false)
			(area as Area2D).set_deferred("monitorable", false)


## Deja el cuerpo donde ha caído, apagado: oscuro, detrás de los vivos y sin
## estorbar (ni choca con nadie ni recibe más golpes).
func _leave_corpse(body: Node2D) -> void:
	body.add_to_group(CORPSE_GROUP)
	body.z_index -= 1
	var physics := body as CollisionObject2D
	if physics:
		# Sigue apoyándose en el suelo, pero nada choca ya con él
		physics.collision_layer = 0
	for area in body.find_children("*", "Area2D", true, false):
		(area as Area2D).set_deferred("monitoring", false)
		(area as Area2D).set_deferred("monitorable", false)
	for emitter in body.find_children("*", "CPUParticles2D", true, false):
		(emitter as CPUParticles2D).emitting = false
	# Los voladores llegan aquí cayendo aún: su pose se fija cuando se posan
	if Corpse.is_flyer(body):
		Corpse.settle(body)
	body.create_tween().tween_property(body, "modulate", CORPSE_COLOR, 0.6)
