class_name StateMachine
extends Node

signal transitioned(state_name: String)

@export var initial_state: State 

var current_state: State

func _ready() -> void:
	if owner:
		await owner.ready
	
	for child in get_children():
		if child is State:
			child.state_machine = self
	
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
	if not has_state(target_state_name):
		push_warning("StateMachine: no existe el estado '%s'" % target_state_name)
		return
	
	if current_state:
		current_state.exit()
	
	current_state = get_node(target_state_name) as State
	current_state.enter(msg)
	transitioned.emit(current_state.name)
