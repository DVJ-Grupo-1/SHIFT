extends Node2D
## Cinta transportadora averiada: no se mueve ni empuja (va en una capa que
## Conveyor no reconoce) y de vez en cuando suelta un chispazo por algún punto
## de su largo. La pone el generador de niveles con la celda "_".

const SPARK_COLOR := Color(1.0, 0.8, 0.35)

## Largo de la cinta en píxeles, desde este nodo hacia la derecha.
@export var length: float = 96.0
## Segundos, como poco y como mucho, entre un chispazo y el siguiente.
@export var min_wait: float = 1.2
@export var max_wait: float = 4.5

var _wait: float = 0.0


func _ready() -> void:
	_wait = randf_range(0.3, max_wait)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = randf_range(min_wait, max_wait)
	var point := global_position + Vector2(randf_range(4.0, maxf(length - 4.0, 4.0)), 0.0)
	var side := Vector2(randf_range(-0.6, 0.6), -1.0).normalized()
	ParticleFX.burst(self, ParticleFX.Kind.SPARKS, point, side, SPARK_COLOR)
	GlowLight.flash(self, point, SPARK_COLOR, 36.0, 0.18)
	Sfx.play(self, Sfx.Id.SHOCK, point, 1.5, -16.0)
