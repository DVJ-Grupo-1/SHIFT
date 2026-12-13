class_name Portal
extends Area2D
## Teletransporta al jugador hasta otro Portal enlazado en [member destination].

const PORTAL_COLOR := Color(0.75, 0.5, 1.0)

## El otro Portal de la pareja (arrástralo desde el árbol de la escena).
@export var destination: Portal
## Desplazamiento en píxeles respecto al centro del portal al aparecer en él.
@export var exit_offset: Vector2 = Vector2.ZERO
## Si es true, al llegar al destino no vuelve a teletransportar hasta que el cuerpo salga del área.
@export var require_exit_before_reuse: bool = true
## Radio del remolino de partículas (0 = sin partículas).
@export var particle_radius: float = 14.0

var _bodies_on_cooldown: Array[Node2D] = []


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if particle_radius > 0.0:
		var swirl := ParticleFX.emitter(ParticleFX.Kind.PORTAL, PORTAL_COLOR)
		swirl.emission_sphere_radius = particle_radius
		swirl.local_coords = true
		add_child(swirl)
		add_child(GlowLight.create(PORTAL_COLOR, particle_radius * 3.5, 0.9))


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player") or destination == null or body in _bodies_on_cooldown:
		return
	_teleport(body)


func _on_body_exited(body: Node2D) -> void:
	_bodies_on_cooldown.erase(body)


func _teleport(body: Node2D) -> void:
	if require_exit_before_reuse:
		destination.add_cooldown(body)

	var exit_position := destination.global_position + destination.exit_offset
	ParticleFX.burst(self, ParticleFX.Kind.EJECT, body.global_position, Vector2.ZERO, PORTAL_COLOR)
	ParticleFX.burst(self, ParticleFX.Kind.EJECT, exit_position, Vector2.ZERO, PORTAL_COLOR)

	body.global_position = exit_position
	# Reinicia la inercia vertical para no salir disparado hacia abajo
	if body is CharacterBody2D:
		body.velocity.y = 0.0


func add_cooldown(body: Node2D) -> void:
	if not (body in _bodies_on_cooldown):
		_bodies_on_cooldown.append(body)
