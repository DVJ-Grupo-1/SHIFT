class_name DronAttackComponent
extends MeleeAttackComponent
## Descarga eléctrica en área del dron.
##
## Por su cuenta (IA): el dron va sin electricidad; al atacar se prepara un
## instante ([member windup], animación "charging") y entonces queda rodeado por
## un círculo eléctrico que daña durante attack_duration. Después descansa
## [member cooldown].
##
## Con el jugador dentro el ataque se carga: mientras se mantiene pulsado crece
## un círculo que solo es un indicador y, al soltar, ese círculo se llena de
## electricidad y daña todo lo que haya dentro durante [member charged_duration].

## Segundos de preparación antes de la descarga cuando ataca la IA.
@export var windup: float = 0.4
## Radio máximo del área con el ataque cargado a tope (el mínimo es el del hitbox).
@export var charge_max_radius: float = 56.0
## Segundos que daña el área del ataque cargado.
@export var charged_duration: float = 0.25

const ELECTRIC_COLOR := Color(0.6, 0.85, 1.0)

var _base_radius: float = 16.0
var _base_indicator_scale: Vector2 = Vector2.ONE
var _circle: CircleShape2D
var _ring: ChargeRing
var _animation: AnimationComponent
var _charging_anim: bool = false


func _ready() -> void:
	# La descarga es un área centrada en el dron: no se orienta hacia el objetivo
	# (girarla sacaba el hitbox de encima del dron y el golpe fallaba)
	rotate_to_direction = false
	super._ready()
	if hitbox_shape and hitbox_shape.shape is CircleShape2D:
		# Copia propia: la forma es un recurso compartido entre todos los drones
		_circle = hitbox_shape.shape.duplicate()
		hitbox_shape.shape = _circle
		_base_radius = _circle.radius
	if visual_indicator is Node2D:
		_base_indicator_scale = (visual_indicator as Node2D).scale
	for child in get_parent().get_children():
		if child is AnimationComponent:
			_animation = child


func try_attack(direction: Vector2) -> void:
	if not can_attack or not hitbox_shape:
		return
	# Preparación: todavía sin electricidad, pero ya no puede empezar otro ataque
	_attack_token += 1
	var windup_token := _attack_token
	can_attack = false
	if windup > 0.0:
		_set_charging_animation(true)
		Sfx.play(self, Sfx.Id.CHARGE_UP, global_position, 1.5)
		if not await _wait(windup, windup_token):
			return
		_set_charging_animation(false)
	_discharge(direction, _base_radius, attack_duration)


func cancel_attack() -> void:
	_set_charging_animation(false)
	if _ring:
		_ring.visible = false
	super.cancel_attack()
	_set_radius(_base_radius)


## Área eléctrica de [param radius] que daña durante [param seconds].
func _discharge(direction: Vector2, radius: float, seconds: float) -> void:
	var token := _begin_attack(direction)
	_set_radius(radius)
	_set_hitbox_active(true)
	_spawn_discharge_fx(radius)
	# La descarga cargada del jugador suena más gorda cuanto mayor es el área
	if radius > _base_radius * 1.15:
		Sfx.play(self, Sfx.Id.DRONE_ZAP, global_position, lerpf(0.9, 0.6, clampf(radius / maxf(charge_max_radius, 1.0), 0.0, 1.0)), 3.0)
	else:
		Sfx.play(self, Sfx.Id.DRONE_ZAP, global_position)

	if not await _wait(seconds, token):
		return
	_set_hitbox_active(false)
	_set_radius(_base_radius)
	_end_attack()

	if await _wait(cooldown, token):
		can_attack = true


# --- Ataque cargado (jugador) --------------------------------------------------

func _on_charge_started(_direction: Vector2) -> void:
	_show_ring(ParticleFX.PLAYER_COLOR)
	_set_charging_animation(true)


func _show_ring(color: Color) -> void:
	if _ring == null:
		_ring = ChargeRing.new()
		hitbox_shape.get_parent().add_child(_ring)
		_ring.position = hitbox_shape.position
	_ring.color = color
	_ring.radius = _base_radius
	_ring.visible = true


# --- Ataque cargado (IA de los drones listos) ------------------------------------
# Lo mismo que hace el jugador, pero dirigido por DronFollowState: empieza a
# cargar, el anillo crece a la vista y, al soltar, descarga el área cargada.

## Empieza a cargar. Devuelve false si el ataque no está listo.
func ai_charge_begin() -> bool:
	if not can_attack or not hitbox_shape:
		return false
	_attack_token += 1
	can_attack = false
	_show_ring(ELECTRIC_COLOR)
	_set_charging_animation(true)
	Sfx.play(self, Sfx.Id.CHARGE_UP, global_position, 1.1)
	return true


## Tamaño del anillo según lo cargado (0 a 1).
func ai_charge_update(ratio: float) -> void:
	if _ring:
		_ring.radius = _charged_radius(clampf(ratio, 0.0, 1.0))


## Suelta la descarga con lo cargado hasta ahora.
func ai_charge_release(ratio: float) -> void:
	if _ring:
		_ring.visible = false
	_set_charging_animation(false)
	_discharge(Vector2.ZERO, _charged_radius(clampf(ratio, 0.0, 1.0)), charged_duration)


func _on_charge_updated(_direction: Vector2) -> void:
	if _ring:
		_ring.radius = _charged_radius(charge_ratio())


func _on_charge_ended() -> void:
	if _ring:
		_ring.visible = false
	_set_charging_animation(false)


func _fire_charged(direction: Vector2, ratio: float) -> void:
	_attack_token += 1
	can_attack = false
	_discharge(direction, _charged_radius(ratio), charged_duration)


func _charged_radius(ratio: float) -> float:
	return lerpf(_base_radius, maxf(charge_max_radius, _base_radius), ratio)


# --- Visual ------------------------------------------------------------------

func _set_radius(radius: float) -> void:
	if _circle:
		_circle.radius = radius
	if visual_indicator is Node2D:
		(visual_indicator as Node2D).scale = _base_indicator_scale * (radius / maxf(_base_radius, 0.01))


func _set_hitbox_active(active: bool) -> void:
	super._set_hitbox_active(active)
	if not visual_indicator:
		return
	if active and visual_indicator.has_method("transpaco"):
		visual_indicator.transpaco()
	elif not active and visual_indicator.has_method("stop"):
		visual_indicator.stop()


## Animación de carga del dron mientras prepara la descarga.
func _set_charging_animation(active: bool) -> void:
	if active == _charging_anim:
		return
	_charging_anim = active
	if _animation == null or (_animation.health_comp and _animation.health_comp.is_dead):
		return
	_animation.is_locked = active
	var sprite := _animation.sprite
	if active and sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("charging"):
		sprite.play("charging")


func _spawn_attack_fx(_direction: Vector2) -> void:
	pass


## Chispas repartidas por toda el área, no solo en el centro.
func _spawn_discharge_fx(radius: float) -> void:
	var center := hitbox_shape.global_position if hitbox_shape else global_position
	var sparks := ParticleFX.burst(self, ParticleFX.Kind.ELECTRIC, center, Vector2.ZERO, ELECTRIC_COLOR)
	if sparks:
		sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		sparks.emission_sphere_radius = radius
		sparks.amount = int(clampf(radius * 1.2, 16.0, 90.0))
	GlowLight.flash(self, center, ELECTRIC_COLOR, radius * 2.2, 0.25)
