class_name TurretPossessedState
extends State

@export var cannon: Node2D
@export var muzzle: Marker2D
@export var team_comp: TeamComponent
@export var escena_bala: PackedScene
@export var fire_cooldown: float = 0.3
@export var possessed_tint: Color = Color(0.5, 0.9, 1.0, 1.0)
## Velocidad y daño de las bolas cuando dispara el jugador (la IA usa los de la escena de la bala).
@export var bullet_speed: float = 380.0
@export var bullet_damage: float = 20.0
## Nombre del papel de este huésped; lo muestra el HUD.
@export var role: String = "AMETRALLADORA"
## Segundos que el jugador puede controlar este cuerpo antes de ser expulsado.
@export_range(3.0, 10.0, 0.5) var possession_time: float = 10.0

var _timer: float = 0.0
var _vision: VisionNode
var _aura: CPUParticles2D

func enter(_msg: Dictionary = {}) -> void:
	if team_comp:
		team_comp.team = TeamComponent.Team.PLAYER
	if is_instance_valid(cannon):
		cannon.modulate = possessed_tint
	_vision = state_machine.get_parent().get_node_or_null("VisionNode") as VisionNode
	if _vision:
		_vision.set_possessed(true)
	_aura = ParticleFX.emitter(ParticleFX.Kind.AURA, ParticleFX.PLAYER_COLOR)
	state_machine.get_parent().add_child(_aura)
	if is_instance_valid(cannon):
		_aura.position = cannon.position

func exit() -> void:
	ParticleFX.fade_out(_aura)
	_aura = null
	if team_comp:
		team_comp.team = TeamComponent.Team.ENEMY
	if is_instance_valid(cannon):
		cannon.modulate = Color.WHITE
	if _vision:
		_vision.set_possessed(false)

func physics_update(delta: float) -> void:
	if _timer > 0.0:
		_timer -= delta

	if not is_instance_valid(cannon):
		return

	var mouse_world := cannon.get_global_mouse_position()
	cannon.look_at(mouse_world)

	if (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_action_pressed("atacar")) and _timer <= 0.0:
		_shoot(mouse_world)
		_timer = fire_cooldown
		# Disparar delata: los enemigos que vean la torreta descubren al jugador
		var possession := PossessionComponent.find(self)
		if possession:
			possession.expose_to_witnesses()

func _shoot(target_pos: Vector2) -> void:
	if not escena_bala or not is_instance_valid(muzzle):
		return

	var bala := escena_bala.instantiate()
	var dir := (target_pos - muzzle.global_position).normalized()

	bala.global_position = muzzle.global_position
	get_tree().current_scene.add_child(bala)
	if bala.has_method("setup"):
		bala.setup(dir, team_comp)
	if "speed" in bala:
		bala.speed = bullet_speed
	var bullet_hitbox := bala.get_node_or_null("HitboxComponent") as HitboxComponent
	if bullet_hitbox:
		bullet_hitbox.damage = bullet_damage
	ParticleFX.burst(self, ParticleFX.Kind.MUZZLE, muzzle.global_position, dir, ParticleFX.team_color(team_comp))
	Sfx.play(self, Sfx.Id.TURRET, muzzle.global_position)
