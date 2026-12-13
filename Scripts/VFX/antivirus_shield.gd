class_name AntivirusShield
extends Node2D
## Marca visual de un enemigo con antivirus: un anillo de píxeles que gira a su
## alrededor. Ámbar cuando se puede poseer (por tiempo limitado) y rojo, con los
## segundos que faltan, mientras rechaza una nueva posesión.

const READY_COLOR := Color(1.0, 0.72, 0.25)
const COOLDOWN_COLOR := Color(1.0, 0.3, 0.25)
const RADIUS := 15.0
const SEGMENTS := 10

var _host: Node2D
var _countdown: PixelNumber
var _time: float = 0.0


func _ready() -> void:
	_host = get_parent() as Node2D
	z_index = ParticleFX.Z_INDEX - 2
	var unshaded := CanvasItemMaterial.new()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = unshaded

	_countdown = PixelNumber.new()
	_countdown.color = COOLDOWN_COLOR
	_countdown.position = Vector2(0.0, -RADIUS - 6.0)
	add_child(_countdown)


func _process(delta: float) -> void:
	_time += delta
	var possession := PossessionComponent.find(self)
	var cooldown := possession.antivirus_cooldown_left(_host) if possession else 0.0
	_countdown.text = str(ceili(cooldown)) if cooldown > 0.0 else ""
	# Mientras el jugador lo lleva puesto, el escudo se oculta: manda la cuenta atrás del HUD
	visible = not (possession and possession.current_host == _host)
	queue_redraw()


func _draw() -> void:
	var possession := PossessionComponent.find(self)
	var on_cooldown := possession != null and possession.antivirus_cooldown_left(_host) > 0.0
	var color := COOLDOWN_COLOR if on_cooldown else READY_COLOR
	var spin := _time * (0.6 if on_cooldown else 1.6)
	for i in SEGMENTS:
		# Alterna puntos encendidos y apagados para que se lea como un anillo punteado
		if i % 2 == 1 and on_cooldown:
			continue
		var angle := spin + TAU * i / SEGMENTS
		var point := (Vector2(cos(angle), sin(angle) * 0.85) * RADIUS).round()
		draw_rect(Rect2(point - Vector2.ONE, Vector2(2.0, 2.0)), color)
