extends Area2D

# Arrastra aquí el otro nodo Portal desde el árbol de la escena
@export var destination: Node2D
# Margen en píxeles para aparecer ligeramente desplazado o centrado
@export var exit_offset: Vector2 = Vector2.ZERO
# Si es true, al llegar al destino no te volverá a teletransportar hasta que salgas del área
@export var require_exit_before_reuse: bool = true

var _bodies_on_cooldown: Array[Node2D] = []

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _on_body_entered(body: Node2D) -> void:
	print("Portal tocado por: ", body.name, " | Tipo: ", body.get_class(), " | Grupos: ", body.get_groups())
	
	if not body.is_in_group("player"):
		print(" -> Rechazado: no está en el grupo 'player'")
		return
	if not destination:
		print(" -> Rechazado: no tiene destination asignado")
		return
	if body in _bodies_on_cooldown:
		print(" -> Rechazado: está en cooldown")
		return

	print(" -> ¡Teletransportando!")
	_teleport(body)

func _on_body_exited(body: Node2D) -> void:
	if body in _bodies_on_cooldown:
		_bodies_on_cooldown.erase(body)

func _teleport(body: CharacterBody2D) -> void:
	if require_exit_before_reuse:
		destination.add_cooldown(body)
	
	# Teletransporta al personaje al centro del portal destino + el offset opcional
	body.global_position = destination.global_position + destination.exit_offset
	# Opcional: reinicia la inercia vertical para no salir disparado hacia abajo
	body.velocity.y = 0.0

func add_cooldown(body: Node2D) -> void:
	if not (body in _bodies_on_cooldown):
		_bodies_on_cooldown.append(body)
