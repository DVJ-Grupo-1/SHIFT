class_name MenuBackdrop
extends Node2D
## Fondo animado del menú: rejilla, lluvia de datos, barrido de línea y motas.
## Vive en el lienzo de baja resolución del menú, así que sus píxeles tienen el
## mismo tamaño que en los niveles.

const GRID := 16.0
const RAIN_SPACING := 11.0
const CALM := Color(0.3, 0.93, 0.92)
const ALERT := Color(1.0, 0.23, 0.23)

## 0 = en calma, 1 = el sistema está siendo hackeado (todo vira a rojo y se rompe).
var glitch: float = 0.0

var _time: float = 0.0
var _size: Vector2 = Vector2(384, 216)
var _rain_speed := PackedFloat32Array()
var _rain_phase := PackedFloat32Array()
var _rain_length := PackedInt32Array()
var _motes: EnvironmentParticles
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_motes = EnvironmentParticles.new()
	add_child(_motes)
	_motes.z_index = 0 # por detrás de los paneles, no por encima como en los niveles
	get_viewport().size_changed.connect(_layout)
	_layout.call_deferred()


func _layout() -> void:
	_size = get_viewport_rect().size
	var columns := int(_size.x / RAIN_SPACING) + 1
	_rng.seed = 20261218
	_rain_speed.resize(columns)
	_rain_phase.resize(columns)
	_rain_length.resize(columns)
	for i in columns:
		_rain_speed[i] = _rng.randf_range(12.0, 46.0)
		_rain_phase[i] = _rng.randf() * 400.0
		_rain_length[i] = _rng.randi_range(3, 8)
	_motes.position = _size * 0.5
	_motes.emission_rect_extents = _size * 0.55
	_motes.amount = 46
	_motes.restart()


func _process(delta: float) -> void:
	_time += delta * (1.0 + 2.0 * glitch)
	_motes.set_alarm(glitch)
	queue_redraw()


func _draw() -> void:
	var tint := CALM.lerp(ALERT, glitch)
	_draw_grid(tint)
	_draw_rain(tint)
	# Barrido: una línea clara que baja cada pocos segundos, como un monitor viejo
	var sweep := fmod(_time * 38.0, _size.y * 2.4)
	if sweep < _size.y:
		draw_rect(Rect2(0.0, floorf(sweep), _size.x, 1.0), Color(tint, 0.07))
		draw_rect(Rect2(0.0, floorf(sweep) - 6.0, _size.x, 6.0), Color(tint, 0.02))
	if glitch > 0.01:
		_draw_tears()


func _draw_grid(tint: Color) -> void:
	var line := Color(tint, 0.04 + 0.05 * glitch)
	var shift := fmod(_time * 3.0, GRID)
	var x := -shift
	while x < _size.x:
		draw_rect(Rect2(floorf(x), 0.0, 1.0, _size.y), line)
		x += GRID
	var y := shift
	while y < _size.y:
		draw_rect(Rect2(0.0, floorf(y), _size.x, 1.0), line)
		y += GRID


## Columnas de bits que caen: cabeza clara y cola que se apaga.
func _draw_rain(tint: Color) -> void:
	var span := _size.y + 60.0
	for i in _rain_speed.size():
		var x := floorf(i * RAIN_SPACING + 4.0)
		var head := fmod(_rain_phase[i] + _time * _rain_speed[i], span) - 30.0
		for step in _rain_length[i]:
			var y := floorf((head - step * 5.0) / 5.0) * 5.0
			if y < -4.0 or y > _size.y:
				continue
			var alpha := (0.34 if step == 0 else 0.16 * (1.0 - float(step) / _rain_length[i]))
			draw_rect(Rect2(x, y, 2.0, 3.0), Color(tint, alpha * (1.0 + glitch)))


## Desgarros horizontales mientras dura el ataque.
func _draw_tears() -> void:
	for i in int(1.0 + glitch * 6.0):
		var y := floorf(randf() * _size.y)
		var height := float(randi_range(1, 4))
		var color := ALERT if randf() < 0.7 else CALM
		draw_rect(Rect2(randf_range(-40.0, 40.0), y, _size.x, height), Color(color, randf_range(0.08, 0.3) * glitch))
