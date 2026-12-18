class_name LevelSwitch
extends Area2D
## Interruptor que abre una o varias compuertas. Tres formas de activarlo:
## - ROLE: placa en el suelo; solo responde a un huésped con el papel pedido.
## - SHOT: diana; hay que acertarle con un ataque del bando del jugador.
## - TOUCH: palanca; la activa el jugador a pie o cualquier cuerpo que controle.

signal activated

enum Mode { ROLE, SHOT, TOUCH }

const GROUP := &"level_switches"
const IDLE_COLOR := Color(1.0, 0.75, 0.3)
const DONE_COLOR := Color(0.35, 1.0, 0.6)

@export var mode: Mode = Mode.TOUCH
## Papel que debe tener el huésped en modo ROLE (el `role` de su PossessedState: "ASALTO", "INFILTRADOR"...).
## Vacío = vale cualquier cuerpo que controle el jugador (pero no el jugador a pie).
@export var required_role: String = ""
## Compuertas que abre.
@export var doors: Array[NodePath] = []

var is_activated: bool = false

var _label: Label


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 0
	collision_mask = 7 # World (balas), PlayerBody y EnemyBody
	monitoring = true

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(16.0, 6.0) if mode == Mode.ROLE else Vector2(12.0, 12.0)
	shape.shape = rect
	shape.position = Vector2(0.0, -3.0) if mode == Mode.ROLE else Vector2.ZERO
	add_child(shape)

	area_entered.connect(_on_area_entered)
	if mode == Mode.ROLE:
		_build_role_label()
	add_child(GlowLight.create(IDLE_COLOR, 26.0, 0.6))


func _physics_process(_delta: float) -> void:
	if is_activated or mode == Mode.SHOT:
		return
	# Se consulta cada frame: el papel cambia si poseen al robot estando ya encima
	for body in get_overlapping_bodies():
		if _accepts(body):
			activate()
			return


## Activa el interruptor y abre sus compuertas. Con [param silent], sin efectos (al restaurar).
func activate(silent: bool = false) -> void:
	if is_activated:
		return
	is_activated = true
	for path in doors:
		var door := get_node_or_null(path) as LevelDoor
		if door:
			door.open(silent)
	queue_redraw()
	if _label:
		_label.add_theme_color_override("font_color", DONE_COLOR)
	for child in get_children():
		if child is GlowLight:
			child.color = DONE_COLOR
	if silent:
		return
	ParticleFX.burst(self, ParticleFX.Kind.EJECT, global_position, Vector2.ZERO, DONE_COLOR)
	Sfx.play(self, Sfx.Id.ACTIVATE, global_position, 0.8)
	GlowLight.flash(self, global_position, DONE_COLOR, 70.0, 0.35)
	activated.emit()


func _accepts(body: Node) -> bool:
	if not (body is CharacterBody2D):
		return false
	var state := _possessed_state(body)
	if mode == Mode.TOUCH:
		return state != null or (body.is_in_group("player") and (body as Node2D).visible)
	if state == null:
		return false
	return required_role.is_empty() or String(state.get("role")) == required_role


## El estado de poseído del cuerpo si ahora mismo lo controla el jugador, o null.
func _possessed_state(body: Node) -> State:
	var fsm := body.get_node_or_null("StateMachine") as StateMachine
	if fsm == null or fsm.current_state == null:
		return null
	var state := fsm.current_state
	return state if (state is PossessedState or state is TurretPossessedState) else null


func _on_area_entered(area: Area2D) -> void:
	if is_activated or mode != Mode.SHOT:
		return
	var hitbox := area as HitboxComponent
	if hitbox and hitbox.team and hitbox.team.team == TeamComponent.Team.PLAYER:
		activate()


func _build_role_label() -> void:
	_label = Label.new()
	_label.text = required_role if not required_role.is_empty() else "CUERPO"
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", IDLE_COLOR)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Fuente grande reducida a la mitad: se lee nítida con el zoom de la cámara
	_label.scale = Vector2(0.4, 0.4)
	_label.size = Vector2(160.0, 22.0)
	_label.position = Vector2(-32.0, -30.0)
	_label.z_index = ParticleFX.Z_INDEX
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_label.material = unshaded
	add_child(_label)


func _draw() -> void:
	var color := DONE_COLOR if is_activated else IDLE_COLOR
	match mode:
		Mode.ROLE:
			# Placa a ras de suelo (el origen del nodo es el suelo)
			draw_rect(Rect2(-9.0, -3.0, 18.0, 3.0), Color(0.13, 0.14, 0.22))
			draw_rect(Rect2(-7.0, -3.0, 14.0, 1.0), color)
			draw_rect(Rect2(-1.0, -14.0, 2.0, 9.0), Color(color, 0.35)) # haz del lector
		Mode.SHOT:
			draw_rect(Rect2(-6.0, -6.0, 12.0, 12.0), Color(0.13, 0.14, 0.22))
			draw_rect(Rect2(-4.0, -4.0, 8.0, 8.0), color)
			draw_rect(Rect2(-2.0, -2.0, 4.0, 4.0), Color(0.13, 0.14, 0.22))
			draw_rect(Rect2(-1.0, -1.0, 2.0, 2.0), color)
		Mode.TOUCH:
			draw_rect(Rect2(-4.0, -2.0, 8.0, 8.0), Color(0.13, 0.14, 0.22))
			var tip := Vector2(3.0, -8.0) if is_activated else Vector2(-3.0, -8.0)
			draw_line(Vector2(0.0, 0.0), tip, color, 2.0)
