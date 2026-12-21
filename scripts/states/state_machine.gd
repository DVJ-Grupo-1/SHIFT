class_name StateMachine
extends Node
## Máquina de estados por nodos: cada hijo de tipo State es un estado y se
## cambia entre ellos por nombre con transition_to().

signal transitioned(state_name: String)

@export var initial_state: State

var current_state: State
## True cuando el dueño ha muerto: ya no se ejecuta ni se acepta ningún estado.
var is_halted: bool = false


func _ready() -> void:
	if owner:
		await owner.ready

	for child in get_children():
		if child is State:
			child.state_machine = self

	# Un personaje muerto no debe seguir moviéndose, atacando ni aceptando input.
	var health := get_parent().get_node_or_null("HealthComponent") as HealthComponent
	if health:
		health.died.connect(halt)

	if initial_state:
		current_state = initial_state
		current_state.enter()


func _process(delta: float) -> void:
	if current_state:
		current_state.update(delta)


func _physics_process(delta: float) -> void:
	if current_state:
		current_state.physics_update(delta)


func _unhandled_input(event: InputEvent) -> void:
	if current_state:
		current_state.handle_input(event)


func has_state(target_state_name: String) -> bool:
	return has_node(target_state_name) and get_node(target_state_name) is State


func transition_to(target_state_name: String, msg: Dictionary = {}) -> void:
	if is_halted:
		return
	if not has_state(target_state_name):
		push_warning("StateMachine: no existe el estado '%s'" % target_state_name)
		return

	if current_state:
		current_state.exit()

	current_state = get_node(target_state_name) as State
	current_state.enter(msg)
	# enter() puede detener la máquina (p. ej. al entrar en la terminal de salida)
	if current_state:
		transitioned.emit(current_state.name)


## Sale del estado actual y detiene la máquina definitivamente.
func halt() -> void:
	if is_halted:
		return
	is_halted = true
	if current_state:
		current_state.exit()
	current_state = null
