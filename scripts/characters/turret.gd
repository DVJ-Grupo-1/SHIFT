@tool
class_name Turret
extends CharacterBody2D
## Torreta fija. Se puede atornillar al suelo, al techo o a una pared: elige
## dónde en [member mount] en vez de girarla a mano.

## Superficie a la que va sujeta la base.
enum Mount {
	FLOOR,      ## En el suelo (como viene)
	CEILING,    ## Colgada del techo, boca abajo
	LEFT_WALL,  ## En la pared de la izquierda: la base a la izquierda
	RIGHT_WALL, ## En la pared de la derecha: la base a la derecha
}

const _ANGLES := {
	Mount.FLOOR: 0.0,
	Mount.CEILING: PI,
	Mount.LEFT_WALL: PI * 0.5,
	Mount.RIGHT_WALL: -PI * 0.5,
}

## Dónde va sujeta. Cambiarlo gira la torreta entera; el cañón sigue apuntando
## y disparando hacia el jugador sea cual sea la postura.
@export var mount: Mount = Mount.FLOOR:
	set(value):
		mount = value
		rotation = _ANGLES[value]

## El cañón vigila hacia el otro lado (a la izquierda si está en el suelo)
## mientras no ve a nadie.
@export var faces_left: bool = false:
	set(value):
		faces_left = value
		_preview_cannon()


func _ready() -> void:
	# Torretas ya giradas a mano en niveles antiguos: el inspector enseña su postura real
	var quarter := posmod(roundi(rotation / (PI * 0.5)), 4)
	var real: Mount = [Mount.FLOOR, Mount.LEFT_WALL, Mount.CEILING, Mount.RIGHT_WALL][quarter]
	if real != mount:
		# El setter la encajaría en el ángulo exacto: se respeta el que tenía
		var kept := rotation
		mount = real
		rotation = kept
	_preview_cannon()


## En el editor, enseña hacia dónde vigila. En el juego lo coloca IdleState.
func _preview_cannon() -> void:
	if not Engine.is_editor_hint() or not is_node_ready():
		return
	var cannon := get_node_or_null(^"Up_turret") as Node2D
	if cannon:
		cannon.rotation = PI if faces_left else 0.0
