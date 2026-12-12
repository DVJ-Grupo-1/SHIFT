class_name TurretPossessedState
extends State # Cambia 'State' por el nombre exacto de tu clase base de estados

@export var cannon: Node2D # Arrastra aquí Up_turret (o CannonPivot)
@export var muzzle: Marker2D # Arrastra aquí Muzzle
@export var team_comp: TeamComponent # Arrastra aquí TeamComponent
@export var escena_bala: PackedScene # Arrastra aquí EnergyBall.tscn
@export var fire_cooldown: float = 0.3

var _timer: float = 0.0

func enter(_msg: Dictionary = {}) -> void:
	if team_comp:
		team_comp.team = TeamComponent.Team.PLAYER # Ajusta al nombre de tu enum si varía
	if is_instance_valid(cannon):
		cannon.modulate = Color(0.5, 0.8, 1.0) # Tinte azul de posesión (opcional)

func exit() -> void:
	if team_comp:
		team_comp.team = TeamComponent.Team.ENEMY
	if is_instance_valid(cannon):
		cannon.modulate = Color.WHITE

func physics_update(delta: float) -> void:
	if _timer > 0.0:
		_timer -= delta

	if not is_instance_valid(cannon):
		return

	var mouse_world := cannon.get_global_mouse_position()
	cannon.look_at(mouse_world)

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _timer <= 0.0:
		_shoot(mouse_world)
		_timer = fire_cooldown

func _shoot(target_pos: Vector2) -> void:
	if not escena_bala or not is_instance_valid(muzzle):
		return

	var bala_torreta := escena_bala.instantiate() as bala_torreta
	var dir := (target_pos - muzzle.global_position).normalized()

	bala_torreta.global_position = muzzle.global_position
	get_tree().current_scene.add_child(bala_torreta)
	bala_torreta.setup(dir, team_comp)
