class_name PossessedState
extends State

@export var velocity_comp: VelocityComponent
@export var team_comp: TeamComponent
@export var attack_comp: MeleeAttackComponent
@export var sprite: AnimatedSprite2D
@export var possessed_tint: Color = Color(0.5, 0.9, 1.0, 1.0) # Tono azulado mientras está poseído
@export var vision_node: VisionNode
@export var anim_comp: AnimationComponent

## Velocidad de movimiento mientras lo controla el jugador, en px/s (a pie va a 200).
## La IA sigue usando el max_speed de su VelocityComponent.
@export var possessed_speed: float = 160.0
## Cuánto más rápido ataca con el jugador dentro. Déjalo a 1 en los cuerpos que
## ya definen su propia cadencia de disparo para el jugador.
@export var attack_speed_multiplier: float = 1.5
## Alcance del ataque mientras está poseído. 0 = el mismo que usa la IA.
@export var possessed_attack_range: float = 0.0
## Nombre del papel de este huésped; lo muestra el HUD.
@export var role: String = "HUÉSPED"
## Con el jugador dentro mira siempre hacia el lado del cursor, esté apuntando
## o no (el robot de la rueda). Si es false, solo lo hace mientras carga el ataque.
@export var face_cursor: bool = false
## Segundos que el jugador puede controlar este cuerpo antes de ser expulsado.
@export_range(1.0, 10.0, 0.5) var possession_time: float = 6.0

var _aura: CPUParticles2D
var _ai_attack_range: float = 0.0

func enter(_msg: Dictionary = {}) -> void:
	if team_comp:
		team_comp.team = TeamComponent.Team.PLAYER
	if sprite:
		sprite.modulate = possessed_tint
		sprite.speed_scale = attack_speed_multiplier
	if velocity_comp:
		velocity_comp.speed_multiplier = possessed_speed / maxf(velocity_comp.max_speed, 1.0)
	if attack_comp:
		attack_comp.attack_speed_multiplier = attack_speed_multiplier
		_ai_attack_range = attack_comp.attack_range
		if possessed_attack_range > 0.0:
			attack_comp.attack_range = possessed_attack_range
	if vision_node:
		vision_node.set_possessed(true)
	# Aura: se nota a simple vista qué cuerpo llevas
	_aura = ParticleFX.emitter(ParticleFX.Kind.AURA, ParticleFX.PLAYER_COLOR)
	state_machine.get_parent().add_child(_aura)

func exit() -> void:
	ParticleFX.fade_out(_aura)
	_aura = null
	if vision_node:
		vision_node.set_possessed(false)
	if velocity_comp:
		velocity_comp.stop()
		velocity_comp.speed_multiplier = 1.0
		velocity_comp.charge_slow = 1.0
	if anim_comp:
		anim_comp.facing_lock = 0.0
	if attack_comp:
		attack_comp.cancel_attack()
		attack_comp.attack_speed_multiplier = 1.0
		attack_comp.attack_range = _ai_attack_range
	if team_comp:
		team_comp.team = TeamComponent.Team.ENEMY
	if sprite:
		sprite.modulate = Color.WHITE
		sprite.speed_scale = 1.0

## Atacar delata: los enemigos que vean al huésped descubren al jugador.
func _expose() -> void:
	var possession := PossessionComponent.find(self)
	if possession:
		possession.expose_to_witnesses()


func physics_update(delta: float) -> void:
	if not velocity_comp:
		return
	var body := velocity_comp.body

	# Habilidad secundaria del cuerpo (si la tiene), hacia el cursor: clic derecho
	if body and InputMap.has_action("habilidad") and Input.is_action_just_pressed("habilidad"):
		var ability := HostAbility.of(body)
		if ability and ability.use(body.get_global_mouse_position() - body.global_position):
			_expose()

	# Los enemigos que apuntan (drones con cañón) giran el sprite hacia el cursor
	if anim_comp and anim_comp.look_at_player and sprite:
		# Sin suavizado: la boca apunta siempre exactamente al cursor
		anim_comp.aim_at(sprite.get_global_mouse_position() - sprite.global_position)

	# Los que miran siempre al cursor: el sprite se gira ya, sin esperar a que lo
	# haga la animación, para que la luz de abajo no vaya un fotograma por detrás
	if face_cursor and anim_comp and not anim_comp.look_at_player and sprite and body:
		var side := signf(body.get_global_mouse_position().x - body.global_position.x)
		if side != 0.0:
			anim_comp.facing_lock = side
			sprite.flip_h = side < 0.0

	# La luz del huésped acompaña hacia donde mira
	if vision_node and sprite and not (anim_comp and anim_comp.look_at_player):
		vision_node.facing_right = not sprite.flip_h

	# 1. Movimiento (terrestre o volador). Con el jugador dentro, atacar nunca lo detiene.
	if velocity_comp.use_gravity:
		var dir_x := Input.get_axis("izquierda", "derecha")
		velocity_comp.set_direction(Vector2(dir_x, 0.0))
		if Input.is_action_just_pressed("saltar"):
			velocity_comp.jump()
		elif Input.is_action_just_released("saltar"):
			velocity_comp.release_jump()
		# Bajar de una plataforma atravesable, igual que a pie
		if Input.is_action_pressed("abajo"):
			OneWayPlatforms.drop_through(body)
	else:
		var dir := Input.get_vector("izquierda", "derecha", "arriba", "abajo")
		velocity_comp.set_direction(dir)

	# 2. Ataque hacia el cursor (cada AttackComponent lo adapta: el láser solo usa el lado)
	_update_attack(delta)


func _update_attack(delta: float) -> void:
	if attack_comp == null:
		return
	var origin: Node2D = velocity_comp.body if velocity_comp.body else attack_comp
	var aim := origin.get_global_mouse_position() - origin.global_position
	var pressed := Input.is_action_pressed("atacar")

	if attack_comp.chargeable:
		# Ataque cargado: empieza al pulsar y sale al soltar
		if attack_comp.is_charging:
			if pressed:
				attack_comp.update_charge(aim, delta)
			else:
				attack_comp.release_charge(aim)
				_expose()
		elif pressed and attack_comp.begin_charge(aim):
			pass
		var charging := attack_comp.is_charging
		velocity_comp.charge_slow = attack_comp.charge_move_scale if charging else 1.0
		# Mientras carga mira hacia donde va a salir el ataque, no hacia donde anda
		if anim_comp and not anim_comp.look_at_player and not face_cursor:
			anim_comp.facing_lock = signf(aim.x) if charging else 0.0
	elif pressed and attack_comp.can_attack:
		attack_comp.try_attack(aim)
		_expose()
