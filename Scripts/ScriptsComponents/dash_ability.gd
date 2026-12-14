class_name DashAbility
extends HostAbility
## Embestida: el cuerpo sale disparado en línea recta hacia el cursor. Es la
## versión para el jugador del picado con el que ataca el dron eléctrico.

## Velocidad de la embestida, en px/s.
@export var speed: float = 360.0
## Lanza también el ataque del cuerpo al embestir (la descarga del dron).
@export var attack_on_use: bool = true

var _trail: CPUParticles2D


func _init() -> void:
	ability_name = "EMBESTIDA"
	duration = 0.4
	cooldown = 1.4


func _activate(direction: Vector2) -> void:
	var body := get_parent() as CharacterBody2D
	if body == null:
		return
	# El retroceso fija la velocidad y suspende el control: justo lo que es una embestida
	Knockback.apply(body, direction * speed, duration)
	ParticleFX.burst(self, ParticleFX.Kind.DASH, body.global_position, direction, ParticleFX.PLAYER_COLOR)
	_trail = ParticleFX.emitter(ParticleFX.Kind.TRAIL, ParticleFX.PLAYER_COLOR)
	body.add_child(_trail)
	if attack_on_use:
		for child in body.get_children():
			if child is MeleeAttackComponent:
				child.try_attack(direction)
				break


func _finish() -> void:
	ParticleFX.fade_out(_trail)
	_trail = null
