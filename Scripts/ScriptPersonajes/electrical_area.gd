extends Sprite2D
## Indicador del área eléctrica del dron: parpadea mientras el ataque está activo.

@export var min_alpha: float = 0.3
@export var max_alpha: float = 1.0
@export var duration: float = 0.5 # Segundos de cada fundido

var _tween: Tween


## Inicia el parpadeo. Reutiliza un único tween para no acumular uno por ataque.
func transpaco() -> void:
	stop()
	modulate.a = min_alpha
	_tween = create_tween().set_loops()
	_tween.set_trans(Tween.TRANS_SINE)
	_tween.set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "modulate:a", max_alpha, duration)
	_tween.tween_property(self, "modulate:a", min_alpha, duration)


func stop() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null
